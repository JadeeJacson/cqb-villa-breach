extends "res://tests/villa_round2/verify_training_buddy_live.gd"
func _run() -> void:
    var career: Dictionary = GameState.career.duplicate(true)
    check(get_tree().change_scene_to_file("res://scenes/flow/training_buddy.tscn") == OK,"basic tutorial entry")
    var scene: Node
    for i in 1000:
        scene = get_tree().current_scene
        if scene != null and scene.get("level_ready") == true: break
        await get_tree().process_frame
    check(scene != null and scene.get("level_ready") == true,"basic navigation ready")
    if scene == null or scene.get("level_ready") != true: await _finish(); return
    await _modal_fits(scene,"four-choice squad intro")
    var entry: Button
    for button in scene.actions.get_children():
        if button.text.begins_with("队友上铐"): entry = button
    check(entry != null,"cuff tutorial reachable from real menu")
    if entry == null: await _finish(); return
    entry.pressed.emit(); await _frames(3)
    for i in 1000:
        scene = get_tree().current_scene
        if scene != null and scene.get("prisoner") != null and scene.get("level_ready") == true: break
        await get_tree().process_frame
    check(scene != null and scene.get("prisoner") != null,"authored surrender lesson ready")
    if scene == null or scene.get("prisoner") == null: await _finish(); return
    check(scene.prisoner is Enemy and scene.prisoner.state == Enemy.State.SURRENDER,"real Enemy is pre-surrendered, not pre-arrested")
    check(not scene.prisoner.is_physics_processing() and scene.text.text.contains("预先投降"),"role AI restriction disclosed")
    await _modal_fits(scene,"cuff intro"); await _capture("cuff-intro")
    scene.actions.get_child(0).pressed.emit(); await _frames(6)
    await _practice_fits(scene)
    var origin: Vector3 = scene.buddy.global_position
    # Real mouse event aims at Buddy; no transform/teleport/command writes.
    var target: Vector3 = scene.buddy.global_position + Vector3.UP*1.3
    var direction: Vector3 = (target-scene.player.eye_position()).normalized()
    var yaw := atan2(-direction.x,-direction.z); var pitch := asin(direction.y)
    var event := InputEventMouseMotion.new()
    event.relative = Vector2((scene.player._yaw-yaw)/GameState.sensitivity,(scene.player._pitch-pitch)/GameState.sensitivity)
    Input.parse_input_event(event); await _frames(4)
    check(scene.player._buddy_aimed() == scene.buddy,"actual view ray/cone selects Buddy")
    await _tap("squad_cuff")
    check(scene.command_id >= 0 and scene.buddy.command_phase == "executing","real H accepted and executes cuff order")
    check(not scene.cuff_complete and scene.prisoner.state == Enemy.State.SURRENDER,"acceptance is not arrest")
    await _tap("ui_cancel")
    var frozen: Vector3 = scene.buddy.global_position
    await _frames(80)
    check(get_tree().paused and scene.buddy.global_position.is_equal_approx(frozen) and not scene.cuff_complete,"pause freezes actual approach/cuff")
    await _modal_fits(scene,"cuff pause")
    await _tap("ui_cancel")
    var travelled := 0.0
    for i in 900:
        travelled = maxf(travelled, scene.buddy.global_position.distance_to(origin))
        if scene.cuff_complete: break
        await _frames(1)
    check(scene.cuff_complete and scene.prisoner.state == Enemy.State.ARRESTED,"real navigation and Enemy.arrest complete cuff")
    check(scene.prisoner._rig.restraint.phase() == "cuffed_hold" and scene.prisoner._rig.joint("Hips").get_node("Cuffs").visible,"completion waits for real hands-behind pose and visible cuffs")
    check(travelled>2.5,"Buddy physically travelled to prisoner")
    await _frames(3)
    check(not scene.active and get_tree().paused and scene.title.text.contains("完成"),"completion modal follows actual completed event")
    check(GameState.career == career,"tutorial does not write career")
    await _modal_fits(scene,"cuff complete"); await _capture("cuff-complete")
    scene.actions.get_child(1).pressed.emit(); await _frames(4)
    check(get_tree().get_nodes_in_group("enemies").is_empty(),"leaving lesson releases real training prisoner")
    await _finish()

func _finish() -> void:
    for action in ["move_forward","move_back","squad_hold","squad_follow","squad_area","squad_cuff","fire"]: _press(action,false)
    get_tree().paused = false
    if get_tree().current_scene != null: get_tree().current_scene.queue_free()
    await _frames(4)
    check(get_tree().get_nodes_in_group("buddies").is_empty(),"teardown frees production Buddy")
    print("[TRAINING-BUDDY-CUFF-LIVE-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures == 0 else 1)
