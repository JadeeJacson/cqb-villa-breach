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
	HorrorSettings.clear_all()  # M4：设置文件跨套件共享 user://，开跑先归零保确定性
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
	# M3 起 interact 触发键的合法域 = 电源节点 ∪ kind=interact 的交互点
	#（总控切断/手摇柄/楼顶控制台都是先落点位、再由事件消费）。
	for irow in _as_rows(data.get("interactables", [])):
		if irow is Dictionary and String(irow.get("kind", "")) == "interact":
			var iid := String(irow.get("id", ""))
			if iid != "" and not interact_ids.has(iid):
				interact_ids.append(iid)
	# 弹药点位以 gives 路由入账（pickup 触发键仍是磁带/武器本体，见 pickup_ids）。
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

	# ---------- M3 弹药点位账：首匣/首发 + 全部点位 = 资源总账，逐章对分章账 ----------
	var ammo_by_ch: Dictionary = {}
	var pistol_points := 0
	var shotgun_points := 0
	for irow in _as_rows(data.get("interactables", [])):
		if not (irow is Dictionary):
			continue
		var gives := String(irow.get("gives", ""))
		if gives == "pistol_ammo":
			var amt := int(irow.get("amount", 0))
			pistol_points += amt
			var ch := String(irow.get("chapter", ""))
			ammo_by_ch[ch] = int(ammo_by_ch.get(ch, 0)) + amt
		elif gives == "shotgun_ammo":
			shotgun_points += int(irow.get("amount", 0))
	var by_chapter: Dictionary = resources.get("pistol_ammo_by_chapter", {})
	var ammo_ch_ok := true
	for ch in by_chapter.keys():
		# ch1 的 12 发由 P17 首匣承担（pickup 本体授予），点位账从 ch2 起对表。
		var expected_points := int(by_chapter[ch]) - (12 if ch == "ch1" else 0)
		if int(ammo_by_ch.get(ch, 0)) != expected_points:
			ammo_ch_ok = false
	check("m3_ammo_points_balance_ledger", pistol_points + 12 == 45 and shotgun_points + 4 == 8 and ammo_ch_ok,
		{"pistol_points": pistol_points, "shotgun_points": shotgun_points, "by_chapter_points": ammo_by_ch})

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

	# ---------- M2 数据组：ch2 转正 / 吓点配比 / 交互点 / 3F 门禁 ----------
	var ch2_row := _find_row(chapters, "ch2")
	var ch2_events: Array = []
	var scare_counts := {"ambient": 0, "herald": 0, "encounter": 0}
	for e in events:
		if e is Dictionary and String(e.get("chapter", "")) == "ch2":
			ch2_events.append(e)
			var sc := String(e.get("scare", ""))
			if scare_counts.has(sc):
				scare_counts[sc] += 1
	check("m2_ch2_scope_events_and_scare_ratio", String(ch2_row.get("scope", "")) == "m2" and ch2_events.size() == 12 and events.size() <= 40
		and int(scare_counts["ambient"]) == 3 and int(scare_counts["herald"]) == 3 and int(scare_counts["encounter"]) == 2,
		{"scope": ch2_row.get("scope"), "ch2_events": ch2_events.size(), "total": events.size(), "scare": scare_counts})
	var interactables: Array = data.get("interactables", [])
	var inter_ids: Dictionary = {}
	var inter_errors: Array = []
	for row in interactables:
		if not (row is Dictionary):
			inter_errors.append("non_dict")
			continue
		var iid := String(row.get("id", ""))
		if iid == "" or inter_ids.has(iid):
			inter_errors.append("dup_or_empty:" + iid)
		inter_ids[iid] = true
		if _find_row(level.get("rooms", []), String(row.get("room", ""))).is_empty():
			inter_errors.append("bad_room:" + iid)
		if not ["interact", "pickup"].has(String(row.get("kind", ""))):
			inter_errors.append("bad_kind:" + iid)
		var pp: Array = row.get("pos", [])
		if pp.size() != 3:
			inter_errors.append("bad_pos:" + iid)
	for must in ["signin_sheet", "power_f1_main", "power_f2_main", "p17", "m870", "tape_hdd", "tape_mother", "tape_newsroom"]:
		if not inter_ids.has(must):
			inter_errors.append("missing:" + must)
	check("m2_interactables_valid", inter_errors.is_empty() and interactables.size() >= 12, {"errors": inter_errors, "count": interactables.size()})
	var prog3 := HorrorProgression.new(data)
	var stair3_initial := prog3.gate_unlocked("gate_stair_f3")
	prog3.achieve("power_f2_main")
	var stair3_power_only := prog3.gate_unlocked("gate_stair_f3")
	prog3.achieve("tape_hdd")
	check("m2_gate_stair_f3_needs_power_and_hdd", not stair3_initial and not stair3_power_only and prog3.gate_unlocked("gate_stair_f3"),
		{"initial": stair3_initial, "power_only": stair3_power_only, "both": prog3.gate_unlocked("gate_stair_f3")})
	# M2 导演组：2F 动线关键链（REC 教学 → 演播厅直播三段字幕 → 硬盘/复电 → 完成 ch2）
	_sink_log.clear()
	var trio3 := _make_trio(data)
	var d3: HorrorDirector = trio3["director"]
	d3.enter_room("corridor2")
	d3.enter_room("studio")
	var studio_subtitles := 0
	for row in _sink_log:
		if String(row.get("event_id", "")) == "ev_c2_studio_live" and String(row.action.get("type", "")) == "subtitle":
			studio_subtitles += 1
	d3.notify("pickup", "tape_hdd")
	d3.notify("interact", "power_f2_main")
	d3.enter_room("stairwell2")
	check("m2_ch2_director_chain", d3.has_fired("ev_c2_rec") and d3.has_fired("ev_c2_studio_live") and studio_subtitles >= 3
		and d3.has_fired("ev_c2_hdd") and d3.has_fired("ev_c2_power") and d3.completed_chapters().has("ch2"),
		{"fired": d3.fired(), "studio_subtitles": studio_subtitles, "completed": d3.completed_chapters()})

	# M4 设置逻辑组：默认值与写读往返（写盘后清掉，场景组以默认设置启动）
	HorrorSettings.clear_all()
	var s_def := HorrorSettings.load_settings()
	var def_ok: bool = String(s_def.get("difficulty", "")) == "normal" and bool(s_def.get("subtitles", false)) == true \
		and bool(s_def.get("photo_ack", true)) == false and bool(s_def.get("no_herald", true)) == false \
		and String(s_def.get("static_strength", "")) == "standard"
	s_def["difficulty"] = "hard"
	s_def["subtitles"] = false
	HorrorSettings.save_settings(s_def)
	var s_back := HorrorSettings.load_settings()
	check("m4_settings_defaults_and_roundtrip", def_ok and String(s_back.get("difficulty", "")) == "hard"
		and bool(s_back.get("subtitles", true)) == false,
		{"defaults_ok": def_ok, "back_difficulty": s_back.get("difficulty"), "back_subtitles": s_back.get("subtitles")})
	HorrorSettings.clear_all()
	# M4 章节资源包逻辑组：六章齐备、consumed 引用合法、kit 进程自洽
	var kit_by_ch: Dictionary = {}
	for row in data.get("chapter_start_kits", []):
		if row is Dictionary:
			kit_by_ch[String(row.get("chapter", ""))] = row
	var consumed_bad: Array = []
	for ch in kit_by_ch.keys():
		for cid in kit_by_ch[ch].get("consumed", []):
			if not inter_ids.has(String(cid)):
				consumed_bad.append(String(cid))
	check("m4_chapter_kits_cover_all_chapters", kit_by_ch.size() == 6 and consumed_bad.is_empty(),
		{"kits": kit_by_ch.keys(), "bad_consumed": consumed_bad})
	var prog_kit3 := HorrorProgression.new(data)
	prog_kit3.restore(kit_by_ch.get("ch3", {}).get("achieved", []), false)
	var prog_kitf := HorrorProgression.new(data)
	prog_kitf.restore(kit_by_ch.get("finale", {}).get("achieved", []), true)
	check("m4_kit_ch3_and_finale_self_consistent", prog_kit3.gate_unlocked("gate_stair_f3")
		and prog_kit3.is_achieved("tape_hdd") and prog_kitf.gate_unlocked("gate_roof")
		and prog_kitf.is_achieved("tape_hdd") and prog_kitf.is_achieved("tape_mother") and prog_kitf.is_achieved("tape_image"),
		{"ch3_stair_f3": prog_kit3.gate_unlocked("gate_stair_f3"), "finale_roof": prog_kitf.gate_unlocked("gate_roof")})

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

	# ---------- M2 场景组：灯板自发光 / broadcast 分组 / 英雄屏卡 / 真交互 ----------
	mode.apply_lighting_state("blackout")
	var fixtures_off: bool = mode.fixtures_emissive_on == false and mode.fixture_count() > 50
	mode.apply_lighting_state("normal")
	check("m2_fixture_emissive_follows_blackout", fixtures_off and mode.fixtures_emissive_on == true,
		{"fixtures": mode.fixture_count(), "off_in_blackout": fixtures_off, "on_in_normal": mode.fixtures_emissive_on})
	mode.apply_lighting_state("broadcast")
	var studio_sample: Dictionary = mode.room_light_sample("studio")
	var studio_color: Color = studio_sample.get("color", Color.BLACK)
	mode.apply_lighting_state("normal")
	var studio_restored: Dictionary = mode.room_light_sample("studio")
	var restored_color: Color = studio_restored.get("color", Color.BLACK)
	check("m2_broadcast_studio_red_onair_and_restore", studio_color.r > 0.9 and studio_color.g < 0.5
		and float(studio_sample.get("energy", 0.0)) > 0.9 and restored_color.g > 0.9,
		{"broadcast_color": studio_color, "broadcast_energy": studio_sample.get("energy"), "restored_color": restored_color})
	mode.screens.submit_herald("studio", {"figure": "anchor"})
	mode.update_hero_cards()
	check("m2_hero_card_shows_herald", mode.hero_card_state("scr_studio_wall") == "herald" and mode.hero_card_state("scr_control_wall") == "herald",
		{"studio_wall": mode.hero_card_state("scr_studio_wall"), "control_wall": mode.hero_card_state("scr_control_wall")})
	var aimed_front: Dictionary = mode.interactable_aimed(Vector3(5.0, 1.6, 20.4), Vector3(0, 0, -1))
	var aimed_back: Dictionary = mode.interactable_aimed(Vector3(5.0, 1.6, 20.4), Vector3(0, 0, 1))
	var aimed_far: Dictionary = mode.interactable_aimed(Vector3(5.0, 1.6, 26.0), Vector3(0, 0, -1))
	check("m2_interact_aim_api", String(aimed_front.get("id", "")) == "signin_sheet" and aimed_back.is_empty() and aimed_far.is_empty(),
		{"front": aimed_front.get("id", ""), "back_empty": aimed_back.is_empty(), "far_empty": aimed_far.is_empty()})
	if mode.player != null:
		mode.player.position = Vector3(5.0, 0.05, 20.4)
	var prompt_waited := 0
	while mode.prompt_visible != true and prompt_waited < 90:
		await get_tree().physics_frame
		prompt_waited += 1
	check("m2_interact_prompt_shows", mode.prompt_visible == true and String(mode.prompt_text).contains("签到"),
		{"prompt": mode.prompt_text, "waited": prompt_waited})

	# ---------- M4 场景组：难度三档 / 字幕 / 光敏警告 / 静电档 / 音量钳制 ----------
	mode.reload_settings()
	mode.set_difficulty("story")
	var cd_story: float = mode.stalker.cooldown_sec
	mode.set_difficulty("hard")
	var cd_hard: float = mode.stalker.cooldown_sec
	mode.set_difficulty("normal")
	check("m4_difficulty_three_tiers_cooldown_only", cd_story == 75.0 and cd_hard == 25.0
		and mode.stalker.cooldown_sec == 45.0
		and String(HorrorSettings.load_settings().get("difficulty", "")) == "normal",
		{"story": cd_story, "hard": cd_hard, "normal": mode.stalker.cooldown_sec})
	mode.set_subtitles(false)
	mode._show_subtitle("字幕关闭测试")
	var sub_off: bool = String(mode.last_subtitle) == "字幕关闭测试" and not mode.subtitle_label_visible()
	mode.set_subtitles(true)
	check("m4_subtitles_toggle_hides_label_not_text", sub_off and mode.subtitle_label_visible(),
		{"off_hidden": sub_off, "on_visible": mode.subtitle_label_visible()})
	var warn_before: bool = mode.warning_required()
	mode.acknowledge_photosensitivity()
	check("m4_photosensitivity_warning_ack_persists", warn_before and not mode.warning_required()
		and bool(HorrorSettings.load_settings().get("photo_ack", false)),
		{"before": warn_before, "after": mode.warning_required()})
	mode.set_static_strength("low")
	var fx_low: bool = mode.static_fx_scale() == 0.45 and mode.stalker.fx_static_scale == 0.45
	mode.apply_caught()
	var caught_low: float = mode.caught_overlay_alpha
	mode.set_static_strength("standard")
	check("m4_static_strength_scales_caught_overlay", fx_low and absf(caught_low - 0.95 * 0.45) < 0.01,
		{"fx_low": fx_low, "caught_alpha_low": caught_low})
	mode.set_volume_cap_db(-20.0)
	var snd_capped: Dictionary = mode.play_sound_event("mannequin_head")
	mode.set_volume_cap_db(0.0)
	var snd_base: Dictionary = mode.play_sound_event("distant_metal")
	mode.set_volume_cap_db(-6.0)
	check("m4_sound_volume_cap_clamps_burst_only", float(snd_capped.get("volume_db", 0.0)) == -20.0
		and (snd_capped.get("keys", []) as Array).has("impact_soft")
		and float(snd_base.get("volume_db", 0.0)) == -18.0,
		{"capped": snd_capped, "base": snd_base})
	HorrorSettings.clear_all()
	mode.reload_settings()

	# ---------- M5 收口组：字幕层级 / 节目单引导 / 值班装备卡 / 切枪循环 ----------
	# ① 字幕层必须压住视图枪（viewmodel_rig 的 CanvasLayer=5）——层号是唯一契约。
	var ui_layer: CanvasLayer = mode.get_node_or_null("HorrorUI")
	check("m5_horror_ui_layer_above_viewmodel", ui_layer != null and ui_layer.layer > 5 and ui_layer.layer < 10,
		{"layer": ui_layer.layer if ui_layer != null else -1})
	# ② 装备卡无枪不出卡（此组在任何 pickup 之前读）；无枪期手持手电、
	#    不许有任何枪件可见（FpsDirector 装配即点亮步枪视图是根因，M5 补丁）。
	var equip0: bool = not mode.get("_equip_box").visible
	var hand0: Dictionary = mode.handheld_state()
	# ③ 节目单链：签到 → 一章开门键 → 装备/磁带 → 上楼。power_f1_main 用直接
	#    achieve（本套件 409 行已触发过 ev_c1_power，事件不重发是既有语义）。
	var g0: Dictionary = mode.guide_state()
	mode.interact("signin_sheet")
	var g1: Dictionary = mode.guide_state()
	mode.interact("power_f1_main")   # 476 行的抓获回滚已把 ev_c1_power 回卷，真实路径可重发
	mode.pickup("p17")
	var g2: Dictionary = mode.guide_state()
	mode._update_equipment_card()
	var p17_row := ""
	for row in mode.get("_equip_rows"):
		if row["label"].visible:
			p17_row += String(row["label"].text)
	mode.pickup("m870")
	mode._update_equipment_card()
	var rows_now := 0
	var all_text := ""
	for row in mode.get("_equip_rows"):
		if row["label"].visible:
			rows_now += 1
			all_text += String(row["label"].text) + "|"
	mode.pickup("tape_guard_log")
	mode.director.notify("enter_room", "stairwell1")
	var g3: Dictionary = mode.guide_state()
	check("m5_guide_chain_tracks_progression",
		String(g0.get("main", "")).contains("签到表") and String(g0.get("chapter", "")) == "prologue"
		and String(g1.get("main", "")).contains("配电线缆间") and String(g1.get("next", "")).contains("保安室")
		and String(g2.get("main", "")).contains("值班日志")
		and String(g3.get("main", "")).contains("配电柜") and String(g3.get("chapter", "")) == "ch2",
		{"g0": g0, "g1": g1, "g2": g2, "g3": g3})
	check("m5_equip_card_rows_and_ammo", equip0 and p17_row.contains("P17") and p17_row.contains("12")
		and rows_now == 2 and all_text.contains("M870") and all_text.contains("4 /"),
		{"unarmed_hidden": equip0, "p17_row": p17_row, "rows": rows_now, "text": all_text})
	check("m5_unarmed_shows_flashlight_not_rifle", bool(hand0.get("torch", false)) and int(hand0.get("gun_views", -1)) == 0,
		{"hand0": hand0})
	# ④ 缺件回落：二章主线键齐了但母带还没拿——主线必须先喊母带（上楼顶要用），
	#    这是 roof 键（gate_roof 要三盘主线磁带）的软锁防线。
	mode.interact("power_f2_main")
	mode.pickup("tape_hdd")
	var g4: Dictionary = mode.guide_state()
	check("m5_guide_mother_tape_leftover_before_f3", String(g4.get("main", "")).contains("母带"),
		{"g4": g4})
	# ⑤ ch: 命名空间：二章 chapter_complete（stairwell2 事件）后 g_f2_up 记完成。
	mode.pickup("tape_mother")
	var g5: Dictionary = mode.guide_state()
	mode.director.notify("enter_room", "stairwell2")
	var g6: Dictionary = mode.guide_state()
	check("m5_guide_chapter_done_namespace",
		String(g5.get("main", "")).contains("上三楼")
		and String(g6.get("main", "")).contains("机房") and String(g6.get("chapter", "")) == "ch3",
		{"g5": g5, "g6": g6})
	# ⑥ 切枪循环：滚轮口径只在启用槽位间轮转——从手枪（槽 2）滚滚轮跳过禁用的
	#    步枪槽（0）落到霰弹（槽 1）再滚回来；全禁用（无枪期）原地不动。
	var wm = mode.player.weapon_mgr
	var idx_p17: int = mode._weapon_index("p17")
	var idx_m870: int = mode._weapon_index("m870")
	wm._switch_to(idx_p17)
	var w1 := 0
	while wm.current_index != idx_p17 and w1 < 120:
		await get_tree().physics_frame
		w1 += 1
	wm._cycle_slot(1)
	var w2 := 0
	while wm.current_index != idx_m870 and w2 < 120:
		await get_tree().physics_frame
		w2 += 1
	var cycled_fwd: int = wm.current_index
	wm._cycle_slot(-1)
	var w3 := 0
	while wm.current_index != idx_p17 and w3 < 120:
		await get_tree().physics_frame
		w3 += 1
	var cycled_back: int = wm.current_index
	# ⑥b 授予后：手电收起、真视图由切枪机构点亮（不许再有手电在手）。
	var hand1: Dictionary = mode.handheld_state()
	check("m5_granted_hides_torch_shows_gun", not bool(hand1.get("torch", true)) and int(hand1.get("gun_views", 0)) >= 1,
		{"hand1": hand1, "w1": w1, "w2": w2, "w3": w3})
	for kind in ["pistol", "rifle", "shotgun", "knife"]:
		wm.set_slot_enabled(kind, false)
	var frozen_idx: int = wm.current_index
	wm._cycle_slot(1)
	var frozen_after: int = wm.current_index
	check("m5_weapon_cycle_skips_disabled_slots",
		cycled_fwd == idx_m870 and cycled_back == idx_p17 and frozen_after == frozen_idx
		and not wm.slot_enabled("rifle"),
		{"p17": idx_p17, "m870": idx_m870, "fwd": cycled_fwd, "back": cycled_back,
			"frozen": frozen_after, "w1": w1, "w2": w2, "w3": w3})
	# ⑦ 引导开关与结局收卡：设置可关（不破坏氛围的玩家控制权）；结局后整卡收起。
	mode.set_guide(false)
	var guide_off: bool = not mode.get("_guide_box").visible
	mode.set_guide(true)
	mode.ending = "cut"
	mode._push_guide_label()
	var guide_end: bool = not mode.get("_guide_box").visible \
		and String(mode.guide_state().get("main", "")) == ""
	mode.ending = ""
	mode._push_guide_label()
	check("m5_guide_toggle_and_ending_hides", guide_off and guide_end,
		{"off": guide_off, "end_hidden": guide_end})
	# ⑧ 房间门牌：门洞旁挂房名牌（现实口径），任务文本里的房间要能被认出来——
	#    配电线缆间那块牌必须在 d_utility 的走廊侧（玩家找不着电缆室是本条的由来）。
	var plaques: Array = mode.plaque_info()
	var ptexts := PackedStringArray()
	var utility_at := Vector3.INF
	for row in plaques:
		ptexts.append(String(row.get("text", "")))
		if String(row.get("portal", "")) == "d_utility" and String(row.get("named", "")) == "utility":
			utility_at = row.get("pos", Vector3.INF)
	var utility_ok: bool = utility_at.is_finite() and utility_at.distance_to(Vector3(26.5, 1.6, 12.5)) < 1.6 \
		and utility_at.z > 12.5
	check("m5_room_plaques_name_doors", plaques.size() >= 30 and ptexts.has("配电线缆间")
		and ptexts.has("保安值班室") and utility_ok,
		{"count": plaques.size(), "utility_at": utility_at})
	# ⑨ 抓获回滚一致性（M5 留案兑现）：consumed/fired 必须与 achieved 同点回卷。
	#    旧账=合闸后、走到下一存档点前被抓 → 成就丢失+交互点已消费+事件永不重发
	#    = ev_c1_follow requires 永不满足卡章节链。全周期：激活→抓获→三态回卷→再激活可重发。
	var f3_row := {"id": "power_f3_main", "kind": "interact", "label": "服务器重启", "pos": [20.5, 7.8, 21.0], "room": "server"}
	mode.activate_interactable(f3_row)
	var f3_live: bool = mode.progression.is_achieved("power_f3_main") \
		and mode.get("_consumed_interact").has("power_f3_main") and mode.director.has_fired("ev_c3_server")
	mode.apply_caught()
	var f3_rolled: bool = not mode.progression.is_achieved("power_f3_main") \
		and not mode.get("_consumed_interact").has("power_f3_main") and not mode.director.has_fired("ev_c3_server")
	mode.activate_interactable(f3_row)
	var f3_redone: bool = mode.progression.is_achieved("power_f3_main") \
		and mode.director.has_fired("ev_c3_server") and mode.get("_consumed_interact").has("power_f3_main")
	check("m5_caught_rollback_keeps_events_consistent", f3_live and f3_rolled and f3_redone,
		{"live": f3_live, "rolled": f3_rolled, "redone": f3_redone})
	# ⑩ 表现力轮（M5）：雪花屏面/纸张/监控馈源/枪械展示/假镜——结构契约，
	#    观感走实拍验收。监控口径钉死：4 路馈源 + 阴影图归零（低清灰白无阴影）。
	var pres: Dictionary = mode.presentation_state()
	var read_count := 0
	for row in mode.get("_interactables"):
		if row is Dictionary and String(row.get("kind", "")) == "read":
			read_count += 1
	mode.activate_interactable({"id": "paper_guard_log", "kind": "read", "label": "值班日志", "doc": "guard_log"})
	var paper_opened: bool = bool(mode.presentation_state().get("paper_open", false))
	mode._close_paper()
	var pres2: Dictionary = mode.presentation_state()
	check("m5_presentation_screens_papers_cctv_guns",
		int(pres.get("screen_quads", 0)) >= 10 and int(pres.get("papers", 0)) >= 10
		and read_count >= 10 and paper_opened and not bool(pres2.get("paper_open", true))
		and int(pres.get("feeds", 0)) == 4 and int(pres.get("feed_quads", 0)) == 5
		and int(pres.get("feed_shadow_atlas", -1)) == 0
		and int(pres.get("gun_displays", 0)) == 2 and int(pres.get("gun_visible", 0)) == 2
		and mode.mirror_mesh_count() >= 3,
		{"pres": pres, "read_count": read_count, "paper_opened": paper_opened})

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
