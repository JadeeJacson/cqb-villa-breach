extends "res://tests/villa_round2/verify_full_mission.gd"
const Visual = preload("res://scripts/replay/live_visual_track.gd")
const Format = preload("res://scripts/replay/replay_format.gd")
func _run() -> void:
    Engine.set_meta("cqb_live_replay_enabled",true)
    Engine.set_meta("cqb_replay_legacy_detail",true) # Legacy detailed-file compatibility, not the new default.
    GameState.mission=0;GameState.op=0;GameState.difficulty=0
    GameState.auto_start=true;GameState.with_buddy=true;GameState.pending_seed=20261019
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    var scene := await ready_scene()
    check(scene != null,"actual furnished mission ready")
    if scene == null: AudioManager.request_quit(1);return
    for frame in 120: await get_tree().physics_frame
    var replay: Node = scene.live_replay
    check(replay.recording and replay.last_error.is_empty(),"live production capture active: " + replay.last_error)
    var skeleton_count := 0
    var door_count := 0
    var hostages := 0
    var payload_peak := 0
    for track in replay.tracks.values():
        if track.source is Enemy or track.source is Buddy or track.source is Hostage:
            check(not track.skeletons.is_empty(),"actual character skeleton recorded: " + track.source.name)
            for sk in track.skeletons:
                skeleton_count += sk.get_bone_count()
        if track.source.is_in_group("doors"): door_count += 1
        if track.source is Hostage: hostages += 1
        var data: PackedByteArray = track.capture()
        payload_peak = maxi(payload_peak,data.size())
        check(not data.is_empty() and data.size() <= Format.MAX_PAYLOAD,"bounded actual actor payload: " + track.source.name)
        check(track.apply(data),"actual payload accepted atomically")
        var original: Transform3D = track.puppet.transform
        check(not track.apply(PackedByteArray([0,0,0,0,255])),"malformed payload rejected")
        check(track.puppet.transform == original,"reject did not partially mutate puppet")
        check(_inert(track.puppet),"puppet has no script/physics/AI/signals")
    print("[LIVE-POSE] bones=%d doors=%d hostages=%d peak_payload=%d" % [skeleton_count,door_count,hostages,payload_peak])
    check(skeleton_count >= 164 * 12,"actual full skeletons, not six capsule proxies")
    check(door_count == 30 and hostages == 2,"all actual doors and hostages tracked")
    # Lifecycle probe: explicit real damage/surrender mechanisms, not an input-only combat claim.
    var enemies := get_tree().get_nodes_in_group("enemies")
    var before_tracks: int = replay.tracks.size()
    enemies[0]._surrender()
    for frame in 90: await get_tree().physics_frame
    check(replay.recording and replay.last_error.is_empty(), "surrender/flag/drop topology remains recordable: " + replay.last_error)
    check(replay.tracks.size() > before_tracks, "new visual topology has a distinct historical prototype")
    enemies[1].take_damage(1000.0, false, scene.player.global_position, scene.player)
    for frame in 600: await get_tree().physics_frame
    check(replay.recording and replay.last_error.is_empty(), "actual death/ragdoll remains recordable: " + replay.last_error)
    check(replay.session.index.size() >= 1, "production scene actually flushes a full five-second chunk")
    var careers: Dictionary = GameState.career.duplicate(true)
    scene.player.damage(1000.0,scene.player.position+Vector3.FORWARD)
    var deadline:=Time.get_ticks_msec()+30000
    while Time.get_ticks_msec()<deadline:
        if scene.mode==scene.Mode.OVER and scene.results._root.visible:break
        await get_tree().physics_frame
    check(scene.player.is_dead and scene.results._root.visible,"real damage/death reaches results")
    check(not replay.recording and not replay.tape.is_empty(),"actual death freezes valid tape")
    check(Format.validate(replay.tape).is_empty(),"full production tape satisfies existing format budgets")
    check(not scene.results._replay_button.disabled,"result button enabled only for valid replay")
    check(replay.session_ready and not replay.saved_path.is_empty(), "whole session saved independently: " + replay.last_error)
    var saved: String = replay.saved_path
    var after_death: Dictionary = GameState.career.duplicate(true)
    var shot_count: int = scene.gm.shots_fired
    var damage: float = scene.gm.damage_taken
    check(replay.open(),"open actual result replay")
    check(get_tree().paused and replay.viewport.own_world_3d,"private viewport while live mission remains paused")
    var bounds: Dictionary = replay.playback.bounds()
    var first: Dictionary = replay.playback.seek_us(bounds.start_us)
    replay._show_sample(first)
    var transforms := {}
    var poses := {}
    for id in replay.tracks:
        if replay.tracks[id].puppet.visible:
            transforms[id] = replay.tracks[id].puppet.transform
            poses[id] = _bone_poses(replay.tracks[id])
    replay._show_sample(replay.playback.seek_us(bounds.end_us))
    replay._show_sample(replay.playback.seek_us(bounds.start_us))
    var expected_visible := {}
    for actor in first.actors:
        if actor.id != "view.camera": expected_visible[actor.id] = true
    var actual_visible := {}
    for id in replay.tracks:
        if replay.tracks[id].puppet.visible: actual_visible[id] = true
    check(expected_visible == actual_visible, "reverse seek hides all entities born later")
    var equal := true
    for id in transforms: equal = equal and replay.tracks[id].puppet.transform.is_equal_approx(transforms[id])
    check(equal,"reverse seek restores exact visual transforms")
    var bones_equal := true
    for id in poses:
        bones_equal = bones_equal and poses[id] == _bone_poses(replay.tracks[id])
    check(bones_equal,"reverse seek restores actual complete bone poses")
    print("[LIVE-COST] samples=%d mean_us=%.1f peak_us=%d; includes prototype creation; NOT 0.3ms acceptance" % [replay.capture_count,float(replay.capture_total_us)/maxi(1,replay.capture_count),replay.capture_peak_us])
    check(GameState.career == after_death and scene.gm.shots_fired == shot_count and scene.gm.damage_taken == damage,"seek does not repeat career/shot/damage effects")
    check(scene.player.is_dead,"visual rewind never resurrects live player")
    replay.close()
    check(not get_tree().paused and scene.results._root.visible,"close returns to unchanged results")
    check(replay.open(),"same frozen session can reopen")
    replay.close()
    scene.queue_free()
    for frame in 4:await get_tree().process_frame
    check(not get_tree().paused and get_tree().get_nodes_in_group("enemies").is_empty(),"teardown unpauses and frees live actors")
    if not saved.is_empty():
        var independent := preload("res://scripts/replay/live_replay.gd").new()
        add_child(independent)
        check(independent.open_file(saved), "saved replay opens after actual mission freed: " + independent.last_error)
        if independent.view != null:
            independent._show_sample(independent.playback.seek_us(0))
            check(independent._playback_error.is_empty(), "loaded visual wire order and bone poses valid")
            independent._show_sample(independent.playback.seek_us(independent.playback.bounds().end_us))
            check(independent._playback_error.is_empty(), "loaded end pose valid")
            check(independent.playback_is_session, "file viewer uses full timeline")
            for track in independent.tracks.values(): check(_inert(track.puppet), "disk prototype is inert")
            independent.close()
        independent.queue_free()
        for frame in 3: await get_tree().process_frame
    check(GameState.career != careers,"only real death, not viewer, recorded the round")
    print("[LIVE-REPLAY-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)

func _inert(n: Node) -> bool:
    if n.get_script() != null or n is CollisionObject3D or n is CollisionShape3D or n is NavigationAgent3D or n is AnimationPlayer or n is Timer:
        return false
    for child in n.get_children():
        if not _inert(child): return false
    return true

func _bone_poses(track: RefCounted) -> Array:
    var result: Array = []
    for skeleton in track.skeleton_copies:
        for i in skeleton.get_bone_count():
            result.append(skeleton.get_bone_pose(i))
    return result
