extends Node
## Production Player/Buddy and real navigation. Only input events drive progress.
var controller := false
var checks := 0
var failures := 0
func _ready() -> void:
    if not controller:
        var driver: Node = get_script().new()
        driver.controller = true
        get_tree().root.add_child.call_deferred(driver)
        return
    process_mode = Node.PROCESS_MODE_ALWAYS
    _run.call_deferred()
func check(value: bool, message: String) -> void:
    checks += 1
    print("[BUDDY-TRAINING-OK] " if value else "[BUDDY-TRAINING-FAIL] ",message)
    if not value: failures += 1
func _frames(count: int) -> void:
    for i in count: await get_tree().physics_frame
func _press(action: String, down: bool) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = down
    Input.parse_input_event(event)
func _tap(action: String) -> void:
    _press(action,true)
    await _frames(3)
    _press(action,false)
    await _frames(3)
func _modal_fits(scene: Node, tag: String) -> void:
    for i in 5: await get_tree().process_frame
    var rectangle: Rect2 = scene.panel.get_global_rect()
    check(Rect2(Vector2.ZERO,Vector2(1280,720)).encloses(rectangle),tag+": modal inside viewport design frame")
    check(rectangle.encloses(scene.title.get_global_rect()) and rectangle.encloses(scene.text.get_global_rect()),tag+": heading and wrapped body contained")
    check(scene.text.get_minimum_size().y <= scene.text.size.y,tag+": body fits actual wrapped text")
    var previous: Rect2 = scene.text.get_global_rect()
    for button in scene.actions.get_children():
        var bounds: Rect2 = button.get_global_rect()
        check(rectangle.encloses(bounds) and not previous.intersects(bounds),tag+": button contained without overlap "+button.text)
        previous = bounds
func _practice_fits(scene: Node) -> void:
    for i in 5: await get_tree().process_frame
    var rectangle: Rect2 = scene.prompt.get_global_rect()
    check(Rect2(Vector2.ZERO,Vector2(1280,720)).encloses(rectangle),"practice prompt stays inside design frame")
    check(not rectangle.intersects(scene.hud._task_box.get_global_rect()) and not rectangle.intersects(scene.hud._time_box.get_global_rect()) and not rectangle.intersects(scene.hud._interact.get_global_rect()),"practice prompt clears real HUD objectives, timer and center interaction")
    check(scene.prompt.get_minimum_size().y <= scene.prompt.size.y,"full real instruction fits allocated height")
func _capture(tag: String) -> void:
    var output := OS.get_environment("BUDDY_TRAINING_CAPTURE_DIR")
    if output.is_empty(): return
    if DisplayServer.get_name() == "headless":
        check(false,"native capture refuses headless")
        return
    if DirAccess.make_dir_recursive_absolute(output) != OK:
        check(false,"native capture output directory writable")
        return
    if "--offline-draw" in OS.get_cmdline_user_args():
        # Native viewport, explicit offline render. No realtime/FPS claim.
        RenderingServer.force_draw(false)
    else:
        await RenderingServer.frame_post_draw
    var image := get_viewport().get_texture().get_image()
    if image == null or image.is_empty():
        check(false,"native viewport image nonempty: "+tag)
        return
    var error := image.save_png(output.path_join("buddy-"+tag+".png"))
    check(error == OK,"native PNG write succeeds: "+tag)
    print("[BUDDY-TRAINING-CAPTURE] tag=",tag," size=",image.get_size()," save=",error," renderer=",RenderingServer.get_current_rendering_method())
