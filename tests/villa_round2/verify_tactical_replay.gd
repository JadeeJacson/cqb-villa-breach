extends "res://tests/villa_round2/verify_full_mission.gd"
const Proxy = preload("res://scripts/replay/tactical_track.gd")
func _run() -> void:
    Engine.set_meta("cqb_replay_legacy_detail",false)
    Engine.set_meta("cqb_live_replay_enabled",false)
    GameState.mission=0; GameState.op=0; GameState.difficulty=0
    GameState.auto_start=false; GameState.with_buddy=true; GameState.pending_seed=20261019
    check(get_tree().change_scene_to_file("res://scenes/main.tscn") == OK,"open the shared front menu")
    var front := await ready_scene(true)
    check(front != null,"shared front menu ready before deployment")
    if front == null: await _finish(); return
    front.menu.start_requested.emit(false)
    var off := await ready_scene()
    check(off != null,"opt-out mission ready")
    if off == null: await _finish(); return
    check(off.player is Player and off.live_replay == null,"manual OFF mission deploys without a recorder, track, or disk session")
    off.pause_menu.menu_requested.emit()
    front = await ready_scene(true)
    check(front != null,"return to the shared front menu after opt-out deployment")
    if front == null: await _finish(); return
    var toggle: Button = front.menu._replay_btn
    var can_toggle := toggle != null and not toggle.disabled and toggle.is_visible_in_tree()
    check(can_toggle and toggle.text.ends_with("关"),"manual toggle is available and reflects OFF")
    if not can_toggle: await _finish(); return
    toggle.pressed.emit()
    check(Engine.get_meta("cqb_live_replay_enabled",false) and toggle.text.ends_with("开"),"actual menu toggle opts in")
    front.menu.start_requested.emit(false)
    var scene := await ready_scene()
    check(scene != null,"opt-in actual mission ready")
    if scene == null: await _finish(); return
    var replay: Node = scene.live_replay
    check(replay != null and replay.get_script().resource_path.ends_with("tactical_replay.gd"),"default is compact tactical recorder")
    if replay == null: await _finish(); return
    for i in 120: await get_tree().physics_frame
    check(replay.recording and replay.last_error.is_empty(),"tactical sampling runs: "+replay.last_error)
    check(replay.capture_samples.is_empty(),"production recording retains no diagnostic sample history by default")
    replay.capture_diagnostics = true
    for i in 4096: replay._record_diagnostic(i)
    check(replay.capture_samples.size() == 1024 and replay.capture_samples.has(4095),"diagnostic timings use a bounded 1024-slot ring")
    replay.capture_samples.clear()
    replay._sample_cursor = 0
    var player_id := ""; var enemy_id := ""
    var before: Dictionary = GameState.career.duplicate(true)
    var actor_count := 0
    for id in replay.tracks:
        var track = replay.tracks[id]
        actor_count += 1
        check(track.capture().size()==20,"constant twenty-byte state, no bones: "+id)
        if track.source is Player: player_id = id
        if track.source is Enemy: enemy_id = id
    check(not player_id.is_empty() and not enemy_id.is_empty(),"both player and off-camera enemies are recorded")
    check(replay.static_root.get_child_count()==1 and replay.static_root.get_child(0).mesh.get_surface_count()==1,"static world is one batched surface, not thousands of mesh nodes")
    if player_id.is_empty() or enemy_id.is_empty(): await _finish(); return
    var t = replay.tracks[player_id]
    var p: PackedByteArray = t.capture()
    check(t.apply(p),"compact state round trip")
    check(t.puppet.visible,"valid visible snapshot restores hidden replay puppet")
    var hidden := p.duplicate(); hidden.encode_u32(4,hidden.decode_u32(4)&~Proxy.VISIBLE)
    check(t.apply(hidden) and not t.puppet.visible,"hidden source snapshot hides proxy")
    check(t.apply(p) and t.puppet.visible,"visibility restored on reverse seek")
    var original: Transform3D = t.body.transform
    var invalid := p.duplicate(); invalid.encode_float(8,NAN)
    check(not t.apply(invalid) and t.body.transform==original,"invalid state rejected before any visual mutation")
    # Actual input path. No direct transform changes or fake fire event.
    var rounds: int = scene.player.weapon_mgr.current().ammo_in_mag
    var start: Vector3 = scene.player.global_position
    var e := InputEventAction.new(); e.action="move_left"; e.pressed=true; Input.parse_input_event(e)
    for i in 45: await get_tree().physics_frame
    e=InputEventAction.new();e.action="move_left";e.pressed=false;Input.parse_input_event(e)
    e=InputEventAction.new();e.action="fire";e.pressed=true;Input.parse_input_event(e)
    for i in 12: await get_tree().physics_frame
    e=InputEventAction.new();e.action="fire";e.pressed=false;Input.parse_input_event(e)
    check(scene.player.weapon_mgr.current().ammo_in_mag < rounds,"real shooting consumes actual ammunition")
    print("[TACTICAL-MOVE] start=", start, " end=",scene.player.global_position)
    check(scene.player.global_position.distance_to(start)>.5,"real movement changes player position")
    for i in 600: await get_tree().physics_frame
    check(replay.recording and replay.last_error.is_empty(),"whole off-camera world remains recordable")
    # Mechanism probes, not input-only combat evidence.
    var enemy = replay.tracks[enemy_id].source
    enemy._surrender()
    for i in 12: await get_tree().physics_frame
    check(bool(replay.tracks[enemy_id].capture().decode_u32(4)&Proxy.SURRENDER),"real surrender state recorded without rebuilding a rig")
    var frames: Array = replay.recorder.snapshot().frames
    var shots := false
    for frame in frames:
        for row in frame[1]:
            if row[0]==player_id and bool(row[8].decode_u32(4)&Proxy.SHOT): shots=true
    check(replay._join_writer(true),"background chunk completes before archive inspection")
    # Shot occurred earlier than ring window: check through flushed whole-session chunks too.
    for i in replay.session.index.size():
        var chunk: Dictionary = replay.session.read_chunk(i)
        for frame in chunk.frames:
            for row in frame[1]:
                if row[0]==player_id and bool(row[8].decode_u32(4)&Proxy.SHOT): shots=true
    check(shots,"real player's short fire action survives the recording cadence")
    scene.player.damage(1000.0,scene.player.global_position+Vector3.FORWARD)
    for i in 200:
        if scene.mode==scene.Mode.OVER: break
        await get_tree().physics_frame
    check(replay.session_ready and not replay.saved_path.is_empty(),"full tactical session saved at actual result: "+replay.last_error)
    check(not scene.results._replay_button.disabled,"real result offers replay")
    var path: String = replay.saved_path
    print("[TACTICAL-SAMPLES-US] ",JSON.stringify(Array(replay.capture_samples)))
    var samples: PackedInt64Array = replay.capture_samples.duplicate(); samples.sort()
    print("[TACTICAL-COST] samples=%d p50_us=%d p95_us=%d max_us=%d setup_us=%d actors=%d worker_peak_us=%d; offline main-thread CPU timings; disk validation/compression runs in bounded worker, NOT hardware FPS" % [samples.size(),samples[samples.size()/2],samples[int(samples.size()*.95)],samples[-1],replay.setup_us,actor_count,replay.writer_peak_us])
    check(replay.open(),"result opens whole-match tactical viewer")
    check(get_viewport().disable_3d,"paused original world is not rendered behind viewer")
    check(scene.player.weapon_mgr.vm.vm_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"hidden original first-person viewport does not keep rendering")
    print("[TACTICAL-DISK] chunks=",replay.session.index.size()," bytes=",replay.session.file_length(path)+replay.session.bytes_written," duration_us=",replay.playback.bounds().end_us)
    var visible_actors := 0
    for track in replay.tracks.values():
        if track.puppet.visible: visible_actors += 1
    check(visible_actors > 2,"sample actually renders player and off-camera actors")
    check(replay.view_camera.free_mode and replay.view_camera.follow_mode,"third-person follow camera is default, not first-person")
    var follow_anchor: Vector3 = replay._player_anchor
    var orbit_pose: Transform3D = replay.view_camera.pose
    check(replay.view_camera.orbit(Vector2(220.0,60.0)),"mouse drag orbits around the followed player")
    check(replay.view_camera.pose != orbit_pose and replay.view_camera.follow_mode,"orbit rotates without leaving third person")
    check(is_equal_approx(replay.view_camera.pose.origin.distance_to(follow_anchor),replay.view_camera.follow_distance),"orbit keeps the player at orbit radius")
    var before_zoom: float = replay.view_camera.follow_distance
    check(replay.view_camera.zoom(1),"wheel zoom adjusts third-person distance")
    check(replay.view_camera.follow_distance < before_zoom and replay.view_camera.follow_mode,"zoom pulls closer while still following")
    await capture_view("default-third-person")
    var lo: int=replay.playback.bounds().start_us;var hi: int=replay.playback.bounds().end_us
    check(lo==0 and hi>8000000,"full timeline starts at deployment and exceeds old death buffer")
    replay.playback.pause()
    var view_at: Transform3D=replay.view_camera.pose
    check(replay.view_camera.move_local(Vector3(1,1,-1),1,true),"fly freely through map without collision")
    var moved: Transform3D=replay.view_camera.pose
    for at in [hi,lo,hi/2,lo]:
        replay._show_sample(replay.playback.seek_us(int(at)))
        check(replay._playback_error.is_empty(),"random/reverse full timeline seek")
    check(replay.view_camera.pose==moved and moved!=view_at,"time seeking never snaps free camera back to player")
    check(not replay.vm_overlay.visible,"no costly first-person weapon overlay in tactical view")
    replay._show_sample(replay.playback.seek_us(hi))
    replay.xray_button.pressed.emit()
    check(replay._actor_xray,"actual viewer button enables post-match actor X-ray")
    check(replay.tracks[enemy_id].puppet.get_node("Body/Torso").material_override.no_depth_test,"enemy markers are visible through recorded walls")
    # Presentation-only camera placement: show recorded enemy position, never move simulation actors.
    var target: Vector3 = replay.tracks[enemy_id].puppet.position + Vector3.UP
    replay.view_camera.pose = Transform3D(Basis.IDENTITY,target+Vector3(4,3,5)).looking_at(target,Vector3.UP)
    replay._show_sample(replay.playback.seek_us(hi))
    await capture_view("enemy-overview")
    replay.close()
    check(not replay.tracks[enemy_id].puppet.get_node("Body/Torso").material_override.no_depth_test,"closing restores proxy depth presentation")
    check(not get_viewport().disable_3d,"closing restores original render state")
    check(scene.player.weapon_mgr.vm.vm_viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"close restores original weapon viewport update mode")
    var career: Dictionary=GameState.career.duplicate(true)
    scene.queue_free()
    for i in 4: await get_tree().process_frame
    var library:=Node3D.new();get_tree().root.add_child(library)
    var loaded=preload("res://scripts/replay/live_replay.gd").new();library.add_child(loaded)
    check(loaded.open_file(path),"new independent viewer reloads compact session without live scene: "+loaded.last_error)
    if loaded.view!=null:
        check(loaded.view_camera.free_mode and loaded.view_camera.follow_mode,"file reload also defaults to third-person follow camera")
        loaded._show_sample(loaded.playback.seek_us(hi))
        check(loaded._playback_error.is_empty(),"compact prototypes adopt and replay after original actors freed")
        loaded.close()
    library.queue_free()
    check(GameState.career==career,"free-camera seek/file replay do not change career")
    await _finish()
func capture_view(label: String) -> void:
    if OS.get_environment("TACTICAL_CAPTURE_DIR").is_empty(): return
    for i in 3: RenderingServer.force_draw(false); await get_tree().process_frame
    var image: Image=get_viewport().get_texture().get_image()
    DirAccess.make_dir_recursive_absolute(OS.get_environment("TACTICAL_CAPTURE_DIR"))
    check(image.save_png(OS.get_environment("TACTICAL_CAPTURE_DIR").path_join(label+".png"))==OK,"native tactical viewport captured: "+label)
func _finish() -> void:
    for action in ["move_left","fire"]:
        var e:=InputEventAction.new();e.action=action;e.pressed=false;Input.parse_input_event(e)
    get_tree().paused=false
    if get_tree().current_scene!=null:get_tree().current_scene.queue_free()
    for i in 4:await get_tree().process_frame
    print("[TACTICAL-REPLAY-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
