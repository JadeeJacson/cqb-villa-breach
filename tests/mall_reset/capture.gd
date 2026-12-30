extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
func _ready() -> void:
    var output := OS.get_environment("MALL_CAPTURE_DIR")
    if output.is_empty(): push_error("Set MALL_CAPTURE_DIR to an output directory");get_tree().quit(2);return
    DirAccess.make_dir_recursive_absolute(output)
    var runtime := Runtime.new()
    var actors := OS.get_environment("MALL_CAPTURE_ACTORS")=="1"
    runtime.spawn_actors = actors
    runtime.spawn_hostiles = false
    add_child(runtime)
    await runtime.built
    if not runtime.nav_ready: get_tree().quit(1);return
    var cam: Camera3D
    if actors:
        runtime.player.set_physics_process(false)
        runtime.player.set_process(false)
        runtime.buddy.set_order(Buddy.Order.HOLD)
        runtime.buddy.position = Vector3(-2,0.08,14)
        cam = runtime.player.cam
    else:
        runtime.hud.get_parent().hide()
        cam = Camera3D.new()
        runtime.add_child(cam)
        cam.current = true
    cam.fov = 75
    var views := [
        ["01-entry",Vector3(0,1.7,23),Vector3(0,1.7,7)],
        ["02-gallery",Vector3(-3,1.7,8),Vector3(-8,1.7,-5)],
        ["03-shop",Vector3(-13.5,1.7,7.5),Vector3(-20,1.1,1.5)],
        ["04-upper-atrium",Vector3(-3,5.9,8),Vector3(-14,4.7,3)],
        ["05-basement",Vector3(-13.5,-1.9,7.5),Vector3(-20,-2.5,1.5)],
        ["06-third-floor",Vector3(-3,10.1,8),Vector3(14,9.2,3)]]
    for view in views:
        if actors: runtime.player.position = view[1]-Vector3.UP*1.62
        cam.global_position = view[1]
        cam.look_at(view[2])
        for i in 4: await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var err := get_viewport().get_texture().get_image().save_png(output+"/"+view[0]+".png")
        if err!=OK: push_error("Capture failed");get_tree().quit(1);return
        print("CAPTURED ",view[0])
    AudioManager.request_quit()
