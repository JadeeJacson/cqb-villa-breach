extends Node
## 快速状态回归，不创建完整关卡。使用内存成绩表和独立临时文件。
const Routes = preload("res://scripts/flow/menu_routes.gd")
const Records = preload("res://scripts/world/mall_reset/mall_reset_records.gd")
const Main = preload("res://scripts/main.gd")
const Missions = preload("res://scripts/world/missions.gd")

class LocalScores extends "res://scripts/core/game_state.gd":
    var writes := 0
    func save_settings() -> void:
        writes += 1

var checks := 0
var failed := 0


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)


func _ready() -> void:
    _run.call_deferred()


func _run() -> void:
    _check_scores()
    _check_records()
    _check_profiles()
    await _check_menu()
    print("[LAUNCH-STATE] checks=%d failed=%d" % [checks, failed])
    AudioManager.request_quit(1 if failed else 0)


func _check_scores() -> void:
    var state := LocalScores.new()
    state.daily_mode = true
    state.daily_seed = 20261130
    var ranks := ["F", "C", "B", "A", "S"]
    for a in ranks.size():
        for b in ranks.size():
            state.best_scores.clear()
            state.writes = 0
            state.record_rank(ranks[a])
            state.record_rank(ranks[b])
            check(state.best_scores.get("2026-11-30") == ranks[maxi(a, b)],
                "daily %s -> %s keeps max on the launch date" % [ranks[a], ranks[b]])
            check(state.writes == (2 if b > a else 1), "ties and worse ranks skip writes")
    state.daily_seed = 20261201
    state.record_rank("F")
    state.record_rank("?")
    state.select_daily(false)
    state.record_rank("S")
    check(state.best_scores == {"2026-11-30": "S", "2026-12-01": "F"}, "fresh day and invalid/non-daily ranks")
    state.free()


func _check_records() -> void:
    for daily in ["", "2026-11-30"]:
        for buddy in [true, false]:
            for variant in 3:
                var keys := {}
                for difficulty in GameState.DIFF_NAMES.size():
                    keys[Records.key_for(difficulty, buddy, variant, daily)] = true
                check(keys.size() == GameState.DIFF_NAMES.size(), "distinct keys per difficulty")
    var path := "user://test-mall-%d.cfg" % Time.get_ticks_usec()
    var old := "mall_reset_r3/d2/b0/v0/free"
    var evolved := Records.key_for(3, false, 0, "")
    check(Records.key_for(2, false, 0, "") == old, "existing nightmare key unchanged")
    check(Records.store(old, {"won": true, "elapsed": 100.0}, path) == OK, "store old")
    check(Records.store(evolved, {"won": true, "elapsed": 80.0}, path) == OK, "store evolved")
    check(Records.read_record(old, path).get("best_seconds") == 100.0, "old time unchanged")
    check(Records.read_record(evolved, path).get("runs") == 1, "independent evolved run count")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check_profiles() -> void:
    var state := LocalScores.new()
    var ids := ["rookie", "veteran", "ace", "evolved_g9i9"]
    for before in ids:
        for d in ids.size():
            state.bot_profile_id = before
            state.difficulty = d
            state.prepare_bot_profile()
            check(state.bot_profile_id == ids[d], "profile %s -> %s" % [before, ids[d]])
    Engine.set_meta("cqb_bot_profile_lock", true)
    state.bot_profile_id = "baseline_v0"
    state.prepare_bot_profile()
    check(state.bot_profile_id == "baseline_v0", "external selection remains locked")
    Engine.remove_meta("cqb_bot_profile_lock")
    state.free()


func _check_menu() -> void:
    GameState.mission = 1
    GameState.auto_start = false
    var main := Main.new()
    add_child(main)
    check(main.menu != null and main.menu.visible, "menu immediately interactive")
    await get_tree().process_frame
    await get_tree().process_frame
    check(not main.level_ready and main.map == null and main.gm == null, "no world prebuilt")
    check(main.find_children("*", "NavigationRegion3D").is_empty(), "no nav region")
    check(get_tree().get_nodes_in_group("enemies").is_empty(), "no actors")
    check(main.menu_cam != null and main.menu_cam.shot_count() > 0, "indoor preview")
    check(Missions.runtime_scene(1).ends_with("depot_reset_mission.tscn"), "depot runtime")
    check(Missions.runtime_scene(3).ends_with("mall_reset.tscn"), "mall runtime")
    check(Missions.runtime_scene(0).is_empty(), "standard action remains on main")
    for event in Routes.LINKS:
        check(main.menu.get_signal_connection_list(event).size() == 1, "one route per menu link")
    check(Routes.tdm_title({"mode": "ffa", "map": "motel"}, false) == "个人战 · 双环旅馆", "FFA title")
    check(Routes.tdm_title({"mode": "tdm", "map": "cargo"}, true) == "爆破训练 · 货运中转场", "training title")
    main.queue_free()
    await get_tree().process_frame
