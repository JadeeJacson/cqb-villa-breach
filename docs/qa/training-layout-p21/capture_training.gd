extends SceneTree
func _initialize() -> void:
    capture.call_deferred()
func capture() -> void:
    var error := change_scene_to_file("res://scenes/flow/training.tscn")
    if error != OK: quit(1);return
    for i in 300:
        await process_frame
        if is_instance_valid(current_scene) and current_scene.get("panel") != null:break
    if not is_instance_valid(current_scene) or current_scene.get("panel") == null:quit(1);return
    var scene := current_scene
    var output := OS.get_environment("TRAINING_CAPTURE_DIR")
    for label in ["intro","tactics","paused"]:
        if label == "tactics":scene.start_tactics()
        if label == "paused":
            var event := InputEventAction.new();event.action="ui_cancel";event.pressed=true
            scene._unhandled_input(event)
        for i in 3:
            await process_frame
            RenderingServer.force_draw()
        var image := root.get_texture().get_image()
        var result := image.save_png(output.path_join(label+".png"))
        print("[TRAINING-NATIVE-CAPTURE] ",label," save=",result," size=",image.get_size()," renderer=",RenderingServer.get_current_rendering_method())
        if result != OK:quit(1);return
    paused=false
    scene.queue_free()
    for i in 3:await process_frame
    root.get_node("AudioManager").request_quit(0)
