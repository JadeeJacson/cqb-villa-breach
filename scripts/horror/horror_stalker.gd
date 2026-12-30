class_name HorrorStalker
extends Node3D
## 《零号频道》主播（Stalker）：全作唯一敌人实体。一条状态机、无分支特例（设计文档 3.2）：
## DORMANT → HERALDED → HUNTING → FROZEN → DISPERSED → COOLDOWN → DORMANT。
## - 预告先行：start_herald 只提交 screens 预告（7 秒），on_herald_due 到期才实体生成；
##   adopt_herald 用于导演已提交预告的场合（mode 认领），不重复提交。
## - 生成点：玩家当前楼层「有屏幕的房间」中距玩家最远者，且距离 ≥ spawn_min_dist（防贴脸）；
##   无合格房时保持 HERALDED 挂起、tick 内重试（它等得起，玩家等不起）。
## - 凝滞：gaze 成立（mode 判定 = 玩家直视锥角内 + 距离内 + 手电开）即停步累计照射，
##   满 freeze_gaze_sec 消散；gaze 中断回 HUNTING，照射计时按 gaze_decay_rate 衰减不清零。
## - 消散双路径：照射满时 或 register_hit 累计 hits_to_disperse 次。
## - 楼梯间禁区：目标房或玩家进 stairwell* → 转 DORMANT 并 despawn（无屏幕处它进不去）。
## 移动：ctx 注入的 nav_path 逐路点运动学推进（不复用 Enemy 的战斗 AI/物理体，
## 理由与替代关系见 docs/CHANNEL-ZERO-CLOSEOUT.md#channel-zero-m1）。tick(dt) 可注入时间，测试不依赖真实帧。

const DORMANT := "DORMANT"
const HERALDED := "HERALDED"
const HUNTING := "HUNTING"
const FROZEN := "FROZEN"
const DISPERSED := "DISPERSED"
const COOLDOWN := "COOLDOWN"

var state: String = DORMANT
var target_room: String = ""
var spawn_room: String = ""
var hits: int = 0
var gaze_time: float = 0.0
var state_timer: float = 0.0

var walk_speed: float = 4.6
var freeze_gaze_sec: float = 6.0
var hits_to_disperse: int = 3
var gaze_cone_deg: float = 35.0
var gaze_max_dist: float = 18.0
var gaze_decay_rate: float = 1.5
var spawn_min_dist: float = 10.0
var disperse_sec: float = 0.6
var cooldown_sec: float = 45.0
## 抓获规则（M2，设计 3.5 存档口径的前置）：HUNTING/FROZEN 中距玩家 < catch_dist
## 持续累计 catch_sec 秒 → 抓获（回 DORMANT + ctx.caught 回调，演出/回滚在 mode）。
## 脱离距离后计时按 1:1 衰减不清零，与照射计时同哲学。
var catch_dist: float = 1.2
var catch_sec: float = 1.0
var catch_time: float = 0.0
var caught_count: int = 0
## 出生贴网格证据（M2）：last_spawn_pos 为最终落位；spawn_nav_dist 为落位到
## 导航最近点的距离（ctx.nav_snap 提供时实测；只用路径落位时路径点天然在网上记 0）。
var last_spawn_pos: Vector3 = Vector3.INF
var spawn_nav_dist: float = -1.0
## 静电演出强度系数（M4 无障碍「静电强度」档）：mode 按设置写入，
## 1.0 = 标准、<1 = 低（消散撕裂幅度与脸部增亮同比例收敛）。只管演出，不管规则。
var fx_static_scale: float = 1.0

var _screens: HorrorScreens
var _player: Node3D
var _nav_path: Callable
var _nav_snap: Callable
var _caught_cb: Callable
var _gaze: Callable
var _room_at: Callable
var _room_center: Callable
var _floor_of_room: Callable
var _screen_room_floor: Dictionary = {}
var _path: PackedVector3Array = PackedVector3Array()
var _path_idx: int = 0
var _repath_timer: float = 0.0
var _spawn_retry_timer: float = 0.0
## 只有 on_herald_due 尝试生成失败（无合格出生房）后才挂起重试；
## 预告未到期时 tick 绝不生成——「屏幕先播、7 秒后到」是硬规则。
var _spawn_pending: bool = false
var _visual: Node3D
var _rig: HumanoidRig
var _face_mat: StandardMaterial3D
var _hitbox: Area3D
var _anim_speed: float = 0.0
var _breath_t: float = 0.0

