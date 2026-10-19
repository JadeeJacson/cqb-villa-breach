extends Node3D
const Runtime=preload("res://scripts/dev/villa_round2_runtime.gd")
func _ready() -> void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    _run.call_deferred()
func _run() -> void:
    var runtime:=Runtime.new()
    runtime.process_mode=Node.PROCESS_MODE_PAUSABLE
    add_child(runtime)
    var deadline:=Time.get_ticks_msec()+60000
    while not runtime.ready_for_play and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
    if not runtime.ready_for_play:
        push_error("round2 visual startup failed")
        AudioManager.request_quit(1)
        return
    var output:=OS.get_environment("ROUND2_CAPTURE_DIR")
    if output.is_empty() or DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("capture directory required")
        AudioManager.request_quit(1)
        return
    for name in ["running","paused"]:
        if name=="paused":
            var event:=InputEventAction.new()
            event.action="ui_cancel"
            event.pressed=true
            runtime._unhandled_input(event)
        # Explicit offline draw: the paused scene need not produce five redraws.
        # These captures make no realtime/FPS claim.
        for frame in 2:
            await get_tree().process_frame
            RenderingServer.force_draw()
        print("[ROUND2-DRAW-READY] ",name)
        var image:=get_viewport().get_texture().get_image()
        var error:=image.save_png(output.path_join(name+".png"))
        print("[ROUND2-VISUAL] ",name," save=",error," renderer=",RenderingServer.get_current_rendering_method())
        if error!=OK:
            push_error("capture failed")
            get_tree().paused=false
            AudioManager.request_quit(1)
            return
    runtime._resume()
    runtime.free()
    AudioManager.request_quit()