func _finish() -> void:
    for action in ["move_forward","move_back","squad_hold","squad_follow","squad_area","fire"]: _press(action,false)
    get_tree().paused = false
    if get_tree().current_scene != null: get_tree().current_scene.queue_free()
    await _frames(4)
    check(get_tree().get_nodes_in_group("buddies").is_empty(),"teardown frees production Buddy")
    print("[TRAINING-BUDDY-LIVE-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures == 0 else 1)
func _run() -> void:
    check(ResourceLoader.exists("res://scenes/flow/training_buddy.tscn"),"optional real buddy lesson exists")
    if failures:
        await _finish()
        return
    var career: Dictionary = GameState.career.duplicate(true)
    var records: Array = GameState.records.duplicate(true)
    check(get_tree().change_scene_to_file("res://scenes/flow/training.tscn") == OK,"existing training scene remains entry")
    var range_deadline := Time.get_ticks_msec() + 15000
    var range_scene: Node
    while Time.get_ticks_msec() < range_deadline:
        range_scene = get_tree().current_scene
        if range_scene != null and range_scene.get("player") != null and range_scene.get("panel") != null: break
        await get_tree().process_frame
    check(range_scene != null and range_scene.get("player") != null,"original range fully ready within budget")
    if range_scene == null or range_scene.get("player") == null:
        await _finish()
        return
    range_scene._tactical_menu()
    await _frames(3)
    var entry: Button
    for child in range_scene.actions.get_children():
        if child is Button and child.text.begins_with("队友 ·"): entry = child
    check(entry != null,"optional squad entry is a real visible button")
    await _modal_fits(range_scene,"tactical chooser")
    await _capture("choice")
    if entry == null:
        await _finish()
        return
    entry.pressed.emit()
    var deadline := Time.get_ticks_msec() + 15000
    var scene: Node
    while Time.get_ticks_msec() < deadline:
        scene = get_tree().current_scene
        if scene != null and scene.get("level_ready") == true: break
        await get_tree().process_frame
    check(scene != null and scene.get("level_ready") == true,"bake and region ownership ready within budget")
    if scene == null or scene.get("level_ready") != true:
        await _finish()
        return
    check(scene.navigation_result.ready and scene.navigation_result.diagnostics.queryable,"own baked region is queryable, not merely an old map iteration")
    check(scene.player is Player and scene.player.get_script().resource_path == "res://scripts/player/player.gd","real production Player")
    check(scene.buddy is Buddy and scene.buddy.get_script().resource_path == "res://scripts/ai/buddy.gd","real production Buddy")
    check(get_tree().get_nodes_in_group("enemies").is_empty(),"explicit safe arena has no passive hostile actors")
    check(get_tree().paused and not scene.active,"intro waits for player choice")
    await _modal_fits(scene,"buddy intro")
    await _capture("intro")
    scene.actions.get_child(0).pressed.emit()
    await _frames(90)
    await _practice_fits(scene)
    await _capture("practice")
    var initial_ammo: int = scene.player.weapon_mgr.current().ammo_in_mag
    _press("fire",true)
    await _frames(12)
    _press("fire",false)
    await _frames(12)
    check(scene.player.weapon_mgr.current().ammo_in_mag < initial_ammo,"real shots consume practice ammunition")
    check(scene.active and not get_tree().paused and scene.lesson.step == 0,"start observes but never grants automatic progress")
    await _tap("squad_area")
    await _frames(90)
    check(scene.buddy.order == Buddy.Order.SECTOR and scene.lesson.step == 0,"wrong real command cannot satisfy HOLD")
    # Identity boundary injection, not gameplay success evidence.
    EventBus.buddy_command_changed.emit(scene.player,999,Buddy.Order.HOLD,"executing","")
    await _frames(2)
    check(scene.lesson.step == 0 and scene.lesson._id == -1,"foreign actor event cannot arm observer")
    await _tap("squad_hold")
    var hold_anchor: Vector3 = scene.buddy.global_position
    await _frames(90)
    check(scene.buddy.order == Buddy.Order.HOLD and scene.lesson.step == 0,"accepted HOLD alone is insufficient while player remains nearby")
    await _tap("ui_cancel")
    await _modal_fits(scene,"buddy pause")
    await _capture("paused")
    var paused_at: Vector3 = scene.buddy.global_position
    var stable: float = scene.lesson.stable_seconds
    await _frames(120)
    check(get_tree().paused and scene.lesson.stable_seconds == stable and scene.buddy.global_position.distance_to(paused_at) < 0.001,"pause freezes physical movement and observation")
    await _tap("ui_cancel")
    check(not get_tree().paused and scene.active,"Esc resumes existing command lesson")
    _press("move_forward",true)
    for i in 240:
        if scene.player.global_position.distance_to(hold_anchor) >= 6.2: break
        await _frames(1)
    _press("move_forward",false)
    await _frames(85)
    check(scene.player.global_position.distance_to(hold_anchor) >= 6.0,"real input physically moves Player away")
    check(scene.buddy.global_position.distance_to(hold_anchor) < 0.65 and scene.lesson.step == 1,"HOLD physically remains and completes sustained separation")
    await _tap("squad_hold")
    await _frames(65)
    check(scene.lesson.step == 1,"out-of-order repeat cannot complete FOLLOW")
    await _tap("squad_follow")
    await _tap("squad_hold")
    await _frames(65)
    check(scene.lesson.step == 1 and scene.lesson._id == -1,"real reassignment cancels pending FOLLOW evidence")
    var follow_start: Vector3 = scene.buddy.global_position
    await _tap("squad_follow")
    for i in 720:
        if scene.lesson.step == 2: break
        await _frames(1)
    print("[BUDDY-TRAINING-METRIC] follow_travel=",scene.buddy.global_position.distance_to(follow_start)," separation=",scene.buddy.global_position.distance_to(scene.player.global_position))
    check(scene.buddy.global_position.distance_to(follow_start) >= 2.5,"production navigation walks Buddy, no teleport")
    check(scene.buddy.global_position.distance_to(scene.player.global_position) <= 3.5 and scene.lesson.step == 2,"real FOLLOW arrives and stays near Player")
    await _tap("squad_area")
    var sector_anchor: Vector3 = scene.buddy.global_position
    _press("move_back",true)
    for i in 240:
        if scene.player.global_position.distance_to(sector_anchor) >= 6.2: break
        await _frames(1)
    _press("move_back",false)
    await _frames(100)
    check(scene.player.global_position.distance_to(sector_anchor) >= 5.0,"Player really leaves occupied area")
    check(scene.buddy.order == Buddy.Order.SECTOR and scene.buddy.global_position.distance_to(sector_anchor) <= 2.0,"SECTOR does not follow distant Player")
    check(scene.lesson.done() and not scene.active and get_tree().paused,"three real behaviors finish into safe completion modal")
    check(GameState.career == career and GameState.records == records,"practice changes no career or records")
    if scene.lesson.done():
        await _modal_fits(scene,"buddy completion")
        await _capture("complete")
        var spent_ammo: int = scene.player.weapon_mgr.current().ammo_in_mag
        scene.actions.get_child(0).pressed.emit()
        await _frames(2)
        check(scene.active and scene.lesson.step == 0 and not scene.lesson.done(),"retry clears observation, not actors")
        check(scene.buddy.global_position.distance_to(sector_anchor) <= 2.0,"retry never teleports Buddy")
        check(scene.player.weapon_mgr.current().ammo_in_mag == spent_ammo and spent_ammo < initial_ammo,"retry preserves actually spent rounds")
        await _tap("ui_cancel")
        scene.actions.get_child(2).pressed.emit()
        await _frames(6)
        check(get_tree().current_scene.get_script().resource_path == "res://scripts/flow/training_flow.gd","return restores original training chooser")
        check(get_tree().get_nodes_in_group("buddies").is_empty(),"return frees squad and its event subscription")
        check(GameState.career == career and GameState.records == records,"return still awards nothing")
    await _finish()
