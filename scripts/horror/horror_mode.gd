extends Node3D
## 《零号频道》可运行入口：装配电视台（只建图，不刷敌人/人质/物证），
## 接上进程（HorrorProgression）/屏幕（HorrorScreens）/导演（HorrorDirector）三件套，
## 按玩家所在房间驱动 enter_room 事件。玩法真值在数据与三件套里，本脚本只做场景接线。
const Builder = preload("res://scripts/world/site/tv_station_mission_builder.gd")
const DATA_PATH := "res://data/horror/channel_zero.json"
const LEVEL_PATH := "res://data/levels/tv_station/tv_station.level.json"
const LIGHT_FACTORS := {"normal": 1.0, "blackout": 0.05, "broadcast": 0.4}

var director: HorrorDirector
var progression: HorrorProgression
var screens: HorrorScreens
var stalker: HorrorStalker
var current_room: String = ""
var lighting_state: String = "normal"
var last_subtitle: String = ""
var player: Player
var level_ready: bool = false
var build_error: String = ""
## 手电 flag：有玩家时每帧同步 Player.flashlight_on（玩家自带真手电，见 player.gd），
## mode 的这个值只作无玩家时的回落与测试注入口。
var flashlight_on: bool = true
var horror_difficulty: String = "normal"
## horror 出生配装覆盖：开局无枪（见 _apply_unarmed_start 的能力边界），pickup p17 后置位。
var unarmed: bool = true
var has_pistol: bool = false

var _data: Dictionary = {}
var _claimed_heralds: Array = []

var _rooms: Array = []
var _floors: Array = []
var _light_base: Dictionary = {}

func _ready() -> void:
	_setup()

func _setup() -> void:
	var data := _load_json(DATA_PATH)
	_data = data
	_load_level_rooms()
	if not data.is_empty():
		progression = HorrorProgression.new(data)
		screens = HorrorScreens.new(data)
		director = HorrorDirector.new(data, progression, screens)
		director.action_sink = Callable(self, "_on_director_action")
	var initialized: Dictionary = await Builder.initialize(self)
	if not bool(initialized.get("ok", false)):
		build_error = String(initialized.get("error", "builder_failed"))
		push_warning("[CHANNELZERO] build failed: " + build_error)
		return
	player = Player.new()
	player.position = Builder.get_player_entry_for(self)
	add_child(player)
	_apply_unarmed_start()
	_setup_stalker(data)
	level_ready = true
	print("[CHANNELZERO] level ready, entry=", player.position)

## 主播接线：依赖全部以 ctx 注入（导航走 SiteLevel.nav_path、房间/楼层/中心点走本类
## 对 level.json 的读法、gaze 在本类按玩家相机+真手电判定），状态机本体不碰场景细节。
func _setup_stalker(data: Dictionary) -> void:
	if data.is_empty():
		return
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	var meta: Dictionary = data.get("meta", {})
	var cooldowns: Dictionary = meta.get("stalker_cooldown_sec", {})
	stalker = HorrorStalker.new()
	stalker.name = "Stalker"
	add_child(stalker)
	stalker.setup({
		"cfg": data.get("stalker", {}),
		"cooldown_sec": float(cooldowns.get(horror_difficulty, 45.0)),
		"screens": screens,
		"progression": progression,
		"player": player,
		"screens_data": data.get("screens", []),
		"nav_path": Callable(level, "nav_path") if level != null else Callable(),
		"gaze": Callable(self, "_stalker_gaze"),
		"room_at": Callable(self, "_room_at"),
		"room_center": Callable(self, "_room_center"),
		"floor_of_room": Callable(self, "_floor_of_room"),
	})

## horror 出生配装覆盖（只在本模式内调既有接口，不改主线 Player/WeaponManager）：
## 全槽视图模型隐藏 + 弹匣/备弹清零，开局即无枪可打。能力边界见 docs/CHANNEL-ZERO-M1.md：
## WeaponManager 没有 add/unarmed 正式 API，P17 的真实授予与刀槽近战的彻底禁用留 M2。
func _apply_unarmed_start() -> void:
	unarmed = true
	if player == null or player.weapon_mgr == null:
		return
	for w in player.weapon_mgr.weapons:
		w.visible = false
		w.ammo_in_mag = 0
		w.mags.clear()

func _hide_weapons() -> void:
	if player == null or player.weapon_mgr == null:
		return
	for w in player.weapon_mgr.weapons:
		w.visible = false

## 测试/调试驱动口：直接给主播下预告（走 stalker 自己的 submit_herald 路径）。
func debug_force_herald(room: String) -> bool:
	if stalker == null:
		return false
	return stalker.start_herald(room)

## gaze 判定：手电开（玩家真手电状态）且主播在相机前向锥角内、距离内。
func _stalker_gaze() -> bool:
	if stalker == null or player == null or not is_instance_valid(player) or player.cam == null:
		return false
	flashlight_on = player.flashlight_on
	if not flashlight_on:
		return false
	var cam := player.cam
	var origin := cam.global_position
	var target := stalker.global_position + Vector3(0.0, 1.6, 0.0)
	var to := target - origin
	if to.length() > stalker.gaze_max_dist or to.length() < 0.01:
		return false
	var forward := -cam.global_transform.basis.z
	return rad_to_deg(forward.angle_to(to.normalized())) < stalker.gaze_cone_deg

