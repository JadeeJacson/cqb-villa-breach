extends Node
## 商场重制的正位入口（2026-10-25 三新图转正后）：
## 主菜单「地图」行选商场 · 重制 → 开始行动 → main.gd 重定向到 mall_reset.tscn。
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
    check(String(menu._sel_values[0].text) == Missions.menu_name_of(3) + "" or String(menu._sel_values[0].text) == "商场 · 重制",
        "map row shows mall reset (%s)" % String(menu._sel_values[0].text))
    check(String(menu._sel_values[1].text) == "证物撤离",
        "op row shows mall op label (%s)" % String(menu._sel_values[1].text))
    menu._help_panel.visible = true
    check(not menu._select_card.visible, "select card yields while modal open")
    menu._help_panel.visible = false
    check(menu._select_card.visible, "select card returns after modal closes")
    menu.queue_free()
    for i in 3:await tree.process_frame
    # 真实路径：main.tscn 带着任务 3 起局 → main.gd 重定向到 mall_reset
    GameState.mission = 3
    GameState.auto_start = false
    if tree.change_scene_to_file("res://scenes/main.tscn") != OK:
        check(false,"cannot open main scene")
        AudioManager.request_quit(1)
        return
    while not tree.current_scene is Runtime:await tree.process_frame
    var runtime: Node3D = tree.current_scene
    if not runtime.build_finished:await runtime.built
    check(runtime.nav_ready and runtime.failure.is_empty(),"mall slot redirect starts playable reset scene")
    GameState.mission = mission_backup
    print("MALL_MENU_ENTRY passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
