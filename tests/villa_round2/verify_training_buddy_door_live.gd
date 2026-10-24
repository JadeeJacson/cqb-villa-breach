extends "res://tests/villa_round2/verify_training_buddy_live.gd"
## Real UI entry, Player input, Buddy navigation, Door and Throwable physics.
## No teleport, direct production commands, HP/ammo writes or success injections.
var phases: Array[String] = []
func _record(actor: Node, _id: int, action: int, phase: String, _reason: String) -> void:
    if actor is Buddy: phases.append(str(action)+":"+phase)
func _until(scene: Node, expected: int, budget: int) -> bool:
    for i in budget:
        if scene.lesson.step == expected: return true
        await _frames(1)
    return scene.lesson.step == expected
func _run() -> void:
    var career: Dictionary = GameState.career.duplicate(true)
    var records: Array = GameState.records.duplicate(true)
    EventBus.buddy_command_changed.connect(_record)
    check(get_tree().change_scene_to_file("res://scenes/flow/training_buddy.tscn") == OK,"load existing real squad entry")
    var scene: Node
    var deadline := Time.get_ticks_msec()+15000
    while Time.get_ticks_msec()<deadline:
        scene=get_tree().current_scene
        if scene != null and scene.get("level_ready")==true: break
        await get_tree().process_frame
    check(scene != null and scene.get("level_ready")==true,"basic squad navigation ready")
    if scene == null or scene.get("level_ready")!=true:
        await _finish();return
    var entry: Button
    for button in scene.actions.get_children():
        if button.text.begins_with("破门与开缝投掷"): entry=button
    check(entry != null,"door exercise reachable through real visible button")
    if entry == null:
        await _finish();return
    entry.pressed.emit()
    await _frames(2)
    deadline=Time.get_ticks_msec()+15000
    while Time.get_ticks_msec()<deadline:
        scene=get_tree().current_scene
        if scene != null and scene.get("training_door") != null and scene.get("level_ready")==true: break
        await get_tree().process_frame
    check(scene != null and scene.get("training_door") != null and scene.get("level_ready")==true,"real door navigation finishes within budget")
    if scene == null or scene.get("training_door")==null or scene.get("level_ready")!=true:
        await _finish();return
    check(scene.player is Player and scene.buddy is Buddy and scene.training_door is Door,"production actors and hinge door, no fixture")
    check(get_tree().get_nodes_in_group("enemies").is_empty() and get_tree().get_nodes_in_group("hostages").is_empty(),"independent safe arena has no enemies or hostages")
    check(get_tree().paused and scene.text.text.contains("真实危险"),"intro discloses actual danger and waits for choice")
    await _modal_fits(scene,"door intro")
    await _capture("door-intro")
    var origin: Vector3=scene.buddy.global_position
    scene.actions.get_child(0).pressed.emit()
    await _frames(4)
    var flash: int=scene.buddy.flash_count
    var frag: int=scene.buddy.frag_count
    check(flash==scene.player.weapon_mgr.flash_count*2 and frag==scene.player.weapon_mgr.frag_count*2 and flash>0 and frag>0,"initial inventory comes from real first-physics provisioning")
    check(scene.active and scene.lesson.step==0 and scene.training_door.is_closed(),"idle cannot complete breach")
    await _practice_fits(scene)
    await _capture("door-practice")
    check(scene.prompt.text.contains(GameState.bound_key_text("squad_breach")),"breach instruction uses actual mapped key")
    await _tap("squad_hold")
    check(scene.lesson.step==0,"wrong real HOLD cannot complete breach")
    # Negative identity injection, not gameplay-success evidence.
    scene.lesson.command_changed(scene.player,999,int(Buddy.Order.BREACH),"completed","")
    check(scene.lesson.step==0,"foreign actor completion cannot forge breach")
    await _tap("squad_breach")
    check(scene.buddy.command_action==Buddy.Order.BREACH and scene.buddy.command_phase=="executing","real Player key starts actual Buddy breach")
    check(scene.lesson.step==0,"accepted/executing is not physical completion")
    await _tap("ui_cancel")
    var frozen: Vector3=scene.buddy.global_position
    var aperture: float=scene.training_door.open_frac
    await _frames(70)
    check(get_tree().paused and scene.buddy.global_position.distance_to(frozen)<0.001 and is_equal_approx(aperture,scene.training_door.open_frac) and scene.lesson.step==0,"pause freezes real navigation, door and observer")
    await _tap("ui_cancel")
    check(await _until(scene,1,500),"actual approaching and opening completes breach")
    await _frames(3)
    check(scene.buddy.global_position.distance_to(origin)>1.0 and scene.training_door.is_open,"Buddy moved physically and door actually opened")
    check(phases.has(str(Buddy.Order.BREACH)+":completed"),"actual breach emitted completed lifecycle")
    check(get_tree().paused and scene.text.text.contains("不会传送"),"between-exercise reset explicitly disclosed")
    await _modal_fits(scene,"door preparation")
    await _capture("door-preparation")
    scene.actions.get_child(0).pressed.emit()
    check(await _until(scene,2,100),"normal animated door close prepares throws")
    check(scene.training_door.is_closed() and scene.buddy.flash_count==flash and scene.buddy.frag_count==frag,"training reset closes real leaf without resupply")
    await _tap("squad_flash")
    await _tap("squad_hold")
    await _frames(60)
    check(scene.lesson.step==2 and scene.buddy.flash_count==flash,"real early reassignment cancels unfinished flash evidence")
    await _tap("squad_flash")
    check(await _until(scene,3,400),"real Buddy releases physical flash through real gap")
    var item: Throwable=scene.lesson.projectile
    check(is_instance_valid(item) and item.instigator==scene.buddy and item.kind=="flash" and item.get_script().resource_path=="res://scripts/weapons/throwable.gd","actual Buddy-owned production flash identity tracked")
    if not is_instance_valid(item):
        await _finish();return
    check(scene.buddy.flash_count==flash-1,"actual Buddy flash inventory decremented exactly once")
    var stray:=Throwable.new();stray.instigator=scene.buddy;stray.kind="flash"
    check(not scene.lesson.detonated(stray) and scene.lesson.step==3,"foreign entity detonation cannot skip fuse")
    stray.free()
    await _tap("ui_cancel")
    check(scene.text.text.contains("正常关闭训练门"),"pause describes actual retry door reset")
    await _modal_fits(scene,"door pause")
    await _capture("door-paused")
    var fuse: float=item._fuse
    await _frames(90)
    check(get_tree().paused and is_instance_valid(item) and is_equal_approx(fuse,item._fuse) and scene.lesson.step==3,"pause freezes actual Buddy flash fuse and progress")
    await _tap("ui_cancel")
    check(await _until(scene,4,200),"same real flash detonation advances to frag")
    await _frames(3)
    check(not is_instance_valid(item),"flash freed by normal physical lifecycle")
    check(scene.prompt.text.contains(GameState.bound_key_text("squad_frag")),"frag instruction uses actual mapped key")
    await _tap("squad_frag")
    check(await _until(scene,5,400),"actual Buddy releases production frag through gap")
    var grenade: Throwable=scene.lesson.projectile
    check(is_instance_valid(grenade) and grenade.instigator==scene.buddy and grenade.kind=="frag","actual Buddy-owned frag identity tracked")
    check(scene.buddy.frag_count==frag-1 and scene.buddy.flash_count==flash-1,"each real throw consumes its own inventory")
    check(await _until(scene,6,220),"same real frag detonates before completion")
    await _frames(4)
    check(get_tree().paused and not scene.active and scene.lesson.done(),"safe completion modal only after real detonation")
    check(not scene.player.is_dead and not scene.buddy.is_dead and not scene.buddy.is_downed,"normal safe-route exercise needs no invulnerability")
    check(scene.text.text.contains("没有验证") and scene.text.text.contains("上铐"),"completion does not claim untested hostage or cuff tactics")
    await _modal_fits(scene,"door completion")
    await _capture("door-complete")
    check(GameState.career==career and GameState.records==records,"entire live exercise awards no career or records")
    var at: Vector3=scene.player.global_position
    scene.actions.get_child(0).pressed.emit()
    await _frames(2)
    check(scene.lesson.step==0 and scene.buddy.flash_count==flash-1 and scene.buddy.frag_count==frag-1,"retry observer resets without inventory restoration")
    check(scene.player.global_position.distance_to(at)<0.01,"retry never teleports Player")
    await _tap("ui_cancel")
    # Return through the explicit original chooser callback.
    scene.return_training()
    await _frames(25)
    check(get_tree().current_scene.get_script().resource_path=="res://scripts/flow/training_flow.gd","return restores original training scene")
    check(get_tree().get_nodes_in_group("buddies").is_empty(),"return releases actual Buddy and scoped signal bindings")
    check(GameState.career==career and GameState.records==records,"return still awards nothing")
    await _finish()
func _finish() -> void:
    for action in ["squad_breach","squad_flash","squad_frag","squad_hold","ui_cancel"]: _press(action,false)
    get_tree().paused=false
    if get_tree().current_scene != null: get_tree().current_scene.queue_free()
    await _frames(4)
    check(get_tree().get_nodes_in_group("buddies").is_empty(),"teardown frees production squad")
    print("[TRAINING-BUDDY-DOOR-LIVE-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
