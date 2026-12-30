extends "res://tests/villa_round2/verify_full_mission.gd"
## Native evidence driver, not realtime performance or human-play certification.
## Never report success for headless, incomplete initialization, or failed PNG IO.
func _capture_ready(seconds: float) -> Node:
    var began:=Time.get_ticks_msec()
    while true:
        var scene:=get_tree().current_scene
        if is_instance_valid(scene) and scene.get("level_ready")==true and is_instance_valid(scene.get("menu")):
            print("[FORMAL-CAPTURE-READY] elapsed_ms=",Time.get_ticks_msec()-began," budget_s=",seconds)
            return scene
        if Time.get_ticks_msec()-began>seconds*1000.0:
            push_error("Native capture readiness expired; valid_scene=%s level_ready=%s budget_s=%s" % [is_instance_valid(scene),scene.get("level_ready") if is_instance_valid(scene) else null,seconds])
            return null
        await get_tree().process_frame
    return null

func _run() -> void:
    var output:=OS.get_environment("ROUND2_CAPTURE_DIR")
    if output.is_empty() or DisplayServer.get_name()=="headless":
        push_error("Native capture requires ROUND2_CAPTURE_DIR and a real display driver; headless cannot certify graphics")
        AudioManager.request_quit(1);return
    var ready_seconds:=45.0
    var requested:=OS.get_environment("ROUND2_CAPTURE_READY_SECONDS")
    if not requested.is_empty():
        if not requested.is_valid_float() or not is_finite(float(requested)) or float(requested)<45.0 or float(requested)>300.0:
            push_error("Native capture readiness override must be finite 45..300 seconds")
            AudioManager.request_quit(1);return
        ready_seconds=float(requested)
    if DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Native capture output directory could not be created")
        AudioManager.request_quit(1);return
    GameState.mission=0;GameState.op=0;GameState.difficulty=0
    GameState.auto_start=false;GameState.with_buddy=true;GameState.pending_seed=20261019
    if get_tree().change_scene_to_file("res://scenes/main.tscn")!=OK:
        push_error("Native capture could not enter formal scene")
        AudioManager.request_quit(1);return
    var scene:=await _capture_ready(ready_seconds)
    if scene==null:AudioManager.request_quit(1);return
    var code:=0
    for name in ["menu","opening","paused"]:
        if name=="opening":
            scene._start_run()
            # Static initial player-view snapshot only: pause freezes the HUD
            # typewriter and weapon raise. This is NOT a readable briefing or
            # first-person-animation acceptance screenshot.
            get_tree().paused=true
        if name=="paused":
            scene._resume()
            var event:=InputEventAction.new();event.action="ui_cancel";event.pressed=true
            scene._unhandled_input(event)
        var capture_began:=Time.get_ticks_msec()
        # Await the real frame instead of forcing extra full scene renders.
        # The driver runs ALWAYS, so this also works for a paused scene.
        await RenderingServer.frame_post_draw
        print("[FORMAL-CAPTURE-DRAWN] ",name," elapsed_ms=",Time.get_ticks_msec()-capture_began)
        var image:=get_viewport().get_texture().get_image()
        if image==null or image.is_empty():
            push_error("Native capture produced no image: "+name);code=1;break
        var error:=image.save_png(output.path_join("formal-"+name+".png"))
        print("[FORMAL-CAPTURE] ",name," save=",error," size=",image.get_size()," renderer=",RenderingServer.get_current_rendering_method())
        if error!=OK:
            push_error("Native PNG write failed: "+name+" error="+str(error));code=1;break
    scene._resume()
    scene.queue_free()
    for draw in 3:await get_tree().process_frame
    print("[FORMAL-CAPTURE-DONE] exit=",code)
    AudioManager.request_quit(code)
