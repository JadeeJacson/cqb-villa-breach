extends "res://tests/villa_round2/verify_training_buddy_live.gd"
func _run() -> void:
    var career: Dictionary = GameState.career.duplicate(true)
    check(get_tree().change_scene_to_file("res://scenes/replay/replay_library.tscn") == OK,"open real library scene")
    await get_tree().scene_changed
    await _frames(5)
    var scene := get_tree().current_scene
    check(scene != null and scene.get("entries") != null,"library scene finished initialization")
    if scene == null: await _finish(); return
    check(scene.entries.get_child_count() > 0,"completed file discovered without a live mission")
    if scene.entries.get_child_count() == 0: await _finish(); return
    scene.entries.get_child(0).pressed.emit()
    await _frames(2)
    var replay: Node = scene.replay
    check(replay.view != null and replay.playback_is_session,"real library button opens stored full timeline: " + replay.last_error)
    if replay.view != null:
        check(replay.playback.bounds().start_us == 0 and replay.playback.bounds().end_us > 8000000,"whole match, not final eight seconds")
        check(get_tree().get_nodes_in_group("enemies").is_empty() and get_tree().get_nodes_in_group("player").is_empty(),"no simulation actors exist in fresh viewer process")
        var lo: int = replay.playback.bounds().start_us
        var hi: int = replay.playback.bounds().end_us
        for at in [lo, hi, (hi+lo)/2, lo]:
            replay._show_sample(replay.playback.seek_us(int(at)))
            check(replay._playback_error.is_empty(),"seek loaded graph at " + str(at) + ": " + replay._playback_error)
        replay.playback.pause()
        await _still("replay-start")
        replay._show_sample(replay.playback.seek_us(hi))
        await _still("replay-end")
        check(replay.view_camera.free_mode,"stored tactical session defaults to third-person free camera")
        replay.toggle_camera()
        check(not replay.view_camera.free_mode,"camera control switches to recorded view")
        replay.toggle_camera(); replay.cycle_speed(); replay.step_playback(-1)
        check(replay.view_camera.free_mode and replay.playback.speed == 2.0,"actual viewer free camera/speed controls")
        replay.close()
        check(not get_tree().paused and replay.view == null,"close restores library pause state")
        check(GameState.career == career,"file viewing never writes career")
    if get_tree().current_scene != null: get_tree().current_scene.queue_free()
    await _frames(3)
    print("[REPLAY-LIBRARY-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures == 0 else 1)

func _still(tag: String) -> void:
    if OS.get_environment("BUDDY_TRAINING_CAPTURE_DIR").is_empty(): return
    # Flush the nested viewport chain before reading the parent texture.
    for i in 3:
        RenderingServer.force_draw(false)
        await _frames(1)
    await _capture(tag)
