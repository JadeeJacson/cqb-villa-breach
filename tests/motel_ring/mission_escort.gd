extends Node3D
## Deterministic scripted escort operator: real Player input, civilian motor and doors.
## No enemy fire; resets only between authored routes. Not a human combat playthrough.
const Builder=preload("res://scripts/motel_ring/mission_builder.gd")
var checks:Array=[]
var player:Player
var leader:NavigationAgent3D
var evacuated_events:=0
func check(label:String,ok:bool,details:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":details})
    print("[MOTEL-ESCORT] ",label,": ",ok," ",details)
func _ready()->void:
    GameState.mission=2
    Engine.time_scale=4;Engine.physics_ticks_per_second=240
    EventBus.hostage_evacuated.connect(func(_h):evacuated_events+=1)
    var built:Dictionary=await Builder.initialize(self)
    check("world_ready",built.ok,built)
    if built.ok:
        player=Player.new();player.position=Builder.get_player_entry_for(self);add_child(player);player.set_physics_process(false)
        leader=NavigationAgent3D.new();leader.radius=.375;leader.height=1.875
        leader.path_height_offset=.1875;leader.path_desired_distance=.15;leader.target_desired_distance=.15;player.add_child(leader)
        var spec:Dictionary=Builder.state(self).spec
        var target:=Builder.point(self,spec.exit)
        var index:=0
        for id in spec.hostages:
            var h:=Builder.make_hostage();h.position=Builder.point(self,id)+Vector3.UP*.03;add_child(h);h.set_physics_process(false)
            h.rescue();h.order_evac(target,1.8)
            # Lead from the actual rescue alcove. Operator has a real body and walks every segment.
            player.position=h.position;player.velocity=Vector3.ZERO
            leader.target_position=target
            for i in 4:await get_tree().physics_frame
            var walked:Dictionary=await escort(h,target)
            check("escort_"+str(id),walked.ok,walked)
            h.queue_free();await get_tree().physics_frame;index+=1
        check("two_actual_arrival_events",evacuated_events==2,evacuated_events)
        # Regression: rescued civilian directly ABOVE the extraction zone must not arrive.
        var above:=Hostage.new();above.position=target+Vector3.UP*3.3;add_child(above);above.set_physics_process(false)
        above.rescue();above.order_evac(target,1.8)
        above._physics_process(1.0/60)
        check("no_cross_floor_arrival",not above.evacuated)
        above.queue_free()
    # Explicitly wait for audio-thread retirement, not an arbitrary frame count.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-escort.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"real civilian long-route escort; scripted Player/input and door operator, no enemy combat; no mid-route teleport","checks":checks,"failures":failures},"  "))
    print("[MOTEL-ESCORT-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    Input.action_release("move_forward")
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
func escort(h:Hostage,target:Vector3)->Dictionary:
    var start:=h.position
    var travelled:=0.0
    var last:=h.position
    var top_y:=h.position.y
    var max_leash:=0.0
    var frames:=0
    var stall:=0
    for i in 7200:
        await get_tree().physics_frame
        frames=i+1
        var ahead:=Vector2(player.position.x-h.position.x,player.position.z-h.position.z).length()
        max_leash=maxf(max_leash,ahead)
        var next:=leader.get_next_path_position()
        var retreat:=Vector3.ZERO
        for door in Builder.state(self).doors.values():
            if door.is_busy and absf(door.position.y-player.position.y)<.6 and door.opening_center().distance_to(player.position+Vector3.UP)<2.0:
                if door._panel_pose_occupied(move_toward(door._a,door._target,door._rate/60.0),player):
                    retreat=player.position-door.opening_center();retreat.y=0
                    break
        var dir:=next-player.position;dir.y=0
        var near_goal:=Vector2(player.position.x-target.x,player.position.z-target.z).length()<1.0 and absf(player.position.y-target.y)<.5
        if retreat.length()>.01:
            dir=retreat
            player._yaw=atan2(-dir.x,-dir.z);player.rotation.y=player._yaw
            Input.action_press("move_forward")
        elif (ahead<3.0 or ahead>7.0) and not near_goal and dir.length()>.04:
            player._yaw=atan2(-dir.x,-dir.z);player.rotation.y=player._yaw
            Input.action_press("move_forward")
            for door in Builder.state(self).doors.values():
                if absf(door.position.y-player.position.y)<.6 and door.opening_center().distance_to(player.position+Vector3.UP)<2.0 and not door.is_open:door.ai_open(player.position)
        else:Input.action_release("move_forward")
        player._physics_process(1.0/60)
        h._physics_process(1.0/60)
        travelled+=h.position.distance_to(last);top_y=maxf(top_y,h.position.y)
        if h.position.distance_to(last)<.001:stall+=1
        else:stall=0
        last=h.position
        if h.evacuated:break
        if stall>1200:
            print("[ESCORT-STALLED] h=",h.position," player=",player.position," next=",next," nav=",h._nav.get_next_path_position() if h._nav!=null else Vector3.INF)
            for actor in [player,h]:
                for k in actor.get_slide_collision_count():
                    var hit:KinematicCollision3D=actor.get_slide_collision(k)
                    print("[ESCORT-CONTACT] ",actor.get_class()," at=",actor.position," hit=",hit.get_collider().get_path()," normal=",hit.get_normal())
            break
    Input.action_release("move_forward")
    return {"ok":h.evacuated,"start":start,"end":h.position,"target":target,"sim_seconds":frames/60.0,"travelled_m":travelled,"max_leash_m":max_leash,"top_y":top_y,"door_pushes":h.door_pushes,"stuck_events":h.stuck_events}