static var _static_texture: ImageTexture


func _ready() -> void:
	_build_visual()
	_build_hitbox()
	visible = false


## ctx 键：cfg（数据 stalker 段）/ cooldown_sec / screens / player /
## screens_data（data.screens 行数组）/ nav_path(from,to)->PackedVector3Array /
## gaze()->bool / room_at(pos)->String / room_center(room)->Vector3（未知房返回非有限值）/
## floor_of_room(room)->String。progression 可传可不传（状态机不查进程真值）。
func setup(ctx: Dictionary) -> void:
	var cfg: Dictionary = ctx.get("cfg", {})
	if not cfg.is_empty():
		walk_speed = float(cfg.get("walk_speed", walk_speed))
		freeze_gaze_sec = float(cfg.get("freeze_gaze_sec", freeze_gaze_sec))
		hits_to_disperse = int(cfg.get("hits_to_disperse", hits_to_disperse))
		gaze_cone_deg = float(cfg.get("gaze_cone_deg", gaze_cone_deg))
		gaze_max_dist = float(cfg.get("gaze_max_dist", gaze_max_dist))
		gaze_decay_rate = float(cfg.get("gaze_decay_rate", gaze_decay_rate))
		spawn_min_dist = float(cfg.get("spawn_min_dist", spawn_min_dist))
		disperse_sec = float(cfg.get("disperse_sec", disperse_sec))
		catch_dist = float(cfg.get("catch_dist", catch_dist))
		catch_sec = float(cfg.get("catch_sec", catch_sec))
	cooldown_sec = float(ctx.get("cooldown_sec", cooldown_sec))
	_screens = ctx.get("screens", null)
	_player = ctx.get("player", null)
	_nav_path = ctx.get("nav_path", Callable())
	_nav_snap = ctx.get("nav_snap", Callable())
	_caught_cb = ctx.get("caught", Callable())
	_gaze = ctx.get("gaze", Callable())
	_room_at = ctx.get("room_at", Callable())
	_room_center = ctx.get("room_center", Callable())
	_floor_of_room = ctx.get("floor_of_room", Callable())
	_screen_room_floor.clear()
	for row in ctx.get("screens_data", []):
		if row is Dictionary:
			var room := String(row.get("room", ""))
			if room != "":
				_screen_room_floor[room] = String(row.get("floor", ""))


## 真实预告入口：提交 screens 预告并转 HERALDED；实体在 on_herald_due 到期后才生成。
## 仅 DORMANT 可起，楼梯间不是合格目标（禁区规则在入口就成立）。
func start_herald(room: String) -> bool:
	if state != DORMANT or room.begins_with("stairwell"):
		return false
	target_room = room
	state = HERALDED
	_spawn_retry_timer = 0.0
	_spawn_pending = false
	if _screens != null:
		_screens.submit_herald(room, {"figure": "anchor", "stalker": true})
	return true


## 导演已把预告提交进 screens 时用这条认领（mode 识别 figure=="anchor" 的导演预告后调用），
## 不重复提交，其余语义与 start_herald 相同。
func adopt_herald(room: String) -> bool:
	if state != DORMANT or room.begins_with("stairwell"):
		return false
	target_room = room
	state = HERALDED
	_spawn_retry_timer = 0.0
	_spawn_pending = false
	return true


## 无预告模式（M4）的直接生成：跳过 7 秒预告窗，立即尝试实体生成。
## DORMANT 时以 room 为目标房；已 HERALDED 且目标房相同（主播自提预告被
## 压掉的那条）时同样在此落位。其余状态不抢。生成规则与 on_herald_due
## 完全共用 _try_spawn（最远屏幕房/贴网格/禁区），只差「不经屏幕」。
func spawn_now(room: String) -> bool:
	if state == DORMANT:
		if room.begins_with("stairwell"):
			return false
		target_room = room
	elif state == HERALDED and target_room == room:
		pass
	else:
		return false
	if _try_spawn():
		return true
	state = HERALDED
	_spawn_pending = true
	_spawn_retry_timer = 0.5
	return false


