extends Node3D
## Real mission + production Player/V4 view/HUD. AI paused only for deterministic art capture.
func _ready()->void:
    var win:=get_window();win.size=Vector2i(1440,1000);win.content_scale_size=Vector2i(1440,1000)
    GameState.fullscreen=false;GameState.op=0;GameState.pending_seed=20261023
    var mission:=preload("res://scenes/dev/motel_ring_mission.tscn").instantiate();add_child(mission)
    var start:=Time.get_ticks_msec()
    while not mission.level_ready and Time.get_ticks_msec()-start<60000:await get_tree().process_frame
    if not mission.level_ready:push_error("mission capture: world failed");get_tree().quit(1);return
    for group in ["enemies","hostages","buddies","player"]:
        for actor in get_tree().get_nodes_in_group(group):actor.set_physics_process(false)
    mission.hud._briefing_time=0;mission.hud._show_briefing(false)
    mission.player.position=Vector3(.5,.03,14.2);mission.player.rotation.y=0;mission.player._yaw=0
    mission.player.flashlight_on=false;mission.player.flashlight.visible=false
    var output:="user://"
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="):output=arg.substr(6)
    for i in 4:await get_tree().process_frame
    await RenderingServer.frame_post_draw
    win.get_texture().get_image().save_png(output+"/motel-production-entry.png")
    mission.player.position=Vector3(-1.8,.03,-6.9);mission.player.rotation.y=-PI/2;mission.player._yaw=-PI/2
    for i in 4:await get_tree().process_frame
    await RenderingServer.frame_post_draw
    win.get_texture().get_image().save_png(output+"/motel-production-corridor.png")
    print("[MOTEL-CAPTURE-COMPLETE] views=2; AI paused; not combat acceptance")
    mission.queue_free();AudioManager.stop_all()
    for i in 3:await get_tree().process_frame
    get_tree().quit()
