extends Node
## 商场重制的正位入口（2026-10-25 三新图转正后）：
## 主菜单「地图」行选商场 → 开始行动 → main.gd 重定向到 mall_reset.tscn。
## 原先的侧边独立入口已移除（老图统一进「经典地图」页）。
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
const Missions = preload("res://scripts/world/missions.gd")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    var tree := get_tree()
    call_deferred("run",tree)
func run(tree: SceneTree) -> void:
    reparent(tree.root)
    var mission_backup: int = GameState.mission
    var menu := MainMenu.new()
    add_child(menu)
    for i in 3:await tree.process_frame
    GameState.mission = 3
    menu._refresh_loadout()
    check(String(menu._sel_values[0].text) == Missions.name_of(3),
        "map row shows mall slot (%s)" % String(menu._sel_values[0].text))
    check(String(menu._sel_values[1].text) == "证物撤离",
        "op row shows mall op label (%s)" % String(menu._sel_values[1].text))
    menu._help_panel.visible = true
    check(not menu._select_card.visible, "select card yields while modal open")
    menu._help_panel.visible = false
    check(menu._select_card.visible, "select card returns after modal closes")
    menu.queue_free()
    for i in 3:await tree.process_frame
    # 冷启进入菜单后实际点出击，只有出击才装配商场。
    GameState.mission = 3
    GameState.auto_start = false
    GameState.difficulty = GameState.DIFF_EVOLVED
    GameState.bot_profile_id = "baseline_v0"
    if tree.change_scene_to_file("res://scenes/main.tscn") != OK:
        check(false,"cannot open main scene")
        AudioManager.request_quit(1)
        return
    var deadline := Time.get_ticks_msec() + 15000
    while (tree.current_scene == null or tree.current_scene.get("menu") == null) and Time.get_ticks_msec() < deadline:
        await tree.process_frame
    if tree.current_scene == null or tree.current_scene.get("menu") == null:
        check(false, "cold menu timeout")
        AudioManager.request_quit(1)
        return
    var front: Node = tree.current_scene
    check(not front.level_ready and front.map == null, "no mall behind the menu")
    front.menu.start_requested.emit(false)
    deadline = Time.get_ticks_msec() + 30000
    while not tree.current_scene is Runtime and Time.get_ticks_msec() < deadline:
        await tree.process_frame
    if not tree.current_scene is Runtime:
        check(false, "mall redirect timeout")
        AudioManager.request_quit(1)
        return
    var runtime: Node3D = tree.current_scene
    while not runtime.build_finished and Time.get_ticks_msec() < deadline:
        await tree.process_frame
    check(runtime.build_finished and runtime.nav_ready and runtime.failure.is_empty(),
        "mall slot redirect starts playable reset scene")
    var profile := preload("res://scripts/ai/bot_profile.gd").load_profile("evolved_g9i9")
    var count := 0
    for actor in tree.get_nodes_in_group("enemies"):
        if runtime.is_ancestor_of(actor):
            count += 1
            check(actor._prof == profile.classes[actor._prof_key()], "mall first spawn profile")
    check(count == GameState.diff_cfg().enemies, "full mall group available")
    GameState.mission = mission_backup
    print("MALL_MENU_ENTRY passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
