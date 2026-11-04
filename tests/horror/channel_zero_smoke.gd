extends Node3D
## 《零号频道》M0 冒烟：数据账 + 导演触发链 + 进程门禁 + 可运行场景接线。
## 与 site_tv_launch_smoke.gd 同形态（场景测试保 autoload 真实接线）。
## 跑法：Godot_console --headless --path . res://tests/horror/channel_zero_smoke.tscn
const Builder = preload("res://scripts/world/site/tv_station_mission_builder.gd")
const DATA_PATH := "res://data/horror/channel_zero.json"
const LEVEL_PATH := "res://data/levels/tv_station/tv_station.level.json"
const MODE_SCENE := "res://scenes/horror/channel_zero.tscn"

var checks: Array = []
var _sink_log: Array = []

func check(label: String, ok: bool, details: Variant = null) -> void:
	checks.append({"name": label, "ok": ok, "details": details})
	print("[CHANNELZERO] ", label, ": ", ok, " ", details)

func _record_sink(action: Dictionary, event_id: String) -> void:
	_sink_log.append({"action": action.duplicate(true), "event_id": event_id})

func _sink_has(event_id: String, type: String) -> bool:
	for row in _sink_log:
		if String(row.get("event_id", "")) == event_id and String(row.action.get("type", "")) == type:
			return true
	return false

func _make_trio(data: Dictionary) -> Dictionary:
	var progression := HorrorProgression.new(data)
	var screens := HorrorScreens.new(data)
	var director := HorrorDirector.new(data, progression, screens)
	director.action_sink = Callable(self, "_record_sink")
	return {"progression": progression, "screens": screens, "director": director}

