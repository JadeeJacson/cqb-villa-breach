extends Node
## Bot 学习系统 P0 · 记录层（遥测）—— 设计文档 BOT_LEARNING_DESIGN 第 3 节。
##
## 一局一份 JSONL：首行局元数据，随后是 4 Hz 轨迹采样与离散事件。
## 事件先缓冲成行、局末（或场景退出）一次性落盘，运行时不做任何文件 IO。
##
## 【接线口径】
## - 角色分类与 `scripts/replay/tactical_track.gd` 的 category 完全同源
##   （player/buddy/enemy/hostage/door/object），不另造一套。
## - 结算点的挂钩一律是「一行 Telemetry.evt(...)」：本模块只记账，
##   不读改任何结算数值、不参与判定。没有记录器在场时 evt() 是空转。
## - door_breach 没有单一结算点（开门入口有六处），改在本模块内订阅
##   EventBus.door_opened / door_kicked 这组既有广播并按门去重——
##   不往 door.gd 的每个入口散挂。方式推断：1 秒内有 kicked 广播记
##   kick_or_breach，否则记 open（推/拉/缓开无法从广播区分，见报告留账）。
## - first_contact 同理在本模块内去重：enemy._enter_combat 只报「接敌」，
##   本模块按敌人只留第一条，并按该敌人此前是否已挨打判先手方。
## - room_id 只在局元数据带了房间表时才算（main 从关卡定义组装的
##   LevelDefinition.rooms 导出；没有房间表的图样本 room 恒为空串，
##   房间层由离线工具按坐标 + 外部房间表补算，不在此硬凑）。
##
## 【开关】环境变量 CQB_TELEMETRY=0 关闭（main 在创建前问 enabled()）。
## 【输出】默认 user://telemetry/<map_id>/<yyyyMMdd-HHmmss>_<seed>.jsonl；
## meta.output_path 可指定完整路径（测试用），环境变量 CQB_TELEMETRY_DIR
## 可改目录（样本生成用）。
##
## 不注册 class_name（headless 全局类表口径，同 rooms.gd 先例）：
## 消费方一律 preload 后用静态入口 Telemetry.evt / actor_id / v3。

const Floors = preload("res://scripts/world/floors.gd")

const FORMAT := "cqb.telemetry"
const VERSION := 1
## BotProfile 尚未立项（设计 P2），版本号先占位；P2 落地后由 main 传入真值。
const PROFILE_VERSION := "p0-none"
const SAMPLE_DT := 0.25

static var active: Node = null

var _begun := false
var _flushed := false
var _meta: Dictionary = {}
var _lines: PackedStringArray = []
var _t := 0.0
var _sample_acc := 0.0
var _disc_acc := 0.0
var _actors: Array = []
var _player: Node = null
var _ids: Dictionary = {}
var _counters: Dictionary = {}
var _rooms: Array = []
var _contacted: Dictionary = {}
var _damaged_enemies: Dictionary = {}
var _doors_opened: Dictionary = {}
var _doors_kicked: Dictionary = {}
var overhead_usec := 0


static func enabled() -> bool:
	return OS.get_environment("CQB_TELEMETRY") != "0"


## 角色分类：与 tactical_track.build() 的 category 判定逐字同口径。
static func role_of(node: Object) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node is Player:
		return "player"
	if node is Buddy:
		return "buddy"
	if node is Enemy:
		return "enemy"
	if node is Hostage:
		return "hostage"
	if node is Door:
		return "door"
	return "object"


static func v3(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]


## 结算点唯一入口：一行调用。无记录器/未开局时零成本返回。
static func evt(kind: String, fields: Dictionary) -> void:
	if active != null:
		active.record_event(kind, fields)


## 稳定角色 id（enemy#3 这种局内编号）；无记录器时退化为 role@实例id。
static func actor_id(node: Object) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if active != null:
		return active.id_for(node)
	return "%s@%d" % [role_of(node), node.get_instance_id()]


