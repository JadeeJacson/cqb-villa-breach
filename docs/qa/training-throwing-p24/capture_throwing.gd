extends SceneTree
var code := 0
func _initialize() -> void: capture.call_deferred()
func frame(count: int) -> void:
    for i in count: await process_frame
func snapshot(name_tag: String) -> void:
    await frame(3)
    await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    if image == null or image.is_empty():code=1;return
    var result := image.save_png(OS.get_environment("TRAINING_CAPTURE_DIR").path_join(name_tag+".png"))
    print("[THROW-NATIVE] ",name_tag," save=",result," size=",image.get_size())
    if result != OK:code=1
func tap(action: String) -> void:
    var e := InputEventAction.new();e.action=action;e.pressed=true
    Input.parse_input_event(e)
    await frame(2)
    e=InputEventAction.new();e.action=action;e.pressed=false
    Input.parse_input_event(e)
func wait_step(scene: Node,step: int) -> bool:
    for i in 400:
        if scene.throwing_lesson.step == step:return true
        await frame(1)
    return false
func capture() -> void:
    if DisplayServer.get_name()=="headless" or change_scene_to_file("res://scenes/flow/training.tscn") != OK:quit(1);return
    for i in 300:
        await frame(1)
        if is_instance_valid(current_scene) and current_scene.get("panel") != null:break
    var scene := current_scene
    if scene.get("panel")==null:quit(1);return
    scene._tactical_menu()
    await snapshot("choice")
    scene.start_throwing()
    await frame(90)
    await snapshot("flash-instruction")
    await tap("throw_flash")
    if not await wait_step(scene,2):push_error("Actual native flash did not complete");code=1
    await snapshot("frag-instruction")
    await tap("throw_frag")
    if not await wait_step(scene,4):push_error("Actual native frag did not complete");code=1
    await frame(3)
    await snapshot("completed")
    print("[THROW-NATIVE-DONE] actual_step=",scene.throwing_lesson.step," flash_left=",scene.player.weapon_mgr.flash_count," frag_left=",scene.player.weapon_mgr.frag_count," exit=",code)
    paused=false;scene.queue_free();await frame(3)
    root.get_node("AudioManager").request_quit(code)
