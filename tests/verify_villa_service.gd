extends "res://tests/verify_villa_art.gd"
## Inherit existing actual Player input / Buddy motor fixtures, not proxy capsules.
## Scene contains no enemies: route/door tests are NOT AI/mission certification.
const ServiceBuilder = preload("res://scripts/world/villa_service_builder.gd")
var reports: Array = []
var walk_frame_limit := 900

func _fully_inside(point: Vector3, definition, room: String) -> bool:
    for offset in [Vector3.ZERO,Vector3.RIGHT*.34,Vector3.LEFT*.34,Vector3.FORWARD*.34,Vector3.BACK*.34]:
        if definition.locate(point+offset).get("room_id", "") != room:
            return false
    return true

func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    await get_tree().process_frame
    print("[SERVICE-COVERAGE] ", JSON.stringify({"player":executed,"buddy":ai_executed,"reports":reports}))
    print("[VILLA-SERVICE] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)

func _walk(path: PackedVector3Array, origin: Vector3, goal: Vector3) -> Dictionary:
    actor.set_physics_process(false)
    actor.global_position = origin + Vector3.UP * .03  # before movement only
    actor.velocity = Vector3.ZERO
    for _settle in 2:
        await get_tree().physics_frame
    var next := 0
    var frames := 0
    var previous := actor.global_position
    var max_step := 0.0
    var deadline := Time.get_ticks_msec() + 15000
    Input.action_press("move_forward")
    actor.set_physics_process(true)
    while next < path.size() and frames < walk_frame_limit and Time.get_ticks_msec() < deadline:
        var delta := path[next] - actor.global_position
        if Vector2(delta.x,delta.z).length() <= .16 and absf(delta.y) <= .26:
            next += 1
            continue
        actor._yaw = atan2(-delta.x,-delta.z)
        actor.rotation.y = actor._yaw
        await get_tree().physics_frame
        frames += 1
        var step := actor.global_position - previous
        max_step = maxf(max_step,Vector2(step.x,step.z).length())
        previous = actor.global_position
    Input.action_release("move_forward")
    actor.set_physics_process(false)
    actor.velocity = Vector3.ZERO
    var diff := actor.global_position - goal
    return {"passed": not path.is_empty() and next == path.size() and Vector2(diff.x,diff.z).length() < .22 and absf(diff.y) < .18,
        "frames":frames,"max_horizontal_step":max_step,"position":actor.global_position,"endpoint_gap":diff.length(),"points_completed":next,"points":path.size()}

func _run() -> void:
    var source: Dictionary = Builder._json(ServiceBuilder.SOURCE)
    var runtime: Dictionary = Builder._json(ServiceBuilder.SPEC)
    _ok(ServiceBuilder.definition(source,runtime).ok,"merged runtime spatial schema parses")
    var bad: Dictionary = runtime.duplicate(true)
    bad.doors[0].width = .3
    _ok(not ServiceBuilder.definition(source,bad).ok,"undersized visual/physical leaf rejected")
    bad = runtime.duplicate(true)
    bad.doors[1] = bad.doors[0].duplicate(true)
    _ok(not ServiceBuilder.definition(source,bad).ok,"duplicate portal leaf rejected")
    bad = runtime.duplicate(true)
    bad.authoring_sha256 = "wrong"
    _ok(not ServiceBuilder.definition(source,bad).ok,"drifted authoring spec rejected before construction")
    var sample: Dictionary = ServiceBuilder.create(self)
    _ok(sample.ok,"all real service glTF imports and shared PBR construct")
    if not sample.ok:
        print("[SERVICE-BUILD-ERROR] ",sample.error)
        _finish()
        return
    _ok(sample.service_stats.mesh_instances == 69,"69 actual imported service meshes")
    _ok(sample.service_stats.triangles == 28656,"actual service triangles match exported manifest")
    _ok(sample.service_stats.matched_architecture == source.geometry.size(),"every service shell/floor imported bounds matches authored metre/Y-up geometry")
    _ok(sample.doors.size() == 8,"published door plus seven real service doors")
    _ok(sample.visual.find_child("shell__DiningNorth",true,false) == null and sample.visual.find_child("shell__EntrySouth",true,false) == null,"uncut old visible walls removed")
    _ok(sample.nav_region.get_node_or_null("DiningNorth_Collision") == null and sample.nav_region.get_node_or_null("EntrySouth_Collision") == null,"uncut old static walls removed from bake source")
    _ok(sample.visual.get_node_or_null("entry_front_leaf") == null,"old decorative front leaf removed")
    var pbr: StandardMaterial3D = sample.materials.shared.VS_Counter
    _ok(pbr.albedo_texture != null and pbr.normal_texture != null and pbr.roughness_texture != null and sample.binding_counts.VS_Counter > 0,"service counter uses shared actual stone PBR, not glTF flat placeholder")
    print("[SERVICE-STATS] ",JSON.stringify({"service":sample.service_stats,"combined":sample.stats}))
    for _sync in 3:
        await get_tree().physics_frame
    var space := get_world_3d().direct_space_state
    for row in runtime.portals:
        var door: Door = sample.doors[row.id]
        var from: Vector3 = Definition.vec3(row.start)
        var to: Vector3 = Definition.vec3(row.end)
        var query := PhysicsRayQueryParameters3D.create(from+Vector3.UP,to+Vector3.UP,4)
        var hit: Dictionary = space.intersect_ray(query)
        _ok(not hit.is_empty() and hit.collider == door._body,"closed leaf physically blocks its actual portal: " + row.id)
        _ok(door._body.get_meta("door") == door and door._body.get_meta("pen_mat") == "wood_door","door gameplay identity and ballistics preserved: " + row.id)
        door.swing_open(from)
        for _animation in 30:
            await get_tree().physics_frame
        _ok(door.open_frac > .99 and space.intersect_ray(query).is_empty(),"production animated leaf really opens: " + row.id)
    sample.door.restore_to(sample.door.global_position,Door.FULL_ANGLE,1)
    _configure_sample(sample)
    var ready: Dictionary = await ServiceBuilder.bake(sample.root)
    _ok(ready.ready,"combined static source baked and navigation server query-ready")
    print("[SERVICE-NAV] ",ready)
    if not ready.ready:
        _finish()
        return
    actor = Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    var buddy := MovingBuddy.new()
    add_child(buddy)
    buddy.set_physics_process(false)
    buddy.set_process(false)
    buddy._player = actor  # production physics precondition, not an optional mock
    for row in runtime.anchors:
        _ok(_standing(Definition.vec3(row.position)) == "clear","true capsule + supported floor at " + row.id)
    # Real input-driven counterexamples, not only a ray. Lock only during fixture;
    # restore the same production leaf before route tests. No collision masks changed.
    walk_frame_limit = 180
    for key in ["front", "rear", "side"]:
        var portal: Dictionary = sample.definition.portals["service."+key]
        var door: Door = sample.doors[portal.id]
        door.restore_to(door.global_position,0,1)
        door.locked = true
        await get_tree().physics_frame
        var from: Vector3 = Definition.vec3(portal.start)
        var to: Vector3 = Definition.vec3(portal.end)
        var blocked: Dictionary = await _walk(PackedVector3Array([from,to]),from,to)
        _ok(not blocked.passed and actor.global_position.distance_to(to) > .7,"actual locked entrance stops input-driven Player: "+key)
        reports.append({"id":"negative.locked."+key,"actor":"Player","result":blocked})
        actor.global_position = Vector3(-20,2,20)
        door.locked = false
        door.swing_open(from)
        for _open in 30:
            await get_tree().physics_frame
    walk_frame_limit = 900
    var map: RID = get_world_3d().navigation_map
    for route in runtime.routes:
        for reverse in [false,true]:
            var origin: Vector3 = Definition.vec3(sample.definition.anchors[route.to if reverse else route.from].position)
            var goal: Vector3 = Definition.vec3(sample.definition.anchors[route.from if reverse else route.to].position)
            var goal_room: String = sample.definition.anchors[route.from if reverse else route.to].room
            var path: PackedVector3Array = NavigationServer3D.map_get_path(map,origin,goal,true)
            var ident: String = route.id + (".reverse" if reverse else ".forward")
            _ok(path.size() >= 2 and path[path.size()-1].distance_to(goal) < .3,"real path endpoint, not nearest disconnected stub: " + ident)
            var report: Dictionary = await _walk(path,origin,goal)
            reports.append({"id":ident,"actor":"Player","result":report})
            executed.append(ident)
            print("[SERVICE-PLAYER] ",ident," ",report)
            _ok(report.passed,"actual input-driven Player arrives: " + ident)
            _ok(report.max_horizontal_step <= .18,"no hidden horizontal teleport: " + ident)
            _ok(_standing(actor.global_position) == "clear","Player endpoint truly supported and clear: " + ident)
            _ok(sample.definition.locate(actor.global_position).get("room_id","") == goal_room,"Player reached declared target room: " + ident)
            _ok(_fully_inside(actor.global_position,sample.definition,goal_room),"whole Player footprint entered target room: "+ident)
            actor.global_position = Vector3(-20,2,20)  # isolate second motor, AFTER traversal
            for side in [-1.0,1.0]:
                buddy._avoid_side = side
                var ai: Dictionary = await _walk_buddy(buddy,origin,goal)
                var case: String = ident + (".left" if side < 0 else ".right")
                reports.append({"id":case,"actor":"Buddy","result":ai})
                ai_executed.append(case)
                print("[SERVICE-BUDDY] ",case," ",ai)
                _ok(ai.passed,"production Buddy motor arrives: " + case)
                _ok(ai.max_horizontal_step <= .18 and ai.motor_recoveries == 0,"no teleport or unstuck recovery hides failure: " + case)
                _ok(sample.definition.locate(buddy.global_position).get("room_id","") == goal_room,"Buddy arrived in correct room: " + case)
                _ok(_standing(buddy.global_position) == "clear","Buddy endpoint supported and clear: " + case)
                _ok(_fully_inside(buddy.global_position,sample.definition,goal_room),"whole Buddy footprint entered target room: "+case)
    buddy.free()
    actor.free()
    sample.root.free()
    Effects.level_root = null
    await get_tree().process_frame
    _finish()
