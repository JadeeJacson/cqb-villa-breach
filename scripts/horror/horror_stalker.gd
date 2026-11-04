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
## 理由与替代关系见 docs/CHANNEL-ZERO-M1.md）。tick(dt) 可注入时间，测试不依赖真实帧。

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
var _face_mat: StandardMaterial3D

static var _static_texture: ImageTexture


func _ready() -> void:
	_build_visual()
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
				state = COOLDOWN
				state_timer = cooldown_sec
		COOLDOWN:
			state_timer -= dt
			if state_timer <= 0.0:
				_to_dormant()
		_:
			pass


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
	_move_along_path(dt)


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
	_path = PackedVector3Array()
	_path_idx = 0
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
	state_timer = 0.0
	_path = PackedVector3Array()
	_path_idx = 0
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
	# 消散占位表现：0.6 秒内形体明灭，真静电散射效果 M2 做精。
	visible = int(state_timer * 18.0) % 2 == 0


# ============================================================
#  视觉（M1 程序化占位，造型终稿 M2）：深色西装人形 1.9m + 静电脸
# ============================================================

func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Body"
	add_child(_visual)
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.07, 0.07, 0.09)
	suit.roughness = 0.9
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.04, 0.04, 0.05)
	dark.roughness = 0.95
	_part(suit, Vector3(0.16, 0.9, 0.2), Vector3(-0.1, 0.45, 0))   # 左腿
	_part(suit, Vector3(0.16, 0.9, 0.2), Vector3(0.1, 0.45, 0))    # 右腿
	_part(suit, Vector3(0.46, 0.65, 0.26), Vector3(0, 1.225, 0))   # 躯干（西装）
	_part(suit, Vector3(0.11, 0.62, 0.14), Vector3(-0.3, 1.22, 0)) # 左臂
	_part(suit, Vector3(0.11, 0.62, 0.14), Vector3(0.3, 1.22, 0))  # 右臂
	_part(dark, Vector3(0.24, 0.33, 0.26), Vector3(0, 1.735, 0))   # 头
	_face_mat = StandardMaterial3D.new()
	_face_mat.albedo_texture = _face_texture()
	_face_mat.emission_enabled = true
	_face_mat.emission = Color(0.75, 0.8, 0.85)
	_face_mat.emission_energy_multiplier = 0.7
	_face_mat.emission_texture = _face_mat.albedo_texture
	var face := MeshInstance3D.new()
	face.name = "FaceStatic"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.24)
	quad.material = _face_mat
	face.mesh = quad
	face.position = Vector3(0, 1.75, -0.136)
	face.rotation_degrees.y = 180.0
	_visual.add_child(face)


func _part(mat: Material, size: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	_visual.add_child(mi)
	return mi


## 静电噪点贴图：固定种子程序生成（不消耗全局 RNG 流），全场共用一份。
static func _face_texture() -> ImageTexture:
	if _static_texture != null:
		return _static_texture
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261105
	var img := Image.create(32, 40, false, Image.FORMAT_L8)
	for y in 40:
		for x in 32:
			var v := rng.randf()
			img.set_pixel(x, y, Color(v, v, v))
	_static_texture = ImageTexture.create_from_image(img)
	return _static_texture