func id_for(node: Object) -> String:
	var iid := node.get_instance_id()
	if _ids.has(iid):
		return String(_ids[iid])
	var role := role_of(node)
	_counters[role] = int(_counters.get(role, 0)) + 1
	var label := "%s#%d" % [role, int(_counters[role])]
	_ids[iid] = label
	return label


func begin_round(meta: Dictionary) -> void:
	_meta = meta.duplicate(true)
	_rooms = _meta.get("rooms", [])
	_begun = true
	active = self
	EventBus.door_opened.connect(_on_door_opened)
	EventBus.door_kicked.connect(_on_door_kicked)
	_discover()


func bind_player(node: Node) -> void:
	_player = node
	if node != null:
		id_for(node)


func finish_round(result: Dictionary) -> void:
	if not _begun or _flushed:
		return
	var end_fields := {
		"won": bool(result.get("won", false)),
		"reason": String(result.get("reason", "")),
		"time": float(result.get("time", _t)),
		"kills": int(result.get("kills", 0)),
		"surrenders": int(result.get("surrenders", 0)),
		"arrests": int(result.get("arrests", 0)),
		"shots_fired": int(result.get("shots_fired", 0)),
		"shots_hit": int(result.get("shots_hit", 0)),
		"rank": String(result.get("rank", "")),
	}
	record_event("round_end", end_fields)
	_flush()


func record_event(kind: String, fields: Dictionary) -> void:
	if not _begun or _flushed:
		return
	var started := Time.get_ticks_usec()
	if kind == "first_contact":
		var foe := String(fields.get("enemy", ""))
		if foe == "" or _contacted.has(foe):
			return
		_contacted[foe] = true
		fields = fields.duplicate()
		fields["first_mover"] = "player" if _damaged_enemies.has(foe) else "enemy"
	elif kind == "hit":
		var victim := String(fields.get("victim", ""))
		if String(fields.get("victim_role", "")) == "enemy" and victim != "":
			_damaged_enemies[victim] = true
	# 信封字段（type/kind/t）后写：载荷里同名字段（如投掷物的 kind）不许覆盖信封。
	var row := {}
	for key in fields:
		row[key] = fields[key]
	row["type"] = "event"
	row["kind"] = kind
	row["t"] = snappedf(_t, 0.001)
	_lines.append(JSON.stringify(row))
	overhead_usec += Time.get_ticks_usec() - started


func _process(delta: float) -> void:
	if not _begun or _flushed:
		return
	_t += delta
	_sample_acc += delta
	_disc_acc += delta
	if _disc_acc >= 1.0:
		_disc_acc = 0.0
		_discover()
	if _sample_acc >= SAMPLE_DT:
		_sample_acc = 0.0
		_sample()


