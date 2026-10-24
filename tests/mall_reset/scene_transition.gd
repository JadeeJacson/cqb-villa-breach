extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    call_deferred("run",get_tree())
func run(tree: SceneTree) -> void:
    reparent(tree.root)
    Engine.set_meta("mall_reset_launch",false)
    tree.change_scene_to_file("res://scenes/dev/mall_reset.tscn")
    while not tree.current_scene is Runtime:await tree.process_frame
    var runtime: Node3D = tree.current_scene
    if not runtime.build_finished:await runtime.built
    runtime.interface.show_map()
    check(tree.paused and runtime.interface.map_panel.visible,"floorplan pauses the production scene")
    var key := InputEventKey.new()
    key.keycode=KEY_F9
    key.pressed=true
    # Exercise the real viewport event dispatcher, not a direct back_to_menu call.
    Input.parse_input_event(key)
    check(runtime.is_inside_tree() and tree.current_scene==runtime,"scene remains owned until input dispatch returns")
    var old_id := runtime.get_instance_id()
    var timeout := Time.get_ticks_msec()+20000
    while Time.get_ticks_msec()<timeout:
        if tree.current_scene is Runtime and tree.current_scene.get_instance_id()!=old_id:
            break
        await tree.process_frame
    var next: Node3D = tree.current_scene
    if next!=null and not next.build_finished:await next.built
    check(next!=null and next.get_instance_id()!=old_id and next.in_menu,"F9 from floorplan returns to real mall menu")
    check(not tree.paused,"next menu is not stranded paused")
    check(next!=null and next.interface.menu!=null,"replacement menu is interactive")
    print("MALL_SCENE_TRANSITION passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