## JSON 里的集合可能是 Array（行字典/字符串）或 Dictionary（id->行）；统一成行数组。
func _as_rows(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for row in value:
			out.append(row)
	elif value is Dictionary:
		if value.has("id"):
			out.append(value)
		else:
			for key in value:
				var row: Variant = value[key]
				if row is Dictionary:
					var copy: Dictionary = row.duplicate(true)
					copy["id"] = String(key)
					out.append(copy)
				else:
					out.append({"id": String(key), "value": row})
	return out

func _row_ids(value: Variant) -> Array:
	var out: Array = []
	for row in _as_rows(value):
		if row is Dictionary:
			var id := String(row.get("id", ""))
			if id != "":
				out.append(id)
		elif row is String:
			out.append(String(row))
	return out

func _find_row(value: Variant, id: String) -> Dictionary:
	for row in _as_rows(value):
		if row is Dictionary and String(row.get("id", "")) == id:
			return row
	return {}

func _sum_amounts(value: Variant) -> float:
	if value is float or value is int:
		return float(value)
	if value is Array:
		var total := 0.0
		for row in value:
			total += _sum_amounts(row)
		return total
	if value is Dictionary:
		for key in ["amount", "count", "value", "ammo"]:
			if value.has(key) and (value[key] is float or value[key] is int):
				return float(value[key])
		var total := 0.0
		for key in value:
			if key in ["id", "chapter", "label", "note"]:
				continue
			total += _sum_amounts(value[key])
		return total
	return 0.0

func _total_field(resources: Dictionary, keys: Array) -> float:
	for key in keys:
		if resources.has(key) and (resources[key] is float or resources[key] is int):
			return float(resources[key])
	return -1.0

func _is_hero_screen(row: Dictionary) -> bool:
	if bool(row.get("hero", false)) or bool(row.get("hero_screen", false)):
		return true
	return String(row.get("tier", "")) == "hero" or String(row.get("kind", "")) == "hero" or String(row.get("type", "")) == "hero"

func _find_light(node: Node) -> OmniLight3D:
	for child in node.get_children():
		if child is OmniLight3D:
			return child
		var found := _find_light(child)
		if found != null:
			return found
	return null

func _load_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	return JSON.parse_string(text)

func _ready() -> void:
	seed(20261105)
	# ---------- 数据组 ----------
	var parsed: Variant = _load_json(DATA_PATH)
	var level_parsed: Variant = _load_json(LEVEL_PATH)
	check("data_parse_ok", parsed is Dictionary and level_parsed is Dictionary, {"data": parsed is Dictionary, "level": level_parsed is Dictionary})
	var data: Dictionary = parsed if parsed is Dictionary else {}
	var level: Dictionary = level_parsed if level_parsed is Dictionary else {}
	var room_ids := _row_ids(level.get("rooms", []))
	var resources: Dictionary = data.get("resources", {})

	var chapters := _as_rows(data.get("chapters", []))
	var prologue := _find_row(data.get("chapters", []), "prologue")
	var ch1 := _find_row(data.get("chapters", []), "ch1")
	check("chapters_six_prologue_ch1_m0", chapters.size() == 6 and String(prologue.get("scope", "")) == "m0" and String(ch1.get("scope", "")) == "m0", {"count": chapters.size(), "prologue_scope": prologue.get("scope"), "ch1_scope": ch1.get("scope")})

	var events := _as_rows(data.get("events", []))
	check("events_count_within_budget", events.size() >= 13 and events.size() <= 40, {"count": events.size()})

	var pickup_ids := _row_ids(resources.get("weapons", []))
	pickup_ids.append_array(_row_ids(resources.get("tapes", [])))
	var interact_ids := _row_ids(data.get("power_nodes", []))
	interact_ids.append("signin_sheet")
	var trigger_errors: Array = []
	for row in events:
		if not (row is Dictionary):
			trigger_errors.append("non_dict_event")
			continue
		var trigger: Dictionary = row.get("trigger", {})
		var kind := String(trigger.get("kind", ""))
		var key := String(trigger.get("key", ""))
		match kind:
			"enter_room":
				if not room_ids.has(key):
					trigger_errors.append({"id": row.get("id"), "key": key})
			"pickup":
				if not pickup_ids.has(key):
					trigger_errors.append({"id": row.get("id"), "key": key})
			"interact", "power":
				if not interact_ids.has(key):
					trigger_errors.append({"id": row.get("id"), "key": key})
			_:
				trigger_errors.append({"id": row.get("id"), "kind": kind})
	check("event_trigger_keys_valid", trigger_errors.is_empty(), trigger_errors)

	var door_portals: Array = []
	for row in _as_rows(level.get("portals", [])):
		if row is Dictionary and String(row.get("kind", "")) == "door":
			door_portals.append(String(row.get("id", "")))
	var gate_errors: Array = []
	for row in _as_rows(data.get("gates", [])):
		if not (row is Dictionary):
			continue
		var gate_kind := String(row.get("kind", row.get("type", "")))
		var portal := String(row.get("portal", ""))
		if gate_kind == "door" and not door_portals.has(portal):
			gate_errors.append({"id": row.get("id"), "portal": portal})
		elif gate_kind == "stair" and portal != "":
			gate_errors.append({"id": row.get("id"), "portal": portal})
	check("gate_portals_match_level", gate_errors.is_empty(), gate_errors)

	var hero_by_floor: Dictionary = {}
	for row in _as_rows(data.get("screens", [])):
		if row is Dictionary and _is_hero_screen(row):
			var floor_id := String(row.get("floor", ""))
			hero_by_floor[floor_id] = int(hero_by_floor.get(floor_id, 0)) + 1
	var hero_class := HorrorScreens.new(data)
	var hero_ok := true
	var hero_details: Dictionary = {}
	for row in _as_rows(level.get("floors", [])):
		var floor_id := String(row.get("id", ""))
		var parsed_count := int(hero_by_floor.get(floor_id, 0))
		var class_count := hero_class.hero_screens_on_floor(floor_id).size()
		hero_details[floor_id] = {"parsed": parsed_count, "class": class_count}
		if parsed_count > 2 or class_count > 2:
			hero_ok = false
	check("hero_screens_max_two_per_floor", hero_ok, hero_details)

	var pistol_sum := _sum_amounts(resources.get("pistol_ammo_by_chapter", {}))
	var pistol_total := _total_field(resources, ["pistol_ammo_total", "pistol_total", "total_pistol_ammo"])
	var shotgun_sum := _sum_amounts(resources.get("shotgun_pickups", resources.get("shotgun_ammo_by_chapter", [])))
	var shotgun_total := _total_field(resources, ["shotgun_shells_total", "shotgun_ammo_total", "shotgun_total", "total_shotgun_ammo"])
	var tapes := _as_rows(resources.get("tapes", []))
	var mainline := 0
	for row in tapes:
		if row is Dictionary and (bool(row.get("mainline", false)) or String(row.get("kind", "")) == "mainline" or String(row.get("role", "")) == "mainline" or String(row.get("type", "")) == "mainline"):
			mainline += 1
	check("resources_ledger_balanced", int(pistol_sum) == 45 and int(pistol_total) == 45 and int(shotgun_sum) == 8 and int(shotgun_total) == 8 and tapes.size() == 7 and mainline == 3, {"pistol_sum": pistol_sum, "pistol_total": pistol_total, "shotgun_sum": shotgun_sum, "shotgun_total": shotgun_total, "tapes": tapes.size(), "mainline": mainline})

	# ---------- 导演组 ----------
	_sink_log = []
	var trio := _make_trio(data)
	var director: HorrorDirector = trio["director"]
	var trio_screens: HorrorScreens = trio["screens"]
	var trio_prog: HorrorProgression = trio["progression"]
	var signin_fired := director.enter_room("lobby")
	check("enter_lobby_fires_signin_with_subtitle", director.has_fired("ev_p_signin") and signin_fired.has("ev_p_signin") and _sink_has("ev_p_signin", "subtitle"), {"fired": signin_fired, "sink": _sink_log.size()})
	var fired_before := director.fired().size()
	var refired := director.enter_room("lobby")
	check("same_trigger_does_not_refire", refired.is_empty() and director.fired().size() == fired_before, {"refired": refired})
	director.notify("interact", "signin_sheet")
	var all_programme := true
	for row in _as_rows(data.get("screens", [])):
		if row is Dictionary and trio_screens.screen_state(String(row.get("id", ""))) != "programme":
			all_programme = false
	var herald_pending := false
	for entry in trio_screens.pending():
		if entry is Dictionary and String(entry.get("room", "")) == "lobby":
			herald_pending = true
	check("midnight_event_screens_and_herald", director.has_fired("ev_p_midnight") and _sink_has("ev_p_midnight", "lighting") and all_programme and herald_pending, {"sink_lighting": _sink_has("ev_p_midnight", "lighting"), "all_programme": all_programme, "herald_pending": herald_pending})
	var due_early: Array = director.advance(6.9)
	var due_late: Array = director.advance(0.2)
	var lobby_due := false
	for entry in due_late:
		if entry is Dictionary and String(entry.get("room", "")) == "lobby":
			lobby_due = true
	check("herald_due_after_delay", due_early.is_empty() and lobby_due, {"early": due_early.size(), "late": due_late.size()})
	director.enter_room("stairwell1")
	var follow_blocked := not director.has_fired("ev_c1_follow")
	trio_prog.achieve("power_f1_main")
	trio_prog.achieve("tape_guard_log")
	var follow_fired := director.enter_room("stairwell1")
	check("requires_gate_then_follow_completes_ch1", follow_blocked and follow_fired.has("ev_c1_follow") and director.completed_chapters().has("ch1"), {"blocked": follow_blocked, "fired": follow_fired, "completed": director.completed_chapters()})
	_sink_log = []
	var director2: HorrorDirector = _make_trio(data)["director"]
	director2.enter_room("lobby")
	var forced := director2.enter_checkpoint("ch1")
	check("checkpoint_forces_critical_only", forced.has("ev_p_midnight") and director2.has_fired("ev_p_midnight") and not director2.has_fired("ev_p_monitors"), {"forced": forced})

	# ---------- 进程组 ----------
	var prog := HorrorProgression.new(data)
	check("gates_initial_locks", not prog.gate_unlocked("gate_stair_f2") and not prog.gate_unlocked("gate_guard") and prog.gate_unlocked("gate_front"), {"front": prog.gate_unlocked("gate_front"), "guard": prog.gate_unlocked("gate_guard"), "stair_f2": prog.gate_unlocked("gate_stair_f2")})
	prog.achieve("power_f1_main")
	check("power_unlocks_guard_not_stair", prog.gate_unlocked("gate_guard") and not prog.gate_unlocked("gate_stair_f2"), {"guard": prog.gate_unlocked("gate_guard"), "stair_f2": prog.gate_unlocked("gate_stair_f2")})
	prog.achieve("tape_guard_log")
	check("tape_unlocks_stair_and_portal_listed", prog.gate_unlocked("gate_stair_f2") and prog.unlocked_portals().has("d_guard"), {"portals": prog.unlocked_portals()})
	prog.achieve("power_f3_main")
	var server_before_act4 := prog.gate_unlocked("gate_server")
	prog.set_act4_mode(true)
	check("act4_relocks_server_gate", server_before_act4 and not prog.gate_unlocked("gate_server"), {"before_act4": server_before_act4, "after_act4": prog.gate_unlocked("gate_server")})

	# ---------- 场景组 ----------
	var packed: PackedScene = load(MODE_SCENE)
	var mode = packed.instantiate()
	add_child(mode)
	var waited := 0
	while mode.get("level_ready") != true and String(mode.get("build_error")) == "" and waited < 1800:
		await get_tree().physics_frame
		waited += 1
	var state: Dictionary = Builder.state(mode)
	var summary: Dictionary = state.get("summary", {})
	var street := _find_row(level.get("rooms", []), "street")
	var sb: Array = street.get("bounds", [])
	var player_at: Vector3 = mode.player.global_position if mode.player != null else Vector3.INF
	var in_street := sb.size() == 4 and player_at.x >= float(sb[0]) and player_at.x <= float(sb[1]) and player_at.z >= float(sb[2]) and player_at.z <= float(sb[3])
	check("mode_scene_builds_31_rooms_player_on_street", mode.get("level_ready") == true and int(summary.get("rooms", 0)) == 31 and mode.player != null and in_street, {"ready": mode.get("level_ready"), "build_error": mode.get("build_error"), "rooms": summary.get("rooms"), "player_at": player_at, "waited_frames": waited})
	var utility := _find_row(level.get("rooms", []), "utility")
	var ub: Array = utility.get("bounds", [])
	if ub.size() == 4 and mode.player != null:
		mode.player.position = Vector3((float(ub[0]) + float(ub[1])) * 0.5, 0.05, (float(ub[2]) + float(ub[3])) * 0.5)
	var room_waited := 0
	while String(mode.get("current_room")) != "utility" and room_waited < 60:
		await get_tree().physics_frame
		room_waited += 1
	check("mode_room_detection_utility", String(mode.get("current_room")) == "utility", {"current_room": mode.get("current_room"), "waited_frames": room_waited})
	mode.interact("power_f1_main")
	var mode_prog: HorrorProgression = mode.progression
	check("mode_interact_power_broadcast_and_guard_gate", mode_prog != null and mode_prog.is_achieved("power_f1_main") and String(mode.get("lighting_state")) == "broadcast" and mode_prog.gate_unlocked("gate_guard"), {"lighting": mode.get("lighting_state"), "achieved": mode_prog.is_achieved("power_f1_main") if mode_prog != null else false})
	mode.apply_lighting_state("normal")
	var sample_light := _find_light(mode)
	var energy_normal := sample_light.light_energy if sample_light != null else -1.0
	mode.apply_lighting_state("blackout")
	var energy_blackout := sample_light.light_energy if sample_light != null else -1.0
	check("lighting_blackout_dims_lights", sample_light != null and energy_normal > 0.0 and energy_blackout < energy_normal * 0.2, {"normal": energy_normal, "blackout": energy_blackout})

	# ---------- 收尾 ----------
	var failures := checks.filter(func(x): return not x.ok).size()
	var report: Dictionary = {"scope": "channel_zero m0 smoke", "engine": Engine.get_version_info().string, "checks": checks, "failures": failures}
	FileAccess.open("user://channel-zero-smoke.json", FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("[CHANNELZERO-COMPLETE] checks=", checks.size(), " failures=", failures)
	if is_instance_valid(Effects.level_root):
		Effects.level_root = null
	for child in get_children():
		child.queue_free()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