## 预告到期（mode 在 screens.advance 交付后调用）：尝试实体生成，
## 成功转 HUNTING；无合格出生房时保持 HERALDED 挂起、由 tick 重试。
## 自验到期：队列里若还有本目标房的未到期预告，说明调用方抢跑，直接拒绝——
## 生成时机只认 screens 时钟，不认调用方的自觉。
func on_herald_due() -> bool:
	if state != HERALDED:
		return false
	if _screens != null:
		for item in _screens.pending():
			if item is Dictionary and String(item.get("room", "")) == target_room:
				return false
	if _try_spawn():
		return true
	_spawn_pending = true
	return false


## 受击 = 信号干扰计数。仅巡猎/凝滞中有效；满阈值走照射同一条消散路径。
func register_hit() -> bool:
	if state != HUNTING and state != FROZEN:
		return false
	hits += 1
	if hits >= hits_to_disperse:
		_disperse()
	return true


func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	match state:
		HERALDED:
			if _spawn_pending:
				_spawn_retry_timer -= dt
				if _spawn_retry_timer <= 0.0:
					_spawn_retry_timer = 0.5
					if _try_spawn():
						_spawn_pending = false
		HUNTING:
			_tick_hunting(dt)
		FROZEN:
			_tick_frozen(dt)
		DISPERSED:
			state_timer -= dt
			_flicker_visual()
			if state_timer <= 0.0:
				visible = false
				_reset_visual_fx()
				state = COOLDOWN
				state_timer = cooldown_sec
		COOLDOWN:
			state_timer -= dt
			if state_timer <= 0.0:
				_to_dormant()
		_:
			pass
	_drive_visual(dt)


## 造型驱动（M2.5）：骨架走 HumanoidRig 的运动学（巡猎按实际位移速度摆腿摆臂、
## 站定时回待机），呼吸微浮叠在造型根上，静电脸的噪点贴图持续滚动（信号不稳感）。
## 逻辑组测试里 tick 注入时间即可驱动，不依赖真实渲染帧。
func _drive_visual(dt: float) -> void:
	if _rig != null:
		_rig.update(dt, _anim_speed if state == HUNTING else 0.0)
	if _visual != null and state != DISPERSED:
		_breath_t += dt
		_visual.position.y = sin(_breath_t * 1.5) * 0.006
	if _face_mat != null:
		_face_mat.uv1_offset.y = fmod(_face_mat.uv1_offset.y - dt * 0.45, 1.0)


func _tick_hunting(dt: float) -> void:
	if _in_ban_zone():
		_to_dormant()
		return
	if _update_catch(dt):
		return
	if _gaze_active():
		state = FROZEN
		_tick_frozen(dt)
		return
	# 照射计时在巡猎中按衰减率回落（不清零）：再次对视时接着累计。
	if gaze_time > 0.0:
		gaze_time = maxf(0.0, gaze_time - gaze_decay_rate * dt)
	var before := global_position
	_move_along_path(dt)
	_anim_speed = (global_position - before).length() / dt if dt > 0.0 else 0.0


func _tick_frozen(dt: float) -> void:
	if _in_ban_zone():
		_to_dormant()
		return
	if _update_catch(dt):
		return
	if not _gaze_active():
		state = HUNTING
		return
	gaze_time += dt
	if gaze_time >= freeze_gaze_sec:
		_disperse()


## 禁区判定：玩家进了楼梯间，或主播自己踩进了楼梯间，遭遇即结束。
func _in_ban_zone() -> bool:
	if _room_at.is_valid():
		var player_room := String(_room_at.call(_player_pos()))
		if player_room.begins_with("stairwell"):
			return true
		var own_room := String(_room_at.call(global_position))
		if own_room.begins_with("stairwell"):
			return true
	return target_room.begins_with("stairwell")


