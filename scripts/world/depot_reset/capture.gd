extends Node
## Deterministic review viewpoints; not a gameplay completion proof.
func run(host) -> void:
    var actors: Array = []
    for group in ["enemies","buddies","hostages"]:
        for actor in get_tree().get_nodes_in_group(group):
            actor.process_mode = Node.PROCESS_MODE_DISABLED
            actors.append(actor)
            actor.visible = false # Environment review only, restored for FPS capture.
    host.player.process_mode = Node.PROCESS_MODE_DISABLED
    host.player.visible = false # Also removes the off-camera tactical flashlight.
    host.gm.set_process(false)
    host.director.set_process(false)
    host.hud.visible = false
    var canvas_states: Dictionary = {}
    for canvas in get_tree().root.find_children("*","CanvasLayer",true,false):
        canvas_states[canvas] = canvas.visible
        canvas.visible = false
    get_window().size = Vector2i(1280,720)
    var camera := Camera3D.new()
    camera.fov = 75
    host.add_child(camera)
    camera.make_current()
    var views := [
        ["yard",Vector3(-15,1.65,19),Vector3(-7,2,7)],
        ["storage",Vector3(-8,1.65,-11),Vector3(-8,1.65,7)],
        ["rack_detail",Vector3(-16.9,1.65,-8.0),Vector3(-12.9,1.4,-10.8)],
        ["packing",Vector3(-14,1.65,6),Vector3(-6,1.8,-1)],
        ["forklift_detail",Vector3(-11.6,1.55,7.6),Vector3(-9,1.1,5.4)],
        ["corridor",Vector3(11.6,1.65,8),Vector3(11.6,1.65,-11)],
        ["office",Vector3(14,1.65,-9),Vector3(16,1.3,-12)]]
    var only_views := ""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--depot-capture-views="):
            only_views = arg.trim_prefix("--depot-capture-views=")
    for view in views:
        if not only_views.is_empty() and not String(view[0]) in only_views.split(","):
            continue
        camera.position = view[1]
        camera.look_at(view[2])
        for frame in range(2):
            await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var path := "user://depot_"+str(view[0])+".png"
        get_viewport().get_texture().get_image().save_png(path)
        print("DEPOT_CAPTURE ",ProjectSettings.globalize_path(path))
        print("DEPOT_VISUAL_STATS view=",view[0]," batches=",host.get_meta("depot_visual_batch",{})," draw_calls=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," visible_primitives=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
    camera.queue_free()
    host.player.visible = true
    for actor in actors:
        actor.visible = true
    host.player.cam.make_current()
    host.player.process_mode = Node.PROCESS_MODE_INHERIT
    host.player.set_physics_process(false)
    for canvas in canvas_states:
        canvas.visible = bool(canvas_states[canvas])
    host.hud.visible = true
    for frame in range(2):
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png("user://depot_fps.png")
    print("DEPOT_CAPTURE ",ProjectSettings.globalize_path("user://depot_fps.png"))
    get_tree().quit()
