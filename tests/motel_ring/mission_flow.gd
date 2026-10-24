extends Node3D
## Real main/autoload/UI initialization + director contracts; NOT simulated combat.
const Mission=preload("res://scenes/dev/motel_ring_mission.tscn")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":details})
    print("[MOTEL-FLOW] ",label,": ",ok," ",details)
func _ready()->void:
    GameState.fullscreen=false
    GameState.with_buddy=true
    for operation in 4:
        GameState.op=operation
        GameState.pending_seed=20261023+operation
        var mission:=Mission.instantiate()
        add_child(mission)
        var start:=Time.get_ticks_msec()
        while not mission.level_ready and Time.get_ticks_msec()-start<60000:
            await get_tree().process_frame
        check("op"+str(operation)+"_main_ready",mission.level_ready)
        if not mission.level_ready:mission.queue_free();await get_tree().process_frame;continue
        for group in ["enemies","hostages","buddies","player"]:
            for actor in get_tree().get_nodes_in_group(group):actor.set_physics_process(false)
        mission.director.set_process(false)
        check("op"+str(operation)+"_real_player_buddy_hud",mission.player is Player and get_tree().get_nodes_in_group("buddies").size()==1 and mission.hud.visible)
        var row:Dictionary=mission.director.row
        check("op"+str(operation)+"_not_silently_clamped",mission.director.op==operation and int(row.op)==operation,row.name)
        if operation==2:check("hold_has_timer_and_waves",float(row.hold_seconds)>0 and not row.waves.is_empty(),row.hold_seconds)
        if operation==3:check("raid_has_live_charge",mission.director._charge!=null and float(row.fuse)>0,row.fuse)
        var saved:Dictionary={"career":GameState.career.duplicate(true),"records":GameState.records.duplicate(true),"best_scores":GameState.best_scores.duplicate(true)}
        var config_before:=FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH)
        mission.gm._finish(false)
        check("op"+str(operation)+"_result_shown",mission.results._root.visible)
        check("op"+str(operation)+"_no_progress_write",saved.career==GameState.career and saved.records==GameState.records and saved.best_scores==GameState.best_scores and config_before==FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH),{"career":saved.career==GameState.career,"records":saved.records==GameState.records,"scores":saved.best_scores==GameState.best_scores,"file":config_before==FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH)})
        remove_child(mission);mission.free()
        await get_tree().physics_frame
        await get_tree().physics_frame
        check("op"+str(operation)+"_effects_owner_cleared",Effects.level_root==null)
    # Explicitly wait for audio-thread retirement, not an arbitrary frame count.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-flow.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"real main/actors/UI/director contracts; no combat or escort completion","engine":Engine.get_version_info().string,"checks":checks,"failures":failures},"  "))
    print("[MOTEL-FLOW-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all()
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
