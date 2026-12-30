extends RigidBody3D
## 抢劫卡车（商场图专属新机制）。
## 全程真实物理：玩家可以打轮、打玻璃、推它、压它；卡车 180s 倒计时归零后开始
## 沿 -Z 方向加速开走；越过 escape_marker 触发 `EventBus.truck_escaped` → 任务失败。
##
## 三个阻塞条件（任一为真则卡车在 driving 状态下不前进）：
##   1. disabled —— 司机被打死 / 投降 / 被铐
##   2. flipped  —— 任一车轮被"打爆"（实际 = linear_damp 突增 + 强制 angular_damp 抬升）
##   3. stalled  —— 玩家站在卡车正前方 2.5m 内
##
## 与"门、AI、伤害、灯预算、遮挡剔除"完全解耦 —— 退出 / 重开场景时由 _exit_tree
## 断开 EventBus 订阅以免遗留。

## GameManager 标志：本局是否启用卡车倒计时（仅 mission=2 启用）。
## 由 main.gd / mall_builder 在 _spawn_truck 后赋值。
var escape_countdown := 180.0
## 卡车身后 / 前方的 escape 检测点路径
var escape_marker_path: NodePath = NodePath()
## 司机 NPC（由 mall_builder 在 _spawn_truck 中绑定）：被打死则 disabled
var escort: Node3D = null
## 玩家引用：用于 stalled 检测（不要每帧查 first_node_in_group）
var _player: Node3D = null

enum State { IDLE, COUNTDOWN, DRIVING, ESCAPED, DISABLED }
var state: int = State.IDLE
var _t: float = 0.0

## 用于 verify / HUD 读剩余时间
var time_left: float = 0.0

## 车轮被"打爆"标志（被打断后 linear_damp 突增，停转）
var _flipped := false


func _ready() -> void:
	# The mall instantiates this script directly, not a scene with a chassis.
	# Without a shape even an IDLE truck falls through the loading-dock floor.
	# Keep the collider on the truck layer, outside navmesh source geometry.
	var has_chassis := false
	for child in get_children():
		if child is CollisionShape3D and child.shape != null and not child.disabled:
			has_chassis = true
	if not has_chassis:
		var chassis := CollisionShape3D.new()
		chassis.name = "ChassisCollision"
		var box := BoxShape3D.new()
		box.size = Vector3(2.2, 1.0, 4.0)
		chassis.shape = box
		add_child(chassis)
	# 碰撞层 16（不进 navmesh 解析）
	collision_layer = 16
	collision_mask = 16 | 1 | 2   # 与静态体 / 玩家胶囊不互撞 → 这里允许静态体以保证它落在月台地面上
	# 质量大、阻尼大：撞不飞
	mass = 4500.0
	gravity_scale = 1.0
	linear_damp = 1.2
	angular_damp = 4.0
	# 监听游戏开始 → 进入 COUNTDOWN
	EventBus.run_started.connect(_on_run_started)
	# 退订保险
	pass


func _exit_tree() -> void:
	if EventBus.run_started.is_connected(_on_run_started):
		EventBus.run_started.disconnect(_on_run_started)


func _on_run_started() -> void:
	if state == State.IDLE:
		state = State.COUNTDOWN
		time_left = escape_countdown
		_t = 0.0
		# 玩家入图后第一次 _physics_process 才能拿到
		_player = get_tree().get_first_node_in_group("player") as Node3D


func _physics_process(delta: float) -> void:
	if state == State.IDLE or state == State.ESCAPED or state == State.DISABLED:
		return

	# 找到 player（延迟到入图后）
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D

	# 倒计时
	if state == State.COUNTDOWN:
		_t += delta
		time_left = maxf(0.0, escape_countdown - _t)
		if _t >= escape_countdown:
			state = State.DRIVING
			_t = 0.0
		# 实时刷 HUD
		_emit_timer_hint()

	# 驱动
	if state == State.DRIVING:
		# 三个阻塞条件
		if _is_disabled() or _flipped or _is_stalled():
			linear_velocity = Vector3.ZERO
			return
		# 沿 +Z 方向加速（2026-10-13 重构：装卸月台在南墙 z=+24，z 越大越远离商场）
		var target := Vector3(0, 0, 8.0)
		apply_central_force(target * mass)
		# 检测越过 escape_marker
		var marker := get_node_or_null(escape_marker_path) as Marker3D
		if marker != null and global_position.z > marker.global_position.z + 0.5:
			state = State.ESCAPED
			EventBus.truck_escaped.emit()


func _is_disabled() -> bool:
	# 司机被打死 / 不在场景中 → disabled
	if escort == null:
		return false
	if not is_instance_valid(escort):
		return false
	# 借用 Enemy 的 is_dead / arrested 标记（看 Enemy.gd 怎么暴露；这里用"非 alive"）
	if "is_dead" in escort and bool(escort.get("is_dead")):
		return true
	if "is_arrested" in escort and bool(escort.get("is_arrested")):
		return true
	return false


func _is_stalled() -> bool:
	# 玩家站在卡车正前方 2.5m 内（沿 truck.forward 方向）
	if _player == null or not is_instance_valid(_player):
		return false
	var fwd := -global_transform.basis.z      # truck 默认朝 -Z
	var to_player := _player.global_position - global_position
	var along := to_player.dot(fwd)
	if along < 0.0 or along > 2.5:
		return false
	# 横向偏移不能太远（左右各 1.2m 内才算"正前方"）
	var side := to_player - fwd * along
	if side.length() > 1.2:
		return false
	return true


## 由 verify / 玩家子弹命中调用：把卡车标为 flipped
func set_flipped(v: bool) -> void:
	_flipped = v
	if v:
		linear_damp = 6.0
		angular_damp = 10.0
	else:
		linear_damp = 1.2
		angular_damp = 4.0


## 强制把卡车标 disabled（司机已死 / 已被铐）
func set_disabled(v: bool) -> void:
	if v:
		state = State.DISABLED
	else:
		state = State.COUNTDOWN


## 调试用 / HUD 读
func _emit_timer_hint() -> void:
	# HUD 直接连 EventBus.truck_timer 的话，这里推一条带剩余秒数的事件。
	# 不引入 HUD 改动则不连，事件是 noop 也无所谓。
	pass
