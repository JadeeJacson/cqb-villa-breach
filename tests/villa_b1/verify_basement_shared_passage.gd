extends "res://tests/villa_b1/verify_basement_production.gd"
## Baseline diagnostic: real Player and Buddy moving at the same time.
## Existing layer/mask policy is preserved; endpoints alone cannot prove success.
var player_done := false
var buddy_done := false
var player_result: Dictionary = {}
var buddy_result: Dictionary = {}
var pair_cases := 0

func _player_task(path: PackedVector3Array, origin: Vector3, goal: Vector3) -> void:
    player_result=await _walk(path,origin,goal)
    player_done=true

func _buddy_task(buddy: Buddy, stops: Array[Vector3]) -> void:
    buddy_result=await _walk_buddy_stops(buddy,stops)
    buddy_done=true

## Distance between the two vertical capsule axis segments minus summed radii.
## Includes Y, so different floors/stair heights do not produce false overlap.
func _capsule_gap(buddy: Buddy) -> float:
    var a := actor.global_position
    var b := buddy.global_position
    var vertical_gap := maxf(0.0,maxf(a.y+.34-(b.y+1.43),b.y+.32-(a.y+1.46)))
    var horizontal := Vector2(a.x-b.x,a.z-b.z).length()
    return sqrt(horizontal*horizontal+vertical_gap*vertical_gap)-.66

func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[B1-SHARED-PASSAGE] cases=%d checks=%d failed=%d" % [pair_cases,checks,failures])
    get_tree().quit(mini(failures,125))

func _run() -> void:
    var sample: Dictionary = Basement.create(self)
    _ok(sample.ok,"shared-passage whole villa builds")
    if not sample.ok:
        _finish()
        return
    var def: RefCounted = sample.definition
    for ident in sample.doors:
        sample.doors[ident].swing_open(Definition.vec3(def.portals[ident].start))
    for index in 30:
        await get_tree().physics_frame
    var nav: Dictionary = await Basement.bake(sample.root)
    _ok(nav.ready,"shared-passage navigation ready")
    if not nav.ready:
        sample.root.free()
        _finish()
        return
    actor=Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    var buddy := MovingBuddy.new()
    add_child(buddy)
    buddy.set_physics_process(false)
    buddy.set_process(false)
    buddy._player=actor
    var map: RID = get_world_3d().navigation_map
    for route in sample.b1_spec.routes:
        var stops: Array[Vector3] = [Definition.vec3(def.anchors[route.from].position)]
        for ident in route.get("via",[]):
            stops.append(Definition.vec3(def.anchors[ident].position))
        stops.append(Definition.vec3(def.anchors[route.to].position))
        var path := PackedVector3Array()
        for index in range(1,stops.size()):
            path.append_array(NavigationServer3D.map_get_path(map,stops[index-1],stops[index],true))
        var physical := _physical_waypoints(path)
        _ok(physical.ok,"shared-passage physical supports " + route.id)
        if not physical.ok:
            continue
        for side in [-1.0,1.0]:
            pair_cases+=1
            player_done=false
            buddy_done=false
            player_result={}
            buddy_result={}
            buddy._avoid_side=side
            var reverse: Array[Vector3] = stops.duplicate()
            reverse.reverse()
            walk_frame_limit=maxi(900,int(_length(path)/.055*1.5))
            buddy_frame_limit=walk_frame_limit
            # Fixture initial setup only; both motors then remain active together.
            _player_task(physical.path,stops[0],stops[stops.size()-1])
            _buddy_task(buddy,reverse)
            var min_gap := 1000.0
            var overlap_frames := 0
            var frames := 0
            var deadline := Time.get_ticks_msec()+65000
            while (not player_done or not buddy_done) and Time.get_ticks_msec()<deadline:
                await get_tree().physics_frame
                frames+=1
                var gap := _capsule_gap(buddy)
                min_gap=minf(min_gap,gap)
                if gap < -.02:
                    overlap_frames+=1
            var ident: String = route.id+(".left" if side<0 else ".right")
            _ok(player_done and buddy_done and player_result.get("passed",false) and buddy_result.get("passed",false),"both actors reach opposite goals " + ident)
            _ok(player_result.get("max_horizontal_step",1.0)<=.18 and buddy_result.get("max_step",1.0)<=.18 and buddy_result.get("motor_recoveries",1)==0,"both motors have bounded steps and no recovery " + ident)
            _ok(min_gap>=-.02,"no mutual capsule penetration " + ident)
            print("[B1-SHARED-CASE] ",ident," ",{"min_capsule_gap":min_gap,"overlap_frames":overlap_frames,"frames":frames,"player":player_result,"buddy":buddy_result})
            actor.set_physics_process(false)
            buddy.set_physics_process(false)
            actor.global_position=Vector3(-30,2,30)
            buddy.global_position=Vector3(-30,2,-30)
    _ok(pair_cases==sample.b1_spec.routes.size()*2,"all 13 B1 routes with both Buddy yield sides")
    buddy.free()
    actor.free()
    sample.root.free()
    Effects.level_root=null
    await get_tree().process_frame
    _finish()