func _gaze_active() -> bool:
	return _gaze.is_valid() and bool(_gaze.call())


func _player_pos() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position
	return Vector3.INF


func _try_spawn() -> bool:
	if target_room.begins_with("stairwell"):
		_to_dormant()
		return false
	var player_pos := _player_pos()
	if not player_pos.is_finite() or not _room_center.is_valid() or not _floor_of_room.is_valid():
		return false
	var player_floor := String(_floor_of_room.call(String(_room_at.call(player_pos)) if _room_at.is_valid() else ""))
	if player_floor == "":
		player_floor = String(_floor_of_room.call(target_room))
	var best_room := ""
	var best_dist := -1.0
	for room in _screen_room_floor.keys():
		if String(_screen_room_floor[room]) != player_floor:
			continue
		if String(room).begins_with("stairwell"):
			continue
		var center: Vector3 = _room_center.call(String(room))
		if not center.is_finite():
			continue
		var dist := center.distance_to(player_pos)
		if dist >= spawn_min_dist and dist > best_dist:
			best_dist = dist
			best_room = String(room)
	if best_room == "":
		return false
	spawn_room = best_room
	global_position = _nav_spawn_position(best_room, player_pos)
	last_spawn_pos = global_position
	hits = 0
	gaze_time = 0.0
	catch_time = 0.0
	_path = PackedVector3Array()
	_path_idx = 0
	_repath_timer = 0.0
	visible = true
	if _hitbox != null:
		_hitbox.monitorable = true
	state = HUNTING
	return true


## 出生落位（M2 修正 M1 的房间中心落位）：沿「出生房中心→玩家」导航路径走 1.2m。
## 路径点由导航服务器给出、天然在网格上；走开 1.2m 同时离开房间中心——会议桌等
## 大件占位多在中心（M1 捕获实证）。无可用路径时退回中心 + nav_snap 吸附。
func _nav_spawn_position(room: String, player_pos: Vector3) -> Vector3:
	var center: Vector3 = _room_center.call(room)
	var pos := center
	var on_path := false
	if _nav_path.is_valid():
		var path: PackedVector3Array = _nav_path.call(center, player_pos)
		if path.size() >= 2:
			pos = _walk_along(path, 1.2)
			on_path = true
	if _nav_snap.is_valid():
		var snapped: Vector3 = _nav_snap.call(pos)
		if snapped.is_finite():
			spawn_nav_dist = pos.distance_to(snapped)
			if not on_path:
				pos = snapped
	elif on_path:
		spawn_nav_dist = 0.0
	return pos


## 沿路径从首点起走 dist 米，返回落点（路径总长不足时返回末点）。
static func _walk_along(path: PackedVector3Array, dist: float) -> Vector3:
	var remaining := dist
	for i in range(1, path.size()):
		var seg := path[i] - path[i - 1]
		var len := seg.length()
		if len <= 0.001:
			continue
		if remaining <= len:
			return path[i - 1] + seg / len * remaining
		remaining -= len
	return path[path.size() - 1]


## 外部强制回 DORMANT（mode 抓获回滚/调试用）：与自然消散不同路，不进冷却。
func reset_to_dormant() -> void:
	catch_time = 0.0
	_to_dormant()


## 抓获计时（HUNTING/FROZEN 共用）：贴身累计满 catch_sec 触发一次抓获。
## 返回 true 表示本 tick 已抓获（状态已回 DORMANT，调用方不要再推进本帧逻辑）。
func _update_catch(dt: float) -> bool:
	var player_pos := _player_pos()
	if not player_pos.is_finite() or global_position.distance_to(player_pos) >= catch_dist:
		catch_time = maxf(0.0, catch_time - dt)
		return false
	catch_time += dt
	if catch_time < catch_sec:
		return false
	catch_time = 0.0
	caught_count += 1
	_to_dormant()
	if _caught_cb.is_valid():
		_caught_cb.call()
	return true