func _discover() -> void:
	var live: Array = []
	for a in _actors:
		if is_instance_valid(a) and not (a as Node).is_queued_for_deletion():
			live.append(a)
	_actors = live
	for group in ["enemies", "buddies", "hostages"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node3D and not _actors.has(node):
				_actors.append(node)
				id_for(node)
	if _player != null and is_instance_valid(_player) and not _actors.has(_player):
		_actors.append(_player)


func _sample() -> void:
	var started := Time.get_ticks_usec()
	var map_index := int(_meta.get("map_index", -1))
	for a in _actors:
		if not is_instance_valid(a):
			continue
		var node := a as Node3D
		var pos := node.global_position
		var row := {
			"type": "sample",
			"t": snappedf(_t, 0.001),
			"actor": id_for(node),
			"role": role_of(node),
			"pos": v3(pos),
			"floor": Floors.floor_of(map_index, pos.y) if map_index >= 0 else -1,
			"yaw": snappedf(node.global_rotation.y, 0.001),
			"stance": _stance_of(node),
			"hp": snappedf(float(node.get("hp")), 0.1) if node.get("hp") != null else -1.0,
			"state": _state_of(node),
			"room": _room_at(pos),
		}
		_lines.append(JSON.stringify(row))
	overhead_usec += Time.get_ticks_usec() - started


func _stance_of(node: Node) -> String:
	if node is Player:
		return "crouch" if (node as Player).is_crouched() else "stand"
	return "stand"


func _state_of(node: Node) -> String:
	if node is Enemy:
		var e := node as Enemy
		if e.is_dead:
			return "dead"
		return String(Enemy.State.keys()[int(e.get("state"))]).to_lower()
	if node is Buddy:
		var b := node as Buddy
		if b.is_dead:
			return "dead"
		if b.is_downed:
			return "downed"
		return String(Buddy.Order.keys()[int(b.get("order"))]).to_lower()
	if node is Hostage:
		return String(Hostage.State.keys()[int(node.get("state"))]).to_lower()
	if node is Player:
		return "dead" if (node as Player).is_dead else "alive"
	return ""


func _room_at(pos: Vector3) -> String:
	for r in _rooms:
		var bounds: Array = r.get("bounds", [])
		if bounds.size() != 4:
			continue
		if absf(pos.y - float(r.get("floor_elev", 0.0))) > 1.7:
			continue
		if pos.x >= float(bounds[0]) and pos.x <= float(bounds[1]) \
				and pos.z >= float(bounds[2]) and pos.z <= float(bounds[3]):
			return String(r.get("id", ""))
	return ""


func _on_door_kicked(door: Node) -> void:
	if door != null:
		_doors_kicked[door.get_instance_id()] = _t


func _on_door_opened(door: Node) -> void:
	if not _begun or _flushed or door == null or not (door is Node3D):
		return
	var iid := door.get_instance_id()
	if _doors_opened.has(iid):
		return
	_doors_opened[iid] = true
	var method := "open"
	if _doors_kicked.has(iid) and _t - float(_doors_kicked[iid]) <= 1.0:
		method = "kick_or_breach"
	record_event("door_breach", {
		"door": "door@%d" % iid,
		"method": method,
		"pos": v3((door as Node3D).global_position),
		"by": "",
	})


func _output_path() -> String:
	var override := String(_meta.get("output_path", ""))
	if override != "":
		return override
	var env_path := OS.get_environment("CQB_TELEMETRY_PATH")
	if env_path != "":
		return env_path
	var map_id := String(_meta.get("map_id", "unknown"))
	var dir := OS.get_environment("CQB_TELEMETRY_DIR")
	if dir == "":
		dir = "user://telemetry/" + map_id
	var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
	var path := dir.path_join("%s_%d.jsonl" % [stamp, int(_meta.get("seed", 0))])
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s_%d_%d.jsonl" % [stamp, int(_meta.get("seed", 0)), n])
		n += 1
	return path


func _flush() -> void:
	if _flushed:
		return
	_flushed = true
	if EventBus.door_opened.is_connected(_on_door_opened):
		EventBus.door_opened.disconnect(_on_door_opened)
	if EventBus.door_kicked.is_connected(_on_door_kicked):
		EventBus.door_kicked.disconnect(_on_door_kicked)
	var path := _output_path()
	var dir := path.get_base_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir) if dir.begins_with("user://") else dir)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("telemetry: cannot write " + path)
		return
	var meta := {
		"type": "meta",
		"format": FORMAT,
		"version": VERSION,
		"map_id": String(_meta.get("map_id", "")),
		"map_index": int(_meta.get("map_index", -1)),
		"mode": String(_meta.get("mode", "")),
		"op": int(_meta.get("op", 0)),
		"seed": int(_meta.get("seed", 0)),
		"difficulty": int(_meta.get("difficulty", 0)),
		"profile_version": PROFILE_VERSION,
		"defense_plan": _meta.get("defense_plan", {}),
		"defense_adaptation": bool(_meta.get("defense_adaptation", false)),
		"build": String(ProjectSettings.get_setting("application/config/version", "dev")),
		"started_unix": int(Time.get_unix_time_from_system()),
		"rooms": _rooms,
		"cover_points": _meta.get("cover_points", []),
	}
	file.store_line(JSON.stringify(meta))
	for line in _lines:
		file.store_line(line)
	file.close()
	_meta["written_path"] = path


func _exit_tree() -> void:
	if active == self:
		active = null
	if _begun and not _flushed:
		record_event("round_end", {"won": false, "reason": "scene_exit", "time": snappedf(_t, 0.001)})
		_flush()
