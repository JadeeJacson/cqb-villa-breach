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
    var settings := root.get_node("GameState")
    var captures := []
    for index in 5:
        var label: String = ["sweep","rescue","hold","raid","unsupported-fallback"][index]
        settings.mission=0 if index<4 else 3
        settings.op=index if index<4 else 3
        settings.difficulty=index%3
        settings.level_variant=index%3
        scene.briefing()
        for i in 3:
            await process_frame
            RenderingServer.force_draw()
        var image := root.get_texture().get_image()
        var result := image.save_png(output.path_join(label+".png"))
        print("[TRAINING-NATIVE-CAPTURE] ",label," save=",result," size=",image.get_size()," renderer=",RenderingServer.get_current_rendering_method())
        if result != OK:quit(1);return
        captures.append({"name":label,"viewport":str(image.get_size()),"body":scene.text.text,"panel":str(scene.panel.get_global_rect()),"text":str(scene.text.get_global_rect())})
    var manifest := FileAccess.open(output.path_join("manifest.json"),FileAccess.WRITE)
    manifest.store_string(JSON.stringify(captures,"  "))
    manifest.close()
    paused=false
    scene.queue_free()
    for i in 3:await process_frame
    root.get_node("AudioManager").request_quit(0)