func _disperse() -> void:
	hits = 0
	gaze_time = 0.0
	catch_time = 0.0
	_anim_speed = 0.0
	_path = PackedVector3Array()
	_path_idx = 0
	if _hitbox != null:
		_hitbox.monitorable = false  # 消散中不再吃弹（register_hit 本来也按状态拒）
	state = DISPERSED
	state_timer = disperse_sec
	visible = true


func _to_dormant() -> void:
	state = DORMANT
	_spawn_pending = false
	target_room = ""
	spawn_room = ""
	hits = 0
	gaze_time = 0.0
	catch_time = 0.0
	_anim_speed = 0.0
	state_timer = 0.0
	_path = PackedVector3Array()
	_path_idx = 0
	if _hitbox != null:
		_hitbox.monitorable = false  # 潜伏期无实体：节点 visible 关不掉物理，必须显式关受击体
	visible = false


func _move_along_path(dt: float) -> void:
	var player_pos := _player_pos()
	if not player_pos.is_finite():
		return
	_repath_timer -= dt
	if _path_idx >= _path.size() or _repath_timer <= 0.0:
		if _nav_path.is_valid():
			_path = _nav_path.call(global_position, player_pos)
			_path_idx = 0
			# 路径首点通常是自身吸附点，跳过避免原地一步。
			if _path.size() > 1 and _path[0].distance_to(global_position) < 0.05:
				_path_idx = 1
		_repath_timer = 0.5
	var budget := walk_speed * dt
	while budget > 0.0 and _path_idx < _path.size():
		var target: Vector3 = _path[_path_idx]
		target.y = global_position.y if absf(target.y - global_position.y) > 1.2 else target.y
		var to := target - global_position
		var dist := to.length()
		if dist <= budget:
			global_position = target
			_path_idx += 1
			budget -= dist
		else:
			global_position += to / dist * budget
			budget = 0.0
	if _path_idx < _path.size():
		var ahead: Vector3 = _path[_path_idx]
		if Vector2(ahead.x - global_position.x, ahead.z - global_position.z).length() > 0.05:
			rotation.y = atan2(-(ahead.x - global_position.x), -(ahead.z - global_position.z))


func _flicker_visual() -> void:
	# 消散演出（M2.5 升级）：0.6 秒内形体明灭 + 横向撕裂（造型根正弦位移/拉伸，
	# 进程越深撕得越开）+ 静电脸增亮蔓延，最后整副形体熄灭进冷却。
	var k := 1.0 - clampf(state_timer / maxf(disperse_sec, 0.01), 0.0, 1.0)
	visible = int(state_timer * 18.0) % 2 == 0
	if _visual != null:
		_visual.position.x = sin(state_timer * 80.0) * 0.05 * (0.3 + k) * fx_static_scale
		_visual.scale = Vector3(1.0 + 0.3 * k * absf(sin(state_timer * 55.0)) * fx_static_scale, 1.0 - 0.15 * k * fx_static_scale, 1.0)
	if _face_mat != null:
		_face_mat.emission_energy_multiplier = 0.7 + 2.0 * k * fx_static_scale


## 消散演出收尾：造型根变换与脸部亮度还原，别把撕裂姿态带进下一次生成。
func _reset_visual_fx() -> void:
	if _visual != null:
		_visual.position = Vector3.ZERO
		_visual.scale = Vector3.ONE
	if _face_mat != null:
		_face_mat.emission_energy_multiplier = 0.7


# ============================================================
#  视觉（M2.5 造型做精）：复用主线 HumanoidRig 关节人形（与嫌犯/人质同源，
#  动画走 rig.update 的运动学摆动，不接 Enemy 的战斗姿态）——深色西装材质
#  分层（外套/胸口层/衬衫领口/领带/苍白手脸/黑发/皮鞋）+ 比例微错（纵拉 7%、
#  横收 6%，约 1.9m 高，还是个人，但比例悄悄不对）+ 静电噪点脸（贴图持续
#  滚动 = 信号不稳）。M1 的整盒占位至此退役。
# ============================================================

