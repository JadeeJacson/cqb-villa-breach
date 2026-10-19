extends "res://tests/villa_round2/verify_full_mission.gd"
func _run() -> void:
    var output:=OS.get_environment("ROUND2_CAPTURE_DIR")
    if output.is_empty():AudioManager.request_quit(1);return
    DirAccess.make_dir_recursive_absolute(output)
    GameState.mission=0;GameState.op=0;GameState.difficulty=0
    GameState.auto_start=false;GameState.with_buddy=true;GameState.pending_seed=20261019
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    var scene:=await ready_scene()
    if scene==null:AudioManager.request_quit(1);return
    for name in ["briefing","running","paused"]:
        if name=="running":scene._start_run()
        if name=="paused":
            var event:=InputEventAction.new();event.action="ui_cancel";event.pressed=true
            scene._unhandled_input(event)
        for draw in 2:
            await get_tree().process_frame
            RenderingServer.force_draw()
        var error:=get_viewport().get_texture().get_image().save_png(output.path_join("formal-"+name+".png"))
        print("[FORMAL-CAPTURE] ",name," save=",error," renderer=",RenderingServer.get_current_rendering_method())
    scene._resume()
    scene.queue_free()
    for draw in 3:await get_tree().process_frame
    AudioManager.request_quit()
