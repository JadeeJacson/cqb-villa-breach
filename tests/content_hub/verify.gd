extends Node
## Focused content/menu regression. Normal project autoloads are retained.
const Registry := preload("res://scripts/lab/lab_registry.gd")
const Launcher := preload("res://scripts/lab/lab_launcher.gd")
const Hub := preload("res://scripts/lab/lab_hub.gd")
const Menu := preload("res://scripts/ui/main_menu.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
var checks := 0
var failed := 0

func ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("FAIL ", label)

func ids(rows: Array) -> Array:
    return rows.map(func(e: Dictionary) -> String: return String(e["id"]))

func _ready() -> void:
    var all_ids := ids(Registry.ENTRIES)
    for required in ["ar_fps_actions", "cs01_fps_actions", "m870_fps_arms", "pistol_model", "depot_reset_mission", "weapon_roster", "replay_core"]:
        ok(required in all_ids, "required entry " + required)
    ok(all_ids.size() == Registry.ENTRIES.size(), "entry ids extracted")
    var unique := {}
    for entry in Registry.ENTRIES:
        ok(not unique.has(entry["id"]), "unique " + entry["id"])
        unique[entry["id"]] = true
        ok(Registry.CATEGORIES.has(entry["category"]), "category " + entry["id"])
    ok("ar_fps_actions" in ids(Registry.browse("featured")), "AR discoverable from game")
    ok(not ids(Registry.browse("featured", "AR")).any(func(value: String) -> bool: return value.begins_with("character")), "AR search does not match character implementation ids")
    ok("cs01_fps_actions" in ids(Registry.browse("weapons", "CS01")), "case insensitive search")
    ok(Registry.browse("maps", "CS01").is_empty(), "search stays in selected category")
    ok(Registry.browse("featured", "missing-content-xyz").is_empty(), "empty search result")
    ok("villa_art_slice" not in ids(Registry.browse("featured", "别墅")), "history hidden from recommendation search")
    ok("villa_art_slice" in ids(Registry.browse("archive", "别墅")), "history still accessible")
    ok(Registry.browse("featured", "  北仓  ").size() >= 1, "trimmed all-current search")
    ok(not Launcher.unavailable_reason({"scene":"", "pending":true}).is_empty(), "pending rejected")
    ok(not Launcher.unavailable_reason({"scene":"res://missing-content.tscn"}).is_empty(), "missing rejected")
    var entry := {"scene":"res://scenes/main.tscn", "engine_args":["--resolution", "1280x720"], "user_args":["--review"], "environment":{"CQB_AR_FPS":"1"}}
    var args := Launcher.arguments(entry, true, "/tmp/project space")
    ok("--path" in args and "/tmp/project space" in args, "editor project path remains one argument")
    ok(args.find("--review") > args.find("--"), "user arguments after separator")
    ok(not "--path" in Launcher.arguments(entry, false, "/tmp/ignored"), "export uses embedded pack")
    var original := {}
    for key in Launcher.ENV_KEYS:
        original[key] = [OS.has_environment(key), OS.get_environment(key)]
    OS.set_environment("CQB_CS01_FPS", "existing")
    OS.unset_environment("CQB_AR_FPS")
    OS.set_environment("CQB_AR_OPTIC", "")
    var factory := func(_exe: String, child_args: PackedStringArray) -> int:
        ok(OS.get_environment("CQB_AR_FPS") == "1", "child AR set")
        ok(not OS.has_environment("CQB_CS01_FPS"), "competing candidate removed")
        ok(not OS.has_environment("CQB_AR_OPTIC"), "optic inherited flag removed")
        ok("res://scenes/main.tscn" in child_args, "selected scene passed")
        return -1
    ok(Launcher.spawn(entry, factory) == -1, "spawn failure preserved")
    ok(OS.get_environment("CQB_CS01_FPS") == "existing", "parent existing value restored on failure")
    ok(not OS.has_environment("CQB_AR_FPS"), "parent unset restored on failure")
    ok(OS.has_environment("CQB_AR_OPTIC") and OS.get_environment("CQB_AR_OPTIC").is_empty(), "parent empty distinct from unset")
    ok(Launcher.spawn({"scene":"res://scenes/main.tscn", "environment":{"PATH":"bad"}}, factory) < 0, "non-whitelisted environment rejected before spawn")
    ok(OS.get_environment("CQB_CS01_FPS") == "existing", "invalid request changes no parent flags")
    var success := func(_exe: String, _args: PackedStringArray) -> int: return 123
    ok(Launcher.spawn(entry, success) == 123, "spawn success preserved")
    ok(OS.get_environment("CQB_CS01_FPS") == "existing", "parent restored on success")
    for key in Launcher.ENV_KEYS:
        if original[key][0]: OS.set_environment(key, original[key][1])
        else: OS.unset_environment(key)
    var handshake := OS.get_cache_dir().path_join("cqb-content-%d.json" % OS.get_process_id())
    if FileAccess.file_exists(handshake): DirAccess.remove_absolute(handshake)
    var real_pid := Launcher.spawn({"scene":"res://tests/content_hub/child_probe.tscn", "engine_args":["--headless", "--audio-driver", "Dummy"], "user_args":["--handshake=" + handshake], "environment":{"CQB_AR_FPS":"1"}})
    ok(real_pid > 0, "real engine child launched")
    var deadline := Time.get_ticks_msec() + 15000
    while not FileAccess.file_exists(handshake) and Time.get_ticks_msec() < deadline:
        await get_tree().create_timer(0.05).timeout
    ok(FileAccess.file_exists(handshake), "actual child handshake received before timeout")
    if FileAccess.file_exists(handshake):
        var child = JSON.parse_string(FileAccess.get_file_as_string(handshake))
        ok(child is Dictionary and child.get("ar") == "1" and not child.get("cs01_present", true), "actual child sees isolated flags")
        ok(int(child.get("pid", 0)) == real_pid, "handshake from exact launched process")
        DirAccess.remove_absolute(handshake)
    if real_pid > 0:
        while OS.is_process_running(real_pid) and Time.get_ticks_msec() < deadline:
            await get_tree().create_timer(0.05).timeout
        ok(not OS.is_process_running(real_pid), "child exits without closing parent")
        if OS.is_process_running(real_pid): OS.kill(real_pid)
    var isolated_args := Launcher.arguments({"scene":"res://scenes/dev/depot_reset_mission.tscn", "bootstrap":"res://scripts/lab/depot_bootstrap.gd"}, true, "/tmp/project")
    ok("--script" in isolated_args and not "res://scenes/dev/depot_reset_mission.tscn" in isolated_args, "depot launches bootstrap, never unsafe direct scene")
    for depot_id in ["depot_reset_mission", "depot_art_library"]:
        var depot: Dictionary = Registry.ENTRIES.filter(func(e: Dictionary) -> bool: return e["id"] == depot_id)[0]
        ok(depot.get("bootstrap", "") == "res://scripts/lab/depot_bootstrap.gd", "depot profile guard respected " + depot_id)
    # Counterexample for old Ui.drawn_rect: fully offscreen scroll rows must draw nothing.
    var scroll := ScrollContainer.new()
    scroll.size = Vector2(400, 100)
    add_child(scroll)
    var hidden_text := Label.new()
    hidden_text.text = "clipped text"
    hidden_text.position = Vector2(0, 300)
    hidden_text.size = Vector2(100, 30)
    scroll.add_child(hidden_text)
    ok(not Ui.drawn_rect(hidden_text, hidden_text.text).has_area(), "fully clipped row has no drawn rectangle")
    scroll.queue_free()
    Engine.set_meta(Hub.META_FROM_GAME, true)
    var hub := Hub.new()
    add_child(hub)
    await get_tree().process_frame
    await get_tree().process_frame
    ok(hub._from_game, "game entry preserves return mode")
    ok(hub._list.get_node_or_null("ar_fps_actions") != null, "game mode shows new AR entry")
    hub._select("weapons")
    hub._search.text = "CS01"
    hub._refresh()
    await get_tree().process_frame
    ok(hub._list.get_node_or_null("cs01_fps_actions") != null, "hub search renders matching card")
    hub._search.text = "does-not-exist-xyz"
    hub._refresh()
    await get_tree().process_frame
    ok(hub._list.get_child_count() == 1 and hub._list.get_child(0) is Label, "hub empty state visible")
    hub._search.text = ""
    hub._select("featured")
    for _i in range(3): await get_tree().process_frame
    var issues := Ui.audit(hub)
    for issue in issues: print("HUB-AUDIT ", issue)
    ok(issues.is_empty(), "hub layout audit")
    hub.queue_free()
    await get_tree().process_frame
    var menu := Menu.new()
    add_child(menu)
    for _i in range(3): await get_tree().process_frame
    issues = Ui.audit(menu)
    for issue in issues: print("MENU-AUDIT ", issue)
    ok(issues.is_empty(), "main menu layout audit")
    var signalled := [false]
    menu.labs_requested.connect(func() -> void: signalled[0] = true)
    var labs := menu._root.get_node("实验室入口").get_child(0) as Button
    labs.pressed.emit()
    ok(signalled[0], "actual content button emits existing routing signal")
    ok(labs.text == "内容与实验室", "current player-facing label")
    ok(Menu.KEYS.any(func(row: Array) -> bool: return String(row[0]).contains("4")), "knife key documented")
    menu._refresh_achievements()
    for panel in [menu._help_panel, menu._loadout_panel, menu._ach_panel]:
        panel.visible = true
        for _i in range(3): await get_tree().process_frame
        issues = Ui.audit(menu)
        for issue in issues: print("PANEL-AUDIT ", issue)
        ok(issues.is_empty(), "menu panel layout " + panel.name)
        ok(not menu._root.get_node("实验室入口").visible, "modal hides content shortcut")
        panel.visible = false
    # Real long states, without saving or changing unlock rules.
    var saved_career: Dictionary = GameState.career.duplicate(true)
    var saved_guns: Array = GameState.loadout_guns.duplicate()
    var saved_values := [GameState.suppressor, GameState.optic, GameState.mission, GameState.difficulty, GameState.level_variant]
    GameState.career["runs"] = 999999
    GameState.career["wins"] = 999999
    GameState.career["best"] = "S"
    for unlock in GameState.UNLOCKS: GameState.career["unlocked"][unlock["id"]] = true
    GameState.loadout_guns = ["vk9", "m490", "ir40"]
    GameState.suppressor = true
    GameState.optic = WeaponData.OPTIC_SCOPE
    GameState.mission = 3
    GameState.difficulty = 2
    GameState.level_variant = 2
    menu._refresh_loadout()
    menu._refresh_achievements()
    for panel in [menu._loadout_panel, menu._ach_panel]:
        panel.visible = true
        for _i in range(3): await get_tree().process_frame
        issues = Ui.audit(menu)
        for issue in issues: print("LONG-STATE-AUDIT ", issue)
        ok(issues.is_empty(), "long unlocked state " + panel.name)
        panel.visible = false
    for tip in Menu.TIPS:
        menu._tip_label.text = String(tip)
        for _i in range(2): await get_tree().process_frame
        issues = Ui.audit(menu)
        ok(issues.is_empty(), "actual tip fits " + String(tip).left(12))
    GameState.career = saved_career
    GameState.loadout_guns = saved_guns
    GameState.suppressor = saved_values[0]
    GameState.optic = saved_values[1]
    GameState.mission = saved_values[2]
    GameState.difficulty = saved_values[3]
    GameState.level_variant = saved_values[4]
    menu.queue_free()
    await get_tree().process_frame
    print("[CONTENT-HUB] checks=%d failed=%d" % [checks, failed])
    AudioManager.request_quit(1 if failed > 0 else 0)