func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Body"
	add_child(_visual)
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.055, 0.055, 0.075)
	suit.roughness = 0.88
	var suit_light := StandardMaterial3D.new()  # 胸口层：比外套浅半档，西装分层
	suit_light.albedo_color = Color(0.10, 0.10, 0.12)
	suit_light.roughness = 0.8
	var pale := StandardMaterial3D.new()  # 手与头：不自然的灰白，像面具也像信号过曝
	pale.albedo_color = Color(0.42, 0.41, 0.42)
	pale.roughness = 0.6
	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.03, 0.03, 0.035)
	hair.roughness = 0.95
	var boots := StandardMaterial3D.new()
	boots.albedo_color = Color(0.04, 0.04, 0.05)
	boots.roughness = 0.45
	_rig = HumanoidRig.new()
	_rig.name = "Rig"
	_visual.add_child(_rig)
	_rig.build({"cloth": suit, "pants": suit, "skin": pale, "vest": suit_light, "helmet": hair, "boots": boots, "eyes": pale})
	# 不对劲的比例：整副骨架纵向拉长、横向收窄，走近了才察觉。
	_rig.scale = Vector3(0.94, 1.07, 0.94)
	# 姿势不用 rig 自带的 POSE_RELAXED（那是持枪者的放松姿：右小臂弯起 82°
	# 像端着不存在的枪）——主播双臂垂落、只留一点点僵硬的弯折，站着像在等直播。
	_rig.set_pose({
		"UpperArm_L": [6.0, 0.0, 7.0], "LowerArm_L": [7.0, 0.0, 0.0],
		"UpperArm_R": [6.0, 0.0, -7.0], "LowerArm_R": [7.0, 0.0, 0.0],
		"Chest": [3.0, 0.0, 0.0], "Head": [-2.0, 0.0, 0.0],
	})
	# 领口一截衬衫 + 领带：挂 Chest 关节正前方，随骨架一起动。
	var chest := _rig.joint("Chest")
	if chest != null:
		var shirt := StandardMaterial3D.new()
		shirt.albedo_color = Color(0.62, 0.63, 0.66)
		shirt.roughness = 0.9
		_rig_part(chest, shirt, Vector3(0.10, 0.24, 0.012), Vector3(0, 0.10, -0.158))
		var tie := StandardMaterial3D.new()
		tie.albedo_color = Color(0.16, 0.02, 0.03)
		tie.roughness = 0.85
		_rig_part(chest, tie, Vector3(0.045, 0.20, 0.014), Vector3(0, 0.08, -0.166))
	_face_mat = StandardMaterial3D.new()
	_face_mat.albedo_texture = _face_texture()
	# uv 滚动靠材质默认的 texture_repeat 开启（4.7 实测默认 true），不另设。
	_face_mat.emission_enabled = true
	_face_mat.emission = Color(0.75, 0.8, 0.85)
	_face_mat.emission_energy_multiplier = 0.7
	_face_mat.emission_texture = _face_mat.albedo_texture
	var face := MeshInstance3D.new()
	face.name = "FaceStatic"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.20, 0.26)
	quad.material = _face_mat
	face.mesh = quad
	# 挂 Head 关节：头颅方块在关节局部 (0,0.13,0)、前脸 z=-0.17，贴面略出 6mm。
	face.position = Vector3(0, 0.13, -0.176)
	face.rotation_degrees.y = 180.0
	var head := _rig.joint("Head")
	if head != null:
		head.add_child(face)
	else:
		face.position = Vector3(0, 1.72, -0.176)
		_visual.add_child(face)


func _rig_part(parent: Node, mat: Material, size: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)
	return mi


## 受击体（M2.5 命中接线）：一块与身体对齐的 Area3D，走主线分部位判定同层
## （Hitboxes.LAYER=32，Weapon 的弹道射线 collide_with_areas 命中它后按 meta
## 「target」认人——apply_hit_on_person 对非 Enemy/Hostage 不结算伤害，弹丸
## 停在体表，落点经 EventBus.shot_landed 由 mode 归因成 register_hit）。
## mask=0 不主动探测；monitorable 只在巡猎/凝滞开——Node3D 的 visible 关不掉
## 物理，潜伏/消散期必须显式关，否则能隔空打中不存在的主播。
func _build_hitbox() -> void:
	_hitbox = Area3D.new()
	_hitbox.name = "Hitbox"
	_hitbox.collision_layer = Hitboxes.LAYER
	_hitbox.collision_mask = 0
	_hitbox.monitoring = false
	_hitbox.monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.56, 1.95, 0.36)
	shape.shape = box
	shape.position = Vector3(0, 0.98, 0)
	_hitbox.add_child(shape)
	_hitbox.set_meta("target", self)
	_hitbox.set_meta("body_part", Hitboxes.TORSO)
	add_child(_hitbox)


