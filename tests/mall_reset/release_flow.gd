extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
const Records = preload("res://scripts/world/mall_reset/mall_reset_records.gd")
var passed := 0
var failed := 0
func check(ok: bool,label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    var runtime := Runtime.new()
    runtime.use_game_settings = true
    GameState.difficulty = 0
    GameState.with_buddy = false
    GameState.level_variant = 1
    GameState.pending_seed = 90123
    var daily := "--daily" in OS.get_cmdline_user_args()
    GameState.daily_mode = daily
    if daily:
        GameState.daily_seed = 20261229
        GameState.pending_seed = GameState.daily_seed
    var other_key := Records.key_for(0,false,1,"" if daily else "2026-12-29")
    var untouched := Records.read_record(other_key)
    add_child(runtime)
    await runtime.built
    check(runtime.nav_ready and runtime.failure.is_empty(),"release world builds")
    if not runtime.nav_ready:AudioManager.request_quit(1);return
    var count := int(GameState.diff_cfg().enemies)
    check(count==12 and runtime.enemies.size()==count,"standard production roster")
    check(runtime.stats.get("directory_count")==9,"two stair signs per floor and one office sign")
    # Check the authored approach side from eye height against actual world collision.
    var space := runtime.get_world_3d().direct_space_state
    var signs := 0
    for wall: Dictionary in runtime.geometry.walls:
        if wall.part!="lintel":continue
        var board := runtime.world.get_node_or_null("Directory_"+String(wall.portal).replace(".","_")) as MeshInstance3D
        if board==null:continue
        signs+=1
        var back := board.position.z-board.mesh.get_aabb().size.z*.5
        check(absf(back-wall.max[2])<.001 and board.position.y-.17>=wall.min[1] and board.position.y+.17<=wall.max[1],"board flush on "+wall.portal)
        var label := board.get_child(1) as Label3D
        var eye := board.global_position+Vector3(0,-1.1,2.4)
        var ray := PhysicsRayQueryParameters3D.create(eye,label.global_position,1|4)
        check(label.global_basis.z.dot(eye-label.global_position)>0 and space.intersect_ray(ray).is_empty(),"approach to "+wall.portal)
    check(signs==9,"all nine directory boards inspected")
    var paint := runtime.world.get_node_or_null("ExtractionPaint") as MeshInstance3D
    check(paint!=null and paint.position.distance_to(runtime.anchor("mall.a.exit"))<.02, "exit marking follows the objective")
    for path in [["entry","office","evidence","exit"],["entry","evidence","office","exit"]]:
        for i in 3:
            check(runtime.route_report(runtime.anchor("mall.a."+path[i]),runtime.anchor("mall.a."+path[i+1])).ok,"connected route "+path[i]+" to "+path[i+1])
    check(runtime.buddy==null,"solo entry does not secretly spawn a buddy")
    check(runtime.encounter_seed==GameState.pending_seed,"action seed passed to production encounter")
    check(runtime.get_node("MallSun").light_energy>.7,"day selection applied to actual lighting")
    var ui: CanvasLayer = runtime.interface
    ui.pause()
    check(get_tree().paused and ui.pause_menu.visible,"pause opens actual settings menu and pauses tree")
    var position: Vector3 = runtime.player.position
    var elapsed: float = runtime.elapsed
    Input.action_press("move_forward")
    for i in 12:await get_tree().process_frame
    Input.action_release("move_forward")
    check(runtime.player.position.is_equal_approx(position) and runtime.elapsed==elapsed,"paused player and mission timer do not advance")
    ui.resume()
    check(not get_tree().paused and not ui.pause_menu.visible,"resume returns to action")
    ui.show_map()
    check(ui.map_panel.visible and get_tree().paused and ui.floorplan.floor_index==1,"floorplan opens on actual current floor and pauses")
    check(ui.floorplan.point(-28,-18).y>=30 and ui.floorplan.point(28,26).y<=440,"whole plaza and all floors stay above floorplan legend")
    ui.floorplan.floor_index = 3
    ui.floorplan.queue_redraw()
    for i in 2:await get_tree().process_frame
    check(ui.floorplan.floor_index==3,"four-floor plan can select third floor")
    var escape := InputEventKey.new()
    escape.keycode = KEY_ESCAPE
    escape.pressed = true
    ui._unhandled_input(escape)
    check(not get_tree().paused and not ui.map_panel.visible,"Escape closes floorplan and resumes")
    for enemy in runtime.enemies:
        enemy.set_physics_process(false)
        enemy.set_process(false)
        enemy.state = Enemy.State.SURRENDER
    runtime.player.set_physics_process(false)
    runtime.player.position = runtime.anchor("mall.a.exit")
    await get_tree().process_frame
    check("先取任一证物" in runtime.hud.text and not runtime.can_extract(runtime.player.position),"explain missing evidence at exit")
    check(runtime.hostiles_remaining()==count,"all raised hands are still outstanding until restrained")
    var first := 1 if "--book-first" in OS.get_cmdline_user_args() else 0
    runtime.evidence[first].take()
    runtime._on_evidence_taken(runtime.evidence[first])
    check(runtime.collected==1,"duplicate evidence event is idempotent")
    await get_tree().process_frame
    check(("前往 3F" if first==1 else "前往 B1") in runtime.hud.text, "show only remaining target")
    runtime.evidence[1-first].take()
    await get_tree().process_frame
    check("上铐" in runtime.hud.text and "F1/F2" not in runtime.hud.text,"solo reminder for surrendered actors")
    check(not runtime.can_extract(runtime.player.position),"evidence plus unarrested surrender cannot finish")
    # Actual Enemy.arrest invokes cuffing transition, not a fabricated state for this check.
    for enemy in runtime.enemies.slice(0,-1):enemy.arrest()
    await get_tree().process_frame
    check(runtime.last_contact_at>=0 and not runtime.mission_over,"last unresolved actor starts timer")
    for i in 4:await get_tree().process_frame
    runtime.enemies[-1].arrest()
    check(runtime.hostiles_remaining()==0,"real Enemy.arrest controls the full roster")
    check(runtime.can_extract(runtime.player.position),"real cuffing plus evidence unlocks physical exit")
    var emissions := {"count":0}
    runtime.mission_finished.connect(func(_won):emissions.count+=1)
    for i in 3:await get_tree().process_frame
    check(runtime.mission_over and runtime.mission_won,"action completes only after actual arrests and exit")
    check(ui.result_panel.visible and runtime.result.arrests==count,"debrief displays real arrest count")
    check(runtime.result.get("last_contact_s",-1)>0,"final contact duration survives debrief")
    check(runtime.result.get("return_s",-1.0)>=0 and runtime.result.area_clear_s>=runtime.result.evidence_complete_s,"split timings recorded")
    check(runtime.result.get("last_surrender_s",-1)>0 and is_equal_approx(runtime.result.last_surrender_s,runtime.result.last_contact_s),"last surrendered actor waits for restraint")
    var viewport := Rect2(0,0,1280,720)
    check(viewport.encloses(ui.result_panel.get_global_rect()) and ui.result_panel.get_global_rect().encloses(ui.result_label.get_global_rect()),"debrief text and panel fit")
    runtime.finish(true)
    check(emissions.count==1,"finish event and record are committed at most once")
    var key := Records.key_for(0,false,1,"2026-12-29" if daily else "")
    var record := Records.read_record(key)
    check(record.get("wins",0)>=1 and record.last.seed==GameState.pending_seed,"independent versioned result roundtrips")
    check(Records.read_record(other_key)==untouched,"daily and free scores stay isolated")
    check(key!=Records.key_for(0,true,1,"") and key!=Records.key_for(0,false,1,"2026-10-23"),"solo/buddy/daily are distinct leaderboards")
    var test_path := "user://mall_records_contract.cfg"
    DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
    check(Records.store("test",{"won":true,"elapsed":20.0},test_path)==OK,"atomic record save succeeds")
    Records.store("test",{"won":true,"elapsed":30.0},test_path)
    var row := Records.read_record("test",test_path)
    check(row.runs==2 and row.wins==2 and row.best_seconds==20.0,"slower replay cannot overwrite best time")
    Records.store("test",{"won":false,"elapsed":1.0},test_path)
    row = Records.read_record("test",test_path)
    check(row.runs==3 and row.wins==2 and row.best_seconds==20.0,"failed quick run cannot replace successful best")
    check(runtime.stats.dressing.compound_body_savings>1000,"fixture collision grouping removes redundant bodies")
    check(runtime.stats.cover_points>=16,"grouping preserves measured AI cover")
    print("MALL_RELEASE_FLOW passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