## 房间中心点（bounds 中心 + 楼层标高）；未知房返回非有限值，调用方据此跳过。
func _room_center(room: String) -> Vector3:
	for row in _rooms:
		if not (row is Dictionary) or String(row.get("id", "")) != room:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() != 4:
			return Vector3.INF
		var elev := 0.0
		for f in _floors:
			if f is Dictionary and String(f.get("id", "")) == String(row.get("floor", "")):
				elev = float(f.get("elevation", 0.0))
		return Vector3((float(b[0]) + float(b[1])) * 0.5, elev, (float(b[2]) + float(b[3])) * 0.5)
	return Vector3.INF

func _floor_of_room(room: String) -> String:
	for row in _rooms:
		if row is Dictionary and String(row.get("id", "")) == room:
			return String(row.get("floor", ""))
	return ""

## 导演提交的预告里 figure=="anchor" 的是真实预告（主播意图），由主播认领；
## figure=="player_self"（ev_p_midnight）是玩家自己的未来影像，不生成实体。
## 主播自己 start_herald 的预告带 stalker 标记，已是 HERALDED，不重复认领。
func _claim_director_heralds() -> void:
	if screens == null or stalker == null:
		return
	for item in screens.pending():
		if not (item is Dictionary):
			continue
		var payload: Variant = item.get("payload", {})
		if not (payload is Dictionary) or String(payload.get("figure", "")) != "anchor":
			continue
		if payload.has("stalker"):
			continue
		var sig := String(item.get("room", "")) + "|" + str(float(item.get("due", 0.0)))
		if _claimed_heralds.has(sig):
			continue
		_claimed_heralds.append(sig)
		stalker.adopt_herald(String(item.get("room", "")))

func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

func _load_level_rooms() -> void:
	var level := _load_json(LEVEL_PATH)
	_rooms = level.get("rooms", [])
	_floors = level.get("floors", [])

func _physics_process(delta: float) -> void:
	if not level_ready or director == null:
		return
	if player == null or not is_instance_valid(player):
		return
	flashlight_on = player.flashlight_on
	if unarmed:
		_hide_weapons()
	var room := _room_at(player.global_position)
	if room != "" and room != current_room:
		current_room = room
		director.enter_room(room)
	elif room == "" and current_room != "":
		# 楼层判定落空（楼梯中段等）时不清空，避免在边界反复重触发。
		pass
	_claim_director_heralds()
	# 预告时钟由导演推进；到期交付里 figure=="anchor" 且正是主播在等的那条 → 实体生成。
	var due := director.advance(delta)
	if stalker != null:
		for item in due:
			if not (item is Dictionary):
				continue
			var payload: Variant = item.get("payload", {})
			if payload is Dictionary and String(payload.get("figure", "")) == "anchor" \
					and stalker.state == HorrorStalker.HERALDED \
					and stalker.target_room == String(item.get("room", "")):
				stalker.on_herald_due()
		stalker.tick(delta)

## 先定楼层（y 最接近的 elevation 且差 <1.7），再在该层 rooms 里做点内判定。
## level.json 的 bounds 是 [x_min, x_max, z_min, z_max]（与 Builder 的读法一致）。
func _room_at(at: Vector3) -> String:
	var best_floor := ""
	var best_diff := 1.7
	for row in _floors:
		if not (row is Dictionary):
			continue
		var diff := absf(at.y - float(row.get("elevation", 0.0)))
		if diff < best_diff:
			best_diff = diff
			best_floor = String(row.get("id", ""))
	if best_floor == "":
		return ""
	for row in _rooms:
		if not (row is Dictionary):
			continue
		if String(row.get("floor", "")) != best_floor:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() != 4:
			continue
		if at.x >= float(b[0]) and at.x <= float(b[1]) and at.z >= float(b[2]) and at.z <= float(b[3]):
			return String(row.get("id", ""))
	return ""

func interact(key: String) -> Array:
	if director == null:
		return []
	return director.notify("interact", key)

func pickup(key: String) -> Array:
	if director == null:
		return []
	if key == "p17":
		# 导演 flag "pistol" 在事件里落账；真实 P17 视图模型授予受 WeaponManager
		# 无 add API 所限，留 M2（见 docs/CHANNEL-ZERO-M1.md 留账）。
		has_pistol = true
	return director.notify("pickup", key)

## 灯光三态：系数乘在每盏灯的初始能量上（首次调用时逐灯记录，防重复相乘）。
func apply_lighting_state(state: String) -> void:
	lighting_state = state
	var factor := float(LIGHT_FACTORS.get(state, 1.0))
	for light in _collect_lights(self):
		var key: int = light.get_instance_id()
		if not _light_base.has(key):
			_light_base[key] = light.light_energy
		light.light_energy = float(_light_base[key]) * factor

func _collect_lights(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is OmniLight3D:
			out.append(child)
		out.append_array(_collect_lights(child))
	return out

func _on_director_action(action: Dictionary, _event_id: String) -> void:
	match String(action.get("type", "")):
		"subtitle":
			last_subtitle = String(action.get("text", ""))
			print("[CHANNELZERO] ", last_subtitle)
		"lighting":
			apply_lighting_state(String(action.get("state", "normal")))
		"sound":
			print("[CHANNELZERO] sound: ", String(action.get("id", "")))
		"spawn_shadow":
			print("[CHANNELZERO] spawn_shadow: ", String(action.get("room", "")))
		_:
			print("[CHANNELZERO] action: ", action)
