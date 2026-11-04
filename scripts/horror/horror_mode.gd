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
var current_room: String = ""
var lighting_state: String = "normal"
var last_subtitle: String = ""
var player: Player
var level_ready: bool = false
var build_error: String = ""

var _rooms: Array = []
var _floors: Array = []
var _light_base: Dictionary = {}

func _ready() -> void:
	_setup()

func _setup() -> void:
	var data := _load_json(DATA_PATH)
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
	level_ready = true
	print("[CHANNELZERO] level ready, entry=", player.position)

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

func _physics_process(_delta: float) -> void:
	if not level_ready or director == null:
		return
	if player == null or not is_instance_valid(player):
		return
	var room := _room_at(player.global_position)
	if room != "" and room != current_room:
		current_room = room
		director.enter_room(room)
	elif room == "" and current_room != "":
		# 楼层判定落空（楼梯中段等）时不清空，避免在边界反复重触发。
		pass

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
