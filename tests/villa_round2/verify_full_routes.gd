extends "res://tests/verify_villa_service.gd"
## Input-driven Player/Buddy route samples; Player may use normal door controls.
## Blind wrong-leaf counterexamples remain in verify_dynamic_doors.
class TrafficMovingBuddy extends "res://scripts/ai/villa_mission_buddy.gd":
    func _tick_behavior(delta: float) -> void:_move_nav(FOLLOW_SPEED,delta)
class RouteOperator extends "res://tests/villa_round2/play_full_mission.gd":
    func _ready() -> void:pass # only reuse physical look/F/move operations
var route_operator_enabled:=false
const Full=preload("res://scripts/world/villa_exterior_builder.gd")
func _run() -> void:
    route_operator_enabled=true
    var sample: Dictionary=Full.create(self)
    _ok(sample.ok,"full runtime geometry builds")
    if not sample.ok:_finish();return
    var nav: Dictionary=await Full.bake(sample.root)
    _ok(nav.ready,"full furnished navigation is ready")
    if not nav.ready:_finish();return
    if OS.get_environment("ROUND2_DOOR_TRAFFIC")=="1":
        var traffic:=preload("res://scripts/world/villa_door_traffic.gd").new()
        sample.root.add_child(traffic)
    for id in sample.doors:
        var door: Door=sample.doors[id]
        door.locked=false
        if OS.get_environment("ROUND2_DOOR_TRAFFIC")=="1":door.set_meta("ai_open_from",Definition.vec3(sample.definition.portals[id].start))
        if OS.get_environment("ROUND2_DEFAULT_SWING")=="1":door.swing_open()
        else:door.swing_open(Definition.vec3(sample.definition.portals[id].start))
    for frame in 60:await get_tree().physics_frame
    actor=Player.new();add_child(actor);actor.set_physics_process(false);actor.set_process(false)
    var buddy:=TrafficMovingBuddy.new();add_child(buddy)
    buddy.set_physics_process(false);buddy.set_process(false);buddy._player=actor
    walk_frame_limit=3600
    for route in sample.definition.data.routes:
        if not OS.get_environment("ROUND2_ROUTE").is_empty() and route.id!=OS.get_environment("ROUND2_ROUTE"):continue
        for reverse in [false,true]:
            var origin: Vector3=Definition.vec3(sample.definition.anchors[route.to if reverse else route.from].position)
            var goal: Vector3=Definition.vec3(sample.definition.anchors[route.from if reverse else route.to].position)
            var id: String=route.id+ (".reverse" if reverse else ".forward")
            var path: PackedVector3Array=NavigationServer3D.map_get_path(get_world_3d().navigation_map,origin,goal,true)
            _ok(path.size()>=2 and path[path.size()-1].distance_to(goal)<.3,"full route endpoint: "+id)
            buddy.global_position=Vector3(30,0,30) # isolate route sample before traversal
            var result: Dictionary=await _walk(path,origin,goal)
            executed.append(id);reports.append({"id":id,"actor":"Player","result":result})
            print("[FULL-PLAYER] ",id," ",JSON.stringify(result))
            if not result.passed:
                for i in actor.get_slide_collision_count():
                    var hit:=actor.get_slide_collision(i)
                    var c: Object=hit.get_collider()
                    print("[FULL-BLOCKER] ",id," collider=",c," pos=",hit.get_position()," meta=",c.get_meta_list() if c!=null else [])
                print("[FULL-PATH] ",id," ",path)
            _ok(result.passed,"real Player: "+id)
            _ok(result.max_horizontal_step<=.18,"no Player warp: "+id)
            actor.global_position=Vector3(30,0,30) # isolate next fixture; never move a traversing body
            var ai: Dictionary=await _walk_buddy(buddy,origin,goal)
            ai_executed.append(id);reports.append({"id":id,"actor":"Buddy motor","result":ai})
            print("[FULL-BUDDY] ",id," ",JSON.stringify(ai))
            _ok(ai.passed,"real Buddy motor: "+id)
            _ok(ai.max_horizontal_step<=.18,"no Buddy warp: "+id)
    actor.free();buddy.free();sample.root.free()
    _finish()