## 静电噪点贴图：固定种子程序生成（不消耗全局 RNG 流），全场共用一份。
## 横行条纹压暗是信号质感：每 5 行一条暗带，滚动起来像老电视的行扫描。
static func _face_texture() -> ImageTexture:
	if _static_texture != null:
		return _static_texture
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261105
	var img := Image.create(48, 56, false, Image.FORMAT_L8)
	for y in 56:
		for x in 48:
			var v := rng.randf()
			if y % 5 == 4:
				v *= 0.45
			img.set_pixel(x, y, Color(v, v, v))
	_static_texture = ImageTexture.create_from_image(img)
	return _static_texture


## 镜面人影贴图（M4 销 M3 留账）：与脸同法生成的静电底噪上叠一副深色
## 人形剪影（头椭圆 + 肩身梯形，边缘用 smoothstep 软化）——镜子里先有
## 「噪点」、再有「噪点里站着一个人」，轮廓必须在满面噪点中读得出来：
## 剪影区把噪点压到 18%，形外保留全幅噪点与行扫描暗带。
## 剪影比例按 HorrorFigure 的同源尺度取：头心 y≈0.30、肩线 y≈0.46 起。
static var _mirror_texture_cache: ImageTexture

static func _mirror_texture() -> ImageTexture:
	if _mirror_texture_cache != null:
		return _mirror_texture_cache
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261114
	var w := 128
	var h := 150
	var img := Image.create(w, h, false, Image.FORMAT_L8)
	for y in h:
		var v_y := float(y) / float(h - 1)
		for x in w:
			var v_x := float(x) / float(w - 1)
			var v := rng.randf()
			if y % 5 == 4:
				v *= 0.45
			# 头：椭圆（心 0.50/0.28，半径 0.175/0.20），边缘软化带
			var head_e := Vector2((v_x - 0.5) / 0.175, (v_y - 0.28) / 0.20).length()
			var m_head := 1.0 - smoothstep(0.82, 1.02, head_e)
			# 身：梯形（肩 y=0.44 半宽 0.15 → 裾 y=1.0 半宽 0.37），顶部软入
			var half_w := lerpf(0.15, 0.37, clampf((v_y - 0.44) / 0.56, 0.0, 1.0))
			var m_body := (1.0 - smoothstep(0.88, 1.03, absf(v_x - 0.5) / maxf(half_w, 0.01))) \
				* smoothstep(0.41, 0.45, v_y)
			var m := maxf(m_head, m_body)
			# 核心压暗 0.93（首版 0.82 实拍认不出人形：镜面自发光洗白）
			v *= 1.0 - 0.93 * m
			img.set_pixel(x, y, Color(v, v, v))
	_mirror_texture_cache = ImageTexture.create_from_image(img)
	return _mirror_texture_cache


## 抓获全屏静电贴图（M4 销 M2 留账）：与脸/镜面同法的大幅噪点
##（256×256，行扫描暗带同口径），给抓获覆膜当质感底，不再是纯色块。
static var _static_full_cache: ImageTexture

static func _static_full_texture() -> ImageTexture:
	if _static_full_cache != null:
		return _static_full_cache
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261121
	var img := Image.create(256, 256, false, Image.FORMAT_L8)
	for y in 256:
		for x in 256:
			var v := rng.randf()
			if y % 5 == 4:
				v *= 0.45
			img.set_pixel(x, y, Color(v, v, v))
	_static_full_cache = ImageTexture.create_from_image(img)
	return _static_full_cache
