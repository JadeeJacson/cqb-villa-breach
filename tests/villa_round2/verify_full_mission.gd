extends Node
const B=preload("res://scripts/world/villa_mission_builder.gd")
const Missions=preload("res://scripts/world/missions.gd")
const O=preload("res://scripts/world/objectives.gd")
var controller:=false
var checks:=0
var failures:=0
func _ready() -> void:
    if not controller:
        var driver: Node=get_script().new();driver.controller=true
        get_tree().root.add_child.call_deferred(driver);return
    process_mode=Node.PROCESS_MODE_ALWAYS
    _run.call_deferred()
func check(v: bool,message: String) -> void:
    checks+=1
    print("[FULL-OK] " if v else "[FULL-FAIL] ",message)
    if not v:failures+=1
func ready_scene(expect_menu: bool = false) -> Node:
    var deadline:=Time.get_ticks_msec()+45000
    while Time.get_ticks_msec()<deadline:
        var scene:=get_tree().current_scene
        if is_instance_valid(scene):
            if expect_menu:
                var menu := scene.get("menu") as MainMenu
                if scene.scene_file_path == "res://scenes/main.tscn" and menu != null and menu.visible and not scene.get("level_ready"):
                    return scene
            elif scene.get("level_ready") == true:
                return scene
        await get_tree().physics_frame
    return null
func _run() -> void:
    GameState.mission=0;GameState.with_buddy=true;GameState.pending_seed=20261019
    GameState.auto_start=false
    check(Missions.builder(0).resource_path.ends_with("/level_builder.gd"),"legacy geometry remains explicitly available")
    check(Missions.runtime_builder(0)==B,"formal villa chooses furnished runtime")
    for i in [1,2,3]:check(Missions.runtime_builder(i)==Missions.builder(i),"other mission builder unchanged: "+str(i))
    for op in 4:
        GameState.op=op;GameState.auto_start=false
        check(get_tree().change_scene_to_file("res://scenes/main.tscn")==OK,"formal scene load op "+str(op))
        var scene: Node=await ready_scene()
        check(scene!=null,"full build/nav/spawn ready op "+str(op))
        if scene==null:break
        var s: Dictionary=scene.get_meta("villa_mission")
        check(s.definition.rooms.size()==37 and s.doors.size()==30,"same complete first-round geometry")
        var floors: Dictionary={}
        for enemy in get_tree().get_nodes_in_group("enemies"):
            floors[snappedf(enemy.position.y,1.0)]=true
        check(floors.size()==3,"enemy placements span B1/1F/2F")
        check(scene.hostage_count==2 and scene.evidence_count==3,"two hostages and three floor evidence objects")
        var r: Dictionary=scene.director.row
        var preparation: Dictionary=preload("res://scripts/flow/training_briefing.gd").describe(0,op,GameState.diff_name(),GameState.variant_name(),GameState.bound_key_text("interact"))
        check(preparation.row.brief_head==r.brief_head,"preparation objective equals actual production director")
        check(preparation.row.rule==r.rule,"preparation completion rule equals actual production director")
        check(r.exfil.center==B.point(scene,"service.front"),"exfil uses current source anchor")
        check(r.hold.center==B.point(scene,"probe.living"),"hold uses current source anchor")
        check(r.charge.center==B.point(scene,"m1.lounge"),"charge uses current source anchor")
        # Newly authored evidence must have physical support, no phantom old slice desk.
        for ev in get_tree().get_nodes_in_group("evidence"):
            var q:=PhysicsRayQueryParameters3D.create(ev.global_position,ev.global_position-Vector3.UP*.2,1)
            var hit: Dictionary=scene.get_world_3d().direct_space_state.intersect_ray(q)
            check(not hit.is_empty(),"evidence supported: "+ev.label)
        scene._start_run()
        check(scene.mode==scene.Mode.RUNNING and scene.player!=null,"formal start enters real game")
        var buddy:=get_tree().get_first_node_in_group("buddies") as Buddy
        check(buddy!=null and not buddy.is_dead,"production Buddy enabled")
        check(scene.player.position.distance_to(B.get_player_entry_for(scene))<.1,"correct current player entry")
        check(not scene.director.is_complete(),"fresh mission not prematurely complete")
        if op==O.SWEEP:
            check(scene.director.takes_over_clear_rule(),"full sweep routes through the director rule")
        for frame in 120:await get_tree().physics_frame
        check(not scene.player.is_dead and scene.player.global_position.y>-.1,"entry remains supported and safe during active AI")
        if op==O.RAID:check(scene.director._charge!=null,"real charge spawned")
        if op==O.HOLD:check(scene.director.rein_ref()!=null,"real reinforcement director starts")
        # Pause uses actual main input path; resume is real PauseMenu signal.
        var event:=InputEventAction.new();event.action="pause";event.pressed=true
        # Main listens ui_cancel via InputEventKey, use the action registered in project.
        event.action="pause"
        scene._unhandled_input(event)
        if not get_tree().paused:
            event.action="ui_cancel";scene._unhandled_input(event)
        check(get_tree().paused,"formal pause works")
        scene.pause_menu.resume_requested.emit()
        check(not get_tree().paused and scene.mode==scene.Mode.RUNNING,"formal resume works")
        AudioManager.stop_all()
    print("[FULL-MISSION-DONE] checks=%d failures=%d"%[checks,failures])
    if get_tree().current_scene!=null:get_tree().current_scene.queue_free()
    for frame in 3:await get_tree().process_frame
    check(get_tree().get_nodes_in_group("enemies").is_empty() and get_tree().get_nodes_in_group("buddies").is_empty(),"full scene teardown frees actors")
    print("[FULL-MISSION-FINAL] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
