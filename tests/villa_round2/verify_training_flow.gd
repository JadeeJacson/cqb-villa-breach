extends "res://tests/villa_round2/verify_full_mission.gd"
const Hit = preload("res://scripts/ai/hitboxes.gd")
func _training() -> Node:
    for frame in 600:
        var scene := get_tree().current_scene
        if is_instance_valid(scene) and scene.get("player") != null and scene.get("panel") != null:
            return scene
        await get_tree().process_frame
    return null

func _run() -> void:
    var career: Dictionary = GameState.career.duplicate(true)
    var records: Array = GameState.records.duplicate(true)
    var best: Dictionary = GameState.best_scores.duplicate(true)
    var config := [GameState.mission,GameState.op,GameState.difficulty,GameState.level_variant,GameState.pending_seed]
    check(get_tree().change_scene_to_file("res://scenes/flow/training.tscn") == OK,"load production training scene")
    var scene := await _training()
    check(scene != null,"training constructed")
    if scene == null: AudioManager.request_quit(1);return
    check(get_tree().paused and scene.stage == scene.Stage.INTRO,"intro safely pauses real player")
    check(scene.player is Player and scene.target is Enemy and scene.hostage is Hostage and scene.evidence is Evidence and scene.door is Door,"training reuses real production mechanisms")
    check(not scene.target.is_physics_processing(),"passive target explicitly has autonomous AI disabled")
    check(scene.get_node_or_null("GameManager") == null,"no scoring manager in training")
    scene.start_practice(true)
    check(not get_tree().paused and scene.step == 0,"guided practice resumes real player")
    Input.action_press("move_forward")
    for frame in 40: await get_tree().physics_frame
    Input.action_release("move_forward")
    await get_tree().process_frame
    check(scene.step == 1,"actual movement, not Next button, completes first lesson")
    var p: Player = scene.player
    # Aim actual camera through the real torso hitbox. Weapon.try_fire consumes
    # real ammo, raycasts and emits actual hit/fired events.
    var point: Vector3 = Hit.point_at(scene.target,Hit.TORSO,1)
    var delta: Vector3 = point - p.eye_position()
    p._yaw = atan2(-delta.x,-delta.z)
    p._pitch = atan2(delta.y,Vector2(delta.x,delta.z).length())
    p.rotation.y = p._yaw
    p.rig.rotation.x = 0.0
    p.cam.rotation.x = p._pitch
    Input.action_press("aim")
    for frame in 40: await get_tree().physics_frame
    var gun: Weapon = p.weapon_mgr.weapons[0]
    var before_ammo: int = gun.ammo_in_mag
    check(gun.try_fire(0.0),"actual production weapon fires")
    Input.action_release("aim")
    for frame in 3: await get_tree().process_frame
    check(gun.ammo_in_mag == before_ammo - 1 and scene.hits > 0,"real ammo consumed and real hit registered")
    check(scene.step == 2,"real hit advances lesson")
    gun.start_reload()
    for frame in 300:
        await get_tree().physics_frame
        if not gun.is_reloading: break
    for frame in 3: await get_tree().process_frame
    check(scene.step == 3 and gun.ammo_in_mag > before_ammo - 1,"actual reload completion advances lesson")
    # Interaction mechanics are invoked directly here; separate formal-flow/UI
    # tests cover key dispatch. Never synthesize an evidence/rescue success event.
    scene.door.swing_open(scene.player.global_position)
    for frame in 100: await get_tree().physics_frame
    check(scene.step == 4 and scene.door.open_frac > .4,"actual moving door opens")
    scene.hostage.rescue()
    for frame in 3: await get_tree().process_frame
    check(scene.step == 5 and scene.hostage.state == Hostage.State.RESCUED,"actual rescue advances lesson")
    scene.evidence.take()
    for frame in 3: await get_tree().process_frame
    check(scene.stage == scene.Stage.BRIEFING and scene.step == 6,"actual collected evidence reaches briefing")
    check(GameState.career == career and GameState.records == records and GameState.best_scores == best,"practice did not alter career/records/ranks")
    check([GameState.mission,GameState.op,GameState.difficulty,GameState.level_variant,GameState.pending_seed] == config,"selected mission and equipment context not overwritten")
    scene.restart_training()
    scene = await _training()
    check(scene.stage == scene.Stage.INTRO and scene.step == 0,"reset returns to fresh introduction")
    scene.start_practice(false)
    var event := InputEventAction.new();event.action="ui_cancel";event.pressed=true
    scene._unhandled_input(event)
    check(get_tree().paused and scene.stage == scene.Stage.PAUSED,"actual Esc handler pauses free range")
    scene.resume_practice()
    check(not get_tree().paused and scene.step == -1,"resume preserves free-range mode")
    scene.briefing()
    scene.return_menu()
    var main := await ready_scene()
    check(main != null and main.mode == main.Mode.MENU and not get_tree().paused,"return to actual formal main menu")
    check(main.menu.has_signal("training_requested"),"main menu exposes repeatable training entry")
    main.menu.training_requested.emit()
    scene = await _training()
    check(scene != null and scene.stage == scene.Stage.INTRO,"main menu can reenter training")
    scene.briefing()
    scene.launch_mission()
    main = await ready_scene()
    check(main != null and main.mode == main.Mode.RUNNING and main.player != null,"briefing launches the actual selected mission")
    check(main.live_replay == null,"experimental expensive recorder remains off by default")
    check(GameState.career == career and GameState.records == records,"training/reentry/start still do not award a completed round")
    main.queue_free()
    for frame in 4: await get_tree().process_frame
    check(not get_tree().paused and get_tree().get_nodes_in_group("player").is_empty(),"flow teardown clears pause and duplicate players")
    print("[TRAINING-FLOW-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
