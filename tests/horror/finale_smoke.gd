extends Node3D
## 《零号频道》M3 全程贯通冒烟：序章→终章完整事件链（纯逻辑组按真实动线
## 逐步驱动导演/进程/屏幕）+ 双结局分叉各跑一遍 + 假预告不生成 + act4 门禁
## 反转 + 独立存档往返 + mode 场景组（人影事件窗/镜面/act4 环境/继续恢复/
## 结局收束/抓获读盘回滚）。
## 跑法：Godot_console --headless --path . res://tests/horror/finale_smoke.tscn
const DATA_PATH := "res://data/horror/channel_zero.json"
const MODE_SCENE := "res://scenes/horror/channel_zero.tscn"

var checks: Array = []
var _sink_log: Array = []

func check(label: String, ok: bool, details: Variant = null) -> void:
	checks.append({"name": label, "ok": ok, "details": details})
	print("[FINALE] ", label, ": ", ok, " ", details)

func _record_sink(action: Dictionary, event_id: String) -> void:
	_sink_log.append({"action": action.duplicate(true), "event_id": event_id})

func _make_trio(data: Dictionary) -> Dictionary:
	var progression := HorrorProgression.new(data)
	var screens := HorrorScreens.new(data)
	var director := HorrorDirector.new(data, progression, screens)
	director.action_sink = Callable(self, "_record_sink")
	return {"progression": progression, "screens": screens, "director": director}

func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

## 推进预告时钟 7 秒并统计本批到期：真预告（figure=anchor 且非 fake）与
## 假预告分开计数——遭遇计数只认真预告的「意图交付」。
func _flush(screens: HorrorScreens, stats: Dictionary) -> void:
	for item in screens.advance(7.0):
		if not (item is Dictionary):
			continue
		var payload: Variant = item.get("payload", {})
		if not (payload is Dictionary) or String(payload.get("figure", "")) != "anchor":
			continue
		if bool(payload.get("fake", false)):
			stats["fake"] = int(stats.get("fake", 0)) + 1
		else:
			stats["real"] = int(stats.get("real", 0)) + 1

func _chapter_events(data: Dictionary, chapter: String) -> Array:
	var out: Array = []
	for row in data.get("events", []):
		if row is Dictionary and String(row.get("chapter", "")) == chapter:
			out.append(row)
	return out