func _walk(path:PackedVector3Array,origin:Vector3,goal:Vector3) -> Dictionary:
    if not route_operator_enabled:return await super._walk(path,origin,goal)
    actor.set_physics_process(false)
    actor.global_position=origin+Vector3.UP*.03 # fixture setup, before movement
    actor.velocity=Vector3.ZERO
    for settle in 2:await get_tree().physics_frame
    var operator:=RouteOperator.new();operator.actor=actor;operator.scene=self
    operator.previous=actor.global_position;add_child(operator)
    var next:=0;var frames:=0;var max_step:=0.0;var previous:=actor.global_position
    var deadline:=Time.get_ticks_msec()+15000
    var interaction_cooldown:=0
    Input.action_press("move_forward");actor.set_physics_process(true)
    while next<path.size() and frames<walk_frame_limit and Time.get_ticks_msec()<deadline:
        var delta:=path[next]-actor.global_position
        if Vector2(delta.x,delta.z).length()<=.16 and absf(delta.y)<=.26:next+=1;continue
        var leaf_contact:=false
        for index in actor.get_slide_collision_count():
            var hit:Object=actor.get_slide_collision(index).get_collider()
            if hit!=null and hit.has_meta("door"):leaf_contact=true
        if leaf_contact and frames>=interaction_cooldown:
            var before:=operator.frames;operator.previous=actor.global_position
            await operator.clear_door(path[next])
            frames+=operator.frames-before;max_step=maxf(max_step,operator.max_step)
            previous=actor.global_position;interaction_cooldown=frames+12
            Input.action_press("move_forward")
            # A real F/pull/sidestep changes position. Following the old next
            # corner from that displaced point can cut through HallEastB.
            # Query again; never warp, alter collision or skip the final goal.
            path=NavigationServer3D.map_get_path(get_world_3d().navigation_map,actor.global_position,goal,true)
            next=0
            if path.size()<2:break
            continue
        actor._yaw=atan2(-delta.x,-delta.z);actor.rotation.y=actor._yaw
        await get_tree().physics_frame
        frames+=1
        var step:=actor.global_position-previous
        max_step=maxf(max_step,Vector2(step.x,step.z).length());previous=actor.global_position
    Input.action_release("move_forward");Input.action_release("move_back");Input.action_release("interact")
    actor.set_physics_process(false);actor.velocity=Vector3.ZERO
    var diff:=actor.global_position-goal;var actions:=operator.door_actions;operator.queue_free()
    return {"passed":not path.is_empty() and next==path.size() and Vector2(diff.x,diff.z).length()<.22 and absf(diff.y)<.18,
        "frames":frames,"position":actor.global_position,"endpoint_gap":diff.length(),"points_completed":next,"points":path.size(),
        "max_horizontal_step":max_step,"normal_door_actions":actions,"policy":"real movement and F; no collider/door-state rewrite"}

func _walk_buddy(buddy: Buddy, origin: Vector3, goal: Vector3) -> Dictionary:
    buddy.set_physics_process(false)
    buddy.global_position = origin + Vector3.UP * .03
    buddy.velocity = Vector3.ZERO
    buddy._nav.target_position = goal
    for _sync in 3:
        await get_tree().physics_frame
    buddy.set_physics_process(true)
    var began := Time.get_ticks_msec()
    var frames := 0
    var trace: Array = []
    var previous := buddy.global_position
    var max_horizontal_step := 0.0
    var recovery_before := buddy.unstuck_runs
    while Time.get_ticks_msec() - began < 30000 and frames < 3600:
        var delta := buddy.global_position - goal
        if Vector2(delta.x, delta.z).length() <= buddy._nav.target_desired_distance + .02 and absf(delta.y) < .18:
            break
        if frames % 120 == 0:
            trace.append({"frame": frames, "position": buddy.global_position,
                "path_index": buddy._nav.get_current_navigation_path_index(),
                "finished": buddy._nav.is_navigation_finished(),
                "velocity": buddy.velocity, "unstuck_runs": buddy.unstuck_runs})
        await get_tree().physics_frame
        frames += 1
        var step := buddy.global_position - previous
        max_horizontal_step = maxf(max_horizontal_step, Vector2(step.x,step.z).length())
        previous = buddy.global_position
    buddy.set_physics_process(false)
    buddy.velocity = Vector3.ZERO
    var difference := buddy.global_position - goal
    var reached := Vector2(difference.x, difference.z).length() <= buddy._nav.target_desired_distance + .02 and absf(difference.y) < .18
    if not reached:
        print("[VILLA-AI-TRACE] ", {"target": goal, "path": buddy._nav.get_current_navigation_path(), "trace": trace})
    return {"passed": Vector2(difference.x, difference.z).length() <= buddy._nav.target_desired_distance + .02 and absf(difference.y) < .18,
        "frames": frames, "position": buddy.global_position, "endpoint_gap": difference.length(),
        "arrival_policy": "existing Buddy target_desired_distance", "yield_side": buddy._avoid_side, "max_horizontal_step": max_horizontal_step, "motor_recoveries": buddy.unstuck_runs - recovery_before}

func _finish() -> void:
    print("[FULL-ROUTE-COVERAGE] player=%d buddy=%d"%[executed.size(),ai_executed.size()])
    print("[FULL-ROUTES-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
