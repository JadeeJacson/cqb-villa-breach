extends "res://tests/villa_m1/verify_villa_full.gd"
## NEXT GATE: actual whole-M1 assets + production Player/Buddy/Door.
## Navigation waypoints are checked against physical supports before input-driven walking.
const Basement = preload("res://scripts/world/villa_basement_builder.gd")

func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[B1-PRODUCTION-COVERAGE] ", JSON.stringify({"player": executed.size(), "buddy": ai_executed.size()}))
    print("[B1-PRODUCTION] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)

func _run() -> void:
    var sample: Dictionary = Basement.create(self)
    _ok(sample.ok,"whole villa + B1 imports and constructs")
    if not sample.ok:
        print("[B1-BUILD-ERROR] ",sample.error)
        _finish()
        return
    var def: RefCounted = sample.definition
    for _sync in 3:
        await get_tree().physics_frame
    var space := get_world_3d().direct_space_state
    for row in sample.b1_spec.doors:
        var portal: Dictionary = def.portals[row.portal]
        var query := PhysicsRayQueryParameters3D.create(Definition.vec3(portal.start)+Vector3.UP,
            Definition.vec3(portal.end)+Vector3.UP,4)
        var hit: Dictionary = space.intersect_ray(query)
        _ok(not hit.is_empty() and hit.collider==sample.doors[row.portal]._body,"production closed leaf blocks " + row.portal)
    for ident in sample.doors:
        sample.doors[ident].swing_open(sample.root.to_global(Definition.vec3(def.portals[ident].start)))
    for _animation in 30:
        await get_tree().physics_frame
    for ident in sample.doors:
        _ok(sample.doors[ident].open_frac>.99,"production door open " + ident)
    var nav: Dictionary = await Basement.bake(sample.root)
    _ok(nav.ready,"whole-M1+B1 nav query ready")
    if not nav.ready:
        print(nav)
        sample.root.free()
        Effects.level_root=null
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
    for ident in def.anchors:
        _ok(_standing(Definition.vec3(def.anchors[ident].position))=="clear","capsule supported at " + ident)
    var map: RID = get_world_3d().navigation_map
    var route_filter := OS.get_environment("B1_PRODUCTION_ROUTE_FILTER")
    var expected_directions := 0
    for route in def.data.routes:
        if not route_filter.is_empty() and not String(route.id).contains(route_filter):
            continue
        for reverse in [false,true]:
            expected_directions+=1
            var origin := Definition.vec3(def.anchors[route.to if reverse else route.from].position)
            var goal := Definition.vec3(def.anchors[route.from if reverse else route.to].position)
            var goal_room: String = def.anchors[route.from if reverse else route.to].room
            var via: Array = route.get("via",[]).duplicate()
            if reverse:
                via.reverse()
            var stops: Array[Vector3] = [origin]
            for ident in via:
                stops.append(Definition.vec3(def.anchors[ident].position))
            stops.append(goal)
            var path := PackedVector3Array()
            var valid := true
            for index in range(1,stops.size()):
                var segment := NavigationServer3D.map_get_path(map,stops[index-1],stops[index],true)
                valid=valid and segment.size()>=2 and segment[segment.size()-1].distance_to(stops[index])<.3
                path.append_array(segment)
            var ident: String = route.id+(".reverse" if reverse else ".forward")
            _ok(valid,"navigation completes all via segments " + ident)
            if not valid:
                continue
            if origin.y < -3.0 and goal.y < -3.0:
                var stays_below := true
                for point in path:
                    stays_below=stays_below and point.y < -2.65
                _ok(stays_below,"underground route does not detour upstairs " + ident)
            _ok(_undeclared_crossings(def,path).is_empty(),"no undeclared room crossing " + ident)
            walk_frame_limit=maxi(900,int(_length(path)/.055*1.5))
            buddy_frame_limit=walk_frame_limit
            var supported: Dictionary = _physical_waypoints(path)
            _ok(supported.ok,"navigation waypoints have nearby physical support " + ident)
            if not supported.ok:
                print("[B1-UNSUPPORTED-PATH] ",ident," ",supported)
                continue
            var report: Dictionary = await _walk(supported.path,origin,goal)
            if not report.passed:
                print("[B1-FAILED-PATH] ",ident," ",path)
                for index in actor.get_slide_collision_count():
                    var contact := actor.get_slide_collision(index)
                    print("[B1-FAILED-CONTACT] ",contact.get_collider().name," ",contact.get_position()," normal=",contact.get_normal())
            executed.append(ident)
            print("[B1-PRODUCTION-PLAYER] ",ident," ",report)
            _ok(report.passed and report.max_horizontal_step<=.18,"Player walk/no teleport " + ident)
            _ok(def.locate(actor.global_position).get("room_id","")==goal_room,"Player target room " + ident)
            actor.global_position=Vector3(-30,2,30)
            for side in [-1.0,1.0]:
                buddy._avoid_side=side
                var result: Dictionary = await _walk_buddy_stops(buddy,stops)
                var case := ident+(".left" if side<0 else ".right")
                ai_executed.append(case)
                print("[B1-PRODUCTION-BUDDY] ",case," ",result)
                _ok(result.passed and result.motor_recoveries==0 and result.max_step<=.18,"Buddy continuous walk/no recovery " + case)
            buddy.global_position=Vector3(-30,2,-30)
    _ok(expected_directions>0,"route filter selected at least one route")
    _ok(executed.size()==expected_directions,"all selected Player directions executed")
    _ok(ai_executed.size()==expected_directions*2,"both Buddy avoidance sides executed")
    buddy.free()
    actor.free()
    sample.root.free()
    Effects.level_root=null
    await get_tree().process_frame
    _finish()

func _walk_buddy_stops(buddy: Buddy, stops: Array[Vector3]) -> Dictionary:
    buddy.set_physics_process(false)
    buddy.global_position=stops[0]+Vector3.UP*.03  # Initial setup only.
    buddy.velocity=Vector3.ZERO
    var previous := buddy.global_position
    var max_step := 0.0
    var recoveries_before := buddy.unstuck_runs
    var frames := 0
    var passed := true
    var deadline := Time.get_ticks_msec()+60000
    for index in range(1,stops.size()):
        buddy._nav.target_position=stops[index]
        # Physics remains active between via points: no per-segment repositioning.
        for _sync in 3:
            await get_tree().physics_frame
            var step := buddy.global_position-previous
            max_step=maxf(max_step,Vector2(step.x,step.z).length())
            previous=buddy.global_position
        buddy.set_physics_process(true)
        var arrived := false
        while frames<buddy_frame_limit and Time.get_ticks_msec()<deadline:
            var gap := buddy.global_position-stops[index]
            if Vector2(gap.x,gap.z).length()<=buddy._nav.target_desired_distance+.02 and absf(gap.y)<.18:
                arrived=true
                break
            await get_tree().physics_frame
            frames+=1
            var step := buddy.global_position-previous
            max_step=maxf(max_step,Vector2(step.x,step.z).length())
            previous=buddy.global_position
        passed=passed and arrived
        if not arrived:
            break
    buddy.set_physics_process(false)
    buddy.velocity=Vector3.ZERO
    return {"passed":passed,"frames":frames,"max_step":max_step,"motor_recoveries":buddy.unstuck_runs-recoveries_before,"position":buddy.global_position}

## Recast mesh vertices are voxel-space, not exact physical feet heights. At the
## lower stair landing a diagonal polygon yields a vertex .261 m above the flat
## floor: a .26 m y-arrival test otherwise loops at a reached XZ waypoint forever.
## Keep every XZ waypoint, require nearby walkable world collision, and project Y
## only. Do not expand arrival tolerances, bypass endpoints or move the actor.
func _physical_waypoints(path: PackedVector3Array) -> Dictionary:
    var result := PackedVector3Array()
    var max_offset := 0.0
    var space := get_world_3d().direct_space_state
    for point in path:
        var query := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.20,point-Vector3.UP*.40,1)
        var support := space.intersect_ray(query)
        if support.is_empty() or support.normal.y < .7:
            return {"ok":false,"point":point,"reason":"no_walkable_physical_support"}
        var height: float = support.position.y
        max_offset=maxf(max_offset,absf(height-point.y))
        result.append(Vector3(point.x,height,point.z))
    return {"ok":true,"path":result,"max_y_offset":max_offset}
