extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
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
    var menu := MainMenu.new()
    add_child(menu)
    for i in 3:await tree.process_frame
    var entry := menu._mall_entry
    check(entry!=null,"new mall has a visible main-menu entry")
    var button := entry.get_child(0) as Button
    check(button.get_combined_minimum_size().x<=entry.size.x,"mall entry text fits its container")
    check(not entry.get_global_rect().intersects(menu._select_card.get_global_rect()),"mall entry does not overlap action-selection card")
    menu._help_panel.visible=true
    check(not entry.visible,"mall entry cannot be clicked through help modal")
    menu._help_panel.visible=false
    check(entry.visible,"mall entry returns after help closes")
    button.pressed.emit()
    menu.queue_free()
    while not tree.current_scene is Runtime:await tree.process_frame
    var runtime: Node3D = tree.current_scene
    if not runtime.build_finished:await runtime.built
    check(runtime.nav_ready and runtime.failure.is_empty(),"clicking real main-menu entry starts playable reset scene")
    print("MALL_MENU_ENTRY passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