func _ready() -> void:
	seed(20261105)
	HorrorSave.clear_all()
	HorrorSettings.clear_all()
	var data := _load_json(DATA_PATH)

	# ---------- 数据组 ----------
	var chapters: Dictionary = {}
	for row in data.get("chapters", []):
		if row is Dictionary:
			chapters[String(row.get("id", ""))] = row
	var events: Array = data.get("events", [])
	check("m3_events_40_scopes_m3", events.size() == 40
		and String(chapters["ch3"].get("scope", "")) == "m3"
		and String(chapters["ch4"].get("scope", "")) == "m3"
		and String(chapters["finale"].get("scope", "")) == "m3"
		and _chapter_events(data, "ch3").size() == 8
		and _chapter_events(data, "ch4").size() == 4
		and _chapter_events(data, "finale").size() == 3,
		{"total": events.size(), "ch3": _chapter_events(data, "ch3").size(),
			"ch4": _chapter_events(data, "ch4").size(), "finale": _chapter_events(data, "finale").size()})
	var scare := {"ambient": 0, "herald": 0, "encounter": 0}
	var herald_actions := 0
	for e in _chapter_events(data, "ch3"):
		var sc := String(e.get("scare", ""))
		if scare.has(sc):
			scare[sc] += 1
		for a in e.get("actions", []):
			if a is Dictionary and String(a.get("type", "")) == "herald":
				herald_actions += 1
	# scare 字段口径：镜面记 encounter（本体是遭遇，内含 herald 动作）、
	# 假人头记 ambient（声效惊吓，与 ch2 sound=ambient 同口径）；
	# 预告的真实密度看 herald 动作数 = 3（镜面/档案假预告/镜像）。
	check("m3_ch3_scare_ratio_and_herald_actions", int(scare["ambient"]) == 2 and int(scare["herald"]) == 2
		and int(scare["encounter"]) == 3 and herald_actions == 3,
		{"scare": scare, "herald_actions": herald_actions})

	# ---------- 全程链（结局 A：cut） ----------
	var trio := _make_trio(data)
	var d: HorrorDirector = trio["director"]
	var prog: HorrorProgression = trio["progression"]
	var scr: HorrorScreens = trio["screens"]
	var stats := {"real": 0, "fake": 0}
	# 序章 + 第一章
	d.enter_room("lobby")
	d.enter_room("security")
	d.notify("interact", "signin_sheet")
	d.enter_room("corridor1")
	_flush(scr, stats)
	d.enter_room("utility")
	d.notify("interact", "power_f1_main")
	d.enter_room("guard")
	d.notify("pickup", "p17")
	d.notify("pickup", "tape_guard_log")
	d.notify("pickup", "m870")
	d.enter_room("storage1")
	_flush(scr, stats)
	d.enter_room("meeting1")
	d.enter_room("office1f")
	d.enter_room("corridor1")
	_flush(scr, stats)
	d.enter_room("stairwell1")
	_flush(scr, stats)
	var ch1_done := d.completed_chapters() == ["ch1"]
	# 第二章
	d.enter_room("corridor2")
	_flush(scr, stats)
	d.enter_room("newsroom")
	d.notify("pickup", "tape_newsroom")
	_flush(scr, stats)
	d.enter_room("voice_booth")
	_flush(scr, stats)
	d.enter_room("equipment")
	d.notify("interact", "power_f2_main")
	d.enter_room("control_room")
	d.notify("pickup", "tape_hdd")
	d.enter_room("studio")
	d.notify("pickup", "tape_mother")
	d.enter_room("greenscreen")
	_flush(scr, stats)
	d.enter_room("edit")
	d.enter_room("office2")
	d.enter_room("stairwell2")
	var ch2_done := d.completed_chapters() == ["ch1", "ch2"]
	var roof_locked_mid := not prog.gate_unlocked("gate_roof")
	# 第三章
	d.enter_room("makeup")
	_flush(scr, stats)
	d.notify("pickup", "tape_makeup")
	d.enter_room("wardrobe")
	d.enter_room("archive")
	d.notify("pickup", "tape_archive")
	_flush(scr, stats)
	d.enter_room("server")
	d.notify("interact", "power_f3_main")
	_flush(scr, stats)
	d.notify("pickup", "tape_image")
	var roof_unlocked_late := prog.gate_unlocked("gate_roof")
	d.enter_room("stairwell3")
	var ch3_done := d.completed_chapters() == ["ch1", "ch2", "ch3"] and d.has_fired("ev_c4_start")
	# 第四章（act4 由 mode 在 sink 里落，逻辑组在此镜像同一开关）
	prog.set_act4_mode(true)
	var server_relocked := not prog.gate_unlocked("gate_server") and not prog.gate_unlocked("gate_studio")
	d.enter_room("studio")
	d.notify("interact", "power_cut")
	var server_flipped := prog.gate_unlocked("gate_server")
	d.notify("interact", "roof_crank")
	_flush(scr, stats)
	var ch4_done := d.completed_chapters() == ["ch1", "ch2", "ch3", "ch4"]
	# 终章（cut 分叉）
	d.enter_room("roof")
	d.notify("interact", "roof_cut")
	var tapes_all := true
	for t in ["tape_guard_log", "tape_newsroom", "tape_makeup", "tape_archive", "tape_mother", "tape_hdd", "tape_image"]:
		if not prog.is_achieved(t):
			tapes_all = false
	check("m3_full_chain_chapters_in_order", ch1_done and ch2_done and ch3_done and ch4_done
		and d.has_fired("ev_f_roof") and d.has_fired("ev_f_cut"),
		{"completed": d.completed_chapters(), "fired_count": d.fired().size()})
	check("m3_full_chain_seven_tapes", tapes_all, {"achieved": prog.achieved()})
	check("m3_herald_encounters_and_fake", int(stats["real"]) >= 6 and int(stats["fake"]) == 1,
		{"real_heralds_due": stats["real"], "fake_heralds_due": stats["fake"]})
	check("m3_gate_roof_needs_all_mainline_tapes", roof_locked_mid and roof_unlocked_late,
		{"locked_with_2_of_3": roof_locked_mid, "unlocked_with_3": roof_unlocked_late})
	check("m3_act4_gate_server_flip", server_relocked and server_flipped,
		{"relocked_in_act4": server_relocked, "opened_after_power_cut": server_flipped})
	var critical_missing: Array = []
	for e in events:
		if e is Dictionary and bool(e.get("critical", false)) and String(e.get("id", "")) != "ev_f_carry":
			if not d.has_fired(String(e.get("id", ""))):
				critical_missing.append(String(e.get("id", "")))
	check("m3_no_deadlock_all_criticals_fired", critical_missing.is_empty(), {"missing": critical_missing})

	# ---------- 结局 B（carry）：检查点兜底 + 非 critical 补驱直达终章 ----------
	# enter_checkpoint 只强制补发 critical（导演既定语义）：非 critical 的三盘
	# 磁带与两处收章事件按真实玩家动线补驱，补齐后才进楼顶走 carry 分叉。
	var trio2 := _make_trio(data)
	var d2: HorrorDirector = trio2["director"]
	var prog2: HorrorProgression = trio2["progression"]
	d2.enter_checkpoint("finale")
	d2.notify("pickup", "tape_newsroom")
	d2.notify("pickup", "tape_makeup")
	d2.notify("pickup", "tape_archive")
	d2.enter_room("stairwell2")
	d2.enter_room("stairwell3")
	d2.enter_room("roof")
	d2.notify("interact", "roof_carry")
	var tapes2 := true
	for t in ["tape_guard_log", "tape_newsroom", "tape_makeup", "tape_archive", "tape_mother", "tape_hdd", "tape_image"]:
		if not prog2.is_achieved(t):
			tapes2 = false
	var chapters2 := d2.completed_chapters()
	check("m3_carry_branch_via_checkpoint", d2.has_fired("ev_f_carry") and tapes2
		and chapters2.size() == 4 and chapters2.has("ch1") and chapters2.has("ch2")
		and chapters2.has("ch3") and chapters2.has("ch4"),
		{"completed": chapters2, "tapes": tapes2})

	# ---------- 存档逻辑组 ----------
	HorrorSave.clear_all()
	var sample := {"chapter": "ch3", "room": "stairwell3", "pos": [1.5, 6.8, 8.75],
		"achieved": ["power_f1_main", "tape_hdd"], "act4": false, "ammo": 21, "shotgun_ammo": 4,
		"has_pistol": true, "has_shotgun": false, "difficulty": "normal", "consumed": ["p17", "signin_sheet"]}
	HorrorSave.store_progress(sample)
	var back := HorrorSave.progress_of(HorrorSave.read_save())
	check("m3_save_progress_roundtrip", String(back.get("chapter", "")) == "ch3" and int(back.get("ammo", -1)) == 21
		and (back.get("achieved", []) as Array).has("tape_hdd") and (back.get("consumed", []) as Array).has("p17")
		and HorrorSave.ending_of(HorrorSave.read_save()) == "",
		{"back_chapter": back.get("chapter"), "back_ammo": back.get("ammo")})
	HorrorSave.store_ending("carry")
	var after_end := HorrorSave.read_save()
	check("m3_save_ending_clears_progress_keeps_badge", HorrorSave.progress_of(after_end).is_empty()
		and HorrorSave.ending_of(after_end) == "carry", {"ending": HorrorSave.ending_of(after_end)})
	HorrorSave.request_continue()
	var consume1 := HorrorSave.consume_continue_request()
	var consume2 := HorrorSave.consume_continue_request()
	check("m3_continue_flag_one_shot", consume1 and not consume2, {"first": consume1, "second": consume2})
	HorrorSave.clear_all()
	check("m3_save_clear_all", HorrorSave.read_save().is_empty(), {})

	# ---------- 场景组 ----------
	var packed: PackedScene = load(MODE_SCENE)
	var mode = packed.instantiate()
	add_child(mode)
	var waited := 0
	while mode.get("level_ready") != true and String(mode.get("build_error")) == "" and waited < 1800:
		await get_tree().physics_frame
		waited += 1
	check("m3_mode_fresh_start", mode.get("level_ready") == true and String(mode.current_chapter) == "prologue"
		and String(mode.ending) == "" and mode.progression.achieved().is_empty(),
		{"ready": mode.get("level_ready"), "chapter": mode.current_chapter, "achieved": mode.progression.achieved()})
	# 嘉宾椅人影：直播事件窗内存在、母带取走后消散
	mode.director.enter_room("studio")
	var guest_in: bool = mode.figure_present("guest_chair")
	mode.pickup("tape_mother")
	for i in 5:
		await get_tree().physics_frame
	check("m3_guest_chair_figure_window", guest_in and not mode.figure_present("guest_chair"),
		{"in_window": guest_in, "after_mother": mode.figure_present("guest_chair")})
	# 化妆间镜面：事件点亮静电人影、计时恢复
	mode.director.enter_room("makeup")
	var mirror_on: bool = mode.mirror_figure_on and mode.mirror_mesh_count() > 0
	mode.set("_mirror_timer", 0.05)
	for i in 10:
		await get_tree().physics_frame
	check("m3_mirror_figure_flashes_and_restores", mirror_on and not mode.mirror_figure_on,
		{"meshes": mode.mirror_mesh_count(), "on": mirror_on, "off_after": mode.mirror_figure_on})
	# 服装库双人影：进房在场、出房消散
	mode.director.enter_room("wardrobe")
	var dolls_in: bool = mode.figure_present("mannequin_1") and mode.figure_present("mannequin_2")
	if mode.player != null:
		mode.player.global_position = Vector3(16.0, 6.85, 13.75)
	var out_waited := 0
	while String(mode.current_room) != "corridor3" and out_waited < 90:
		await get_tree().physics_frame
		out_waited += 1
	check("m3_wardrobe_figures_despawn_on_exit", dolls_in and String(mode.current_room) == "corridor3"
		and not mode.figure_present("mannequin_1") and not mode.figure_present("mannequin_2"),
		{"in": dolls_in, "room": mode.current_room, "waited": out_waited})
	# act4 环境：事件落 act4 后进程切模式、冷却取下限 25、英雄屏 REC/氛围屏 off
	mode.progression.achieve("tape_image")
	mode.director.enter_room("stairwell3")
	for i in 3:
		await get_tree().physics_frame
	check("m3_mode_act4_environment", mode.progression.act4_mode() and mode.stalker.cooldown_sec == 25.0
		and mode.screens.screen_state("scr_lobby_main") == "rec"
		and mode.screens.screen_state("scr_office_tv") == "off",
		{"act4": mode.progression.act4_mode(), "cooldown": mode.stalker.cooldown_sec,
			"hero": mode.screens.screen_state("scr_lobby_main"), "ambient": mode.screens.screen_state("scr_office_tv")})
	# 继续恢复：写盘快照 + 立继续意图 → 重建 mode → 章/账/位置全还原
	mode.current_chapter = "ch3"
	mode.ammo_count = 23
	mode.capture_checkpoint("stairwell3")
	HorrorSave.request_continue()
	mode.queue_free()
	for i in 5:
		await get_tree().physics_frame
	var mode2 = packed.instantiate()
	add_child(mode2)
	waited = 0
	while mode2.get("level_ready") != true and String(mode2.get("build_error")) == "" and waited < 1800:
		await get_tree().physics_frame
		waited += 1
	var restored_pos: Vector3 = mode2.player.global_position if mode2.player != null else Vector3.INF
	check("m3_continue_restores_progress", mode2.get("level_ready") == true
		and String(mode2.current_chapter) == "ch3" and mode2.ammo_count == 23
		and mode2.progression.is_achieved("tape_hdd") and mode2.progression.is_achieved("tape_image")
		and restored_pos.distance_to(Vector3(1.5, 6.8, 8.75)) < 0.6,
		{"chapter": mode2.current_chapter, "ammo": mode2.ammo_count, "pos": restored_pos})
	# 楼顶定格 + cut 结局收束：人影散、灯光锁 blackout、主播禁生、结局落盘
	mode2.director.enter_room("roof")
	var stand_in: bool = mode2.figure_present("final_stand")
	mode2.interact("roof_cut")
	for i in 3:
		await get_tree().physics_frame
	check("m3_ending_cut_closes", stand_in and String(mode2.ending) == "cut"
		and String(mode2.lighting_state) == "blackout" and mode2.stalker_banned
		and not mode2.figure_present("final_stand")
		and HorrorSave.ending_of(HorrorSave.read_save()) == "cut"
		and HorrorSave.progress_of(HorrorSave.read_save()).is_empty(),
		{"ending": mode2.ending, "lighting": mode2.lighting_state, "stand_was": stand_in})
	# 抓获回滚优先读盘：盘面 ammo=7 覆盖内存账 99
	HorrorSave.store_progress({"chapter": "ch1", "room": "street", "pos": [0.6, 0.0, 28.0],
		"achieved": [], "act4": false, "ammo": 7, "shotgun_ammo": 0,
		"has_pistol": false, "has_shotgun": false, "difficulty": "normal", "consumed": []})
	mode2.ammo_count = 99
	mode2.apply_caught()
	check("m3_caught_prefers_disk_snapshot", mode2.ammo_count == 7 and mode2.caught_count >= 1,
		{"ammo": mode2.ammo_count, "caught": mode2.caught_count})
	HorrorSave.clear_all()

	# ---------- M4 章节选择（场景组续）：解锁规则 + kit 开局 + 直达终章 ----------
	# 建图校验是全局口径（wrong_nav_owner）：mode2 必须先释放（同上文
	# mode→mode2 的交接法），第三个实例才能干净建图。
	mode2.queue_free()
	for i in 5:
		await get_tree().physics_frame
	var mode3 = packed.instantiate()
	add_child(mode3)
	waited = 0
	while mode3.get("level_ready") != true and String(mode3.get("build_error")) == "" and waited < 1800:
		await get_tree().physics_frame
		waited += 1
	var locked_chapters: Array = mode3.available_chapters()
	var locked_start: bool = mode3.start_at_chapter("ch3")
	HorrorSave.store_ending("cut")
	var unlocked_all: bool = mode3.available_chapters().size() == 6
	var ch3_ok: bool = mode3.start_at_chapter("ch3")
	var ch3_pos: Vector3 = mode3.player.global_position if mode3.player != null else Vector3.INF
	check("m4_chapter_select_unlock_rules", locked_chapters == ["prologue"] and not locked_start and unlocked_all and ch3_ok
		and String(mode3.current_chapter) == "ch3" and mode3.progression.gate_unlocked("gate_stair_f3")
		and mode3.progression.is_achieved("tape_hdd") and mode3.has_pistol and mode3.ammo_count == 27
		and absf(ch3_pos.y - 6.8) < 1.7,
		{"locked": locked_chapters, "locked_start": locked_start, "unlocked_all": unlocked_all,
			"ch3_ok": ch3_ok, "chapter": mode3.current_chapter, "pos": ch3_pos, "ammo": mode3.ammo_count})
	var fin_ok: bool = mode3.start_at_chapter("finale")
	var roof_waited := 0
	while String(mode3.current_room) != "roof" and roof_waited < 120:
		await get_tree().physics_frame
		roof_waited += 1
	mode3.interact("roof_cut")
	for i in 3:
		await get_tree().physics_frame
	check("m4_chapter_select_finale_reaches_ending", fin_ok and String(mode3.current_room) == "roof"
		and String(mode3.ending) == "cut",
		{"fin_ok": fin_ok, "room": mode3.current_room, "ending": mode3.ending, "waited": roof_waited})
	HorrorSave.clear_all()
	HorrorSettings.clear_all()

	# ---------- 收尾 ----------
	var failures := checks.filter(func(x): return not x.ok).size()
	var report: Dictionary = {"scope": "channel_zero finale smoke", "engine": Engine.get_version_info().string, "checks": checks, "failures": failures}
	FileAccess.open("user://channel-zero-finale-smoke.json", FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("[FINALE-COMPLETE] checks=", checks.size(), " failures=", failures)
	if is_instance_valid(Effects.level_root):
		Effects.level_root = null
	for child in get_children():
		child.queue_free()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
