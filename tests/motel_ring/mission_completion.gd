extends Node3D
## Actual objective/director -> GameManager -> result pipeline, scripted actions.
## Actors are frozen to isolate rules. This is NOT a complete combat playthrough.
const Mission=preload("res://scenes/dev/motel_ring_mission.tscn")
const B=preload("res://scripts/motel_ring/mission_builder.gd")
var checks:Array=[]
var received:Dictionary={}
func check(label:String,ok:bool,details:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":details});print("[MOTEL-COMPLETION] ",label,": ",ok," ",details)
func _ready()->void:
    GameState.fullscreen=false;GameState.with_buddy=true
    EventBus.run_finished.connect(func(r):received=r.duplicate(true))
    for operation in [0,1,2,3,3]:
        received={};GameState.op=operation;GameState.pending_seed=20261023
        var mission:=Mission.instantiate();add_child(mission)
        var start:=Time.get_ticks_msec()
        while not mission.level_ready and Time.get_ticks_msec()-start<60000:await get_tree().process_frame
        var prefix:="op"+str(operation)+("_detonation" if checks.size()>30 and operation==3 else "")
        check(prefix+"_ready",mission.level_ready)
        if not mission.level_ready:mission.queue_free();await get_tree().process_frame;continue
        for group in ["enemies","hostages","buddies","player"]:
            for a in get_tree().get_nodes_in_group(group):a.set_physics_process(false)
        mission.director.set_process(false);mission.gm.set_process(false)
        var gm:GameManager=mission.gm;var d:Node=mission.director
        if d._rein!=null:d._rein.stop()
        if d._charge!=null:d._charge.set_physics_process(false)
        var cfg:Dictionary=B.state(mission).spec.operations[operation]
        check(prefix+"_own_par",gm.active_par()==cfg.par,gm.active_par())
        var plan:Dictionary=B.initial_plan_for(mission,GameState.diff_cfg())
        check(prefix+"_role_counts",get_tree().get_nodes_in_group("enemies").size()==int(plan.enemies) and int(plan.marksmen)+int(plan.rush)<=int(plan.enemies),plan)
        var before:Dictionary={"career":GameState.career.duplicate(true),"records":GameState.records.duplicate(true),"best":GameState.best_scores.duplicate(true)}
        var bytes:=FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH)
        var detonate:bool=operation==3 and checks.filter(func(x):return x.name=="op3_result_won").size()>0
        if operation==0:
            for e in get_tree().get_nodes_in_group("enemies"):e.take_damage(1000.0,false,mission.player.position,mission.player,"chest")
            check("sweep_not_without_evidence",not d.is_complete())
            for ev in get_tree().get_nodes_in_group("evidence"):ev.take()
            check("sweep_not_without_extraction",not d.is_complete())
            mission.player.position=B.point(mission,B.state(mission).spec.exit)
            d._process(1.0/60)
        elif operation==1:
            check("rescue_not_when_tied",not d.is_complete())
            for h in get_tree().get_nodes_in_group("hostages"):
                h.rescue()
                check("rescue_ordered_real_civilian_"+str(h.get_instance_id()),h.evacuating)
                # Endpoint fixture only; continuous movement is mission_escort.tscn.
                h.position=h.exfil
                for frame in 300:
                    await get_tree().physics_frame
                    h._physics_process(1.0/60)
                    if h.evacuated:break
            check("rescue_arrival_count",d.evacuated==gm.hostage_total,d.evacuated)
            d._process(1.0/60)
        elif operation==2:
            mission.player.position=B.point(mission,B.state(mission).spec.hold)+Vector3.UP*3.3
            d._process(5.0)
            check("hold_not_through_floor",d.held==0.0)
            mission.player.position=B.point(mission,B.state(mission).spec.hold)
            for i in 5401:d._process(1.0/60)
            check("hold_full_90_seconds",d.held>=90.0,d.held)
        elif detonate:
            d._charge._detonate()
        else:
            var charge:Node=d._charge
            mission.player.position=charge.position+Vector3(0, -.13,1.0)
            mission.player.cam.look_at(charge.global_position+Vector3.UP*.15,Vector3.UP)
            Input.action_press("interact")
            for i in 185:charge._physics_process(1.0/60)
            Input.action_release("interact")
            check("raid_real_aim_hold_defused",d.defused and charge.phase==2,{"phase":charge.phase,"aimed":charge.aimed})
            check("raid_needs_evidence_after_defuse",not d.is_complete())
            for ev in get_tree().get_nodes_in_group("evidence"):ev.take()
            d._process(1.0/60)
        start=Time.get_ticks_msec()
        while received.is_empty() and Time.get_ticks_msec()-start<10000:await get_tree().process_frame
        var expect_win:bool=not detonate
        check(prefix+"_result_"+("detonated" if detonate else "won"),not received.is_empty() and bool(received.get("won",false))==expect_win and (not detonate or received.get("reason")=="charge_detonated"),received.get("reason","no result"))
        check(prefix+"_custom_debrief",received.get("scenario","").begins_with("夜栖旅馆") and received.get("debrief_text","")==d.debrief(received),received.get("debrief_text"))
        check(prefix+"_no_progress_writes",before.career==GameState.career and before.records==GameState.records and before.best==GameState.best_scores and bytes==FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH))
        check(prefix+"_results_visible",mission.results._root.visible)
        remove_child(mission);mission.free()
        for i in 4:await get_tree().physics_frame
    # Explicitly wait for audio-thread retirement, not an arbitrary frame count.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-completion.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"real objective/director/result pipeline with scripted actions and frozen enemies; separate escort motor gate, not full combat","checks":checks,"failures":failures},"  "))
    print("[MOTEL-COMPLETION-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    for c in get_children():c.queue_free()
    for i in 4:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
