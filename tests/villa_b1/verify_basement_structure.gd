extends Node3D
## Independent STRUCTURAL fixture, not production Player/Buddy or combat acceptance.
## Uses exact B1 geometry core and production LevelDefinition, with explicit capsule
## locomotion and a door-geometry adapter. Full-game integration remains a separate gate.
const Core = preload("res://scripts/world/villa_basement_geometry.gd")
const Def = Core.Definition
var checks := 0
var failures := 0
var actor: CharacterBody3D
var sample: Dictionary
var spec: Dictionary
var definition: RefCounted

func ok(condition: bool, message: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        print("[B1-FAIL] ", message)

func json(path: String) -> Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(path))

# Explicit test adapter reproduces the production panel dimensions/layer, not its
# interactions, animation, audio, AI commands or protection rules.
func fixture_door(parent: Node3D, row: Dictionary) -> Node3D:
    var door := Node3D.new()
    door.name = row.portal.replace(".", "_")
    parent.add_child(door)
    door.position = Def.vec3(row.hinge)
    door.rotation.y = deg_to_rad(row.yaw_degrees)
    door.set_meta("closed_yaw", door.rotation.y)
    door.set_meta("open_sign", row.open_sign)
    var body := StaticBody3D.new()
    body.collision_layer = 4
    body.collision_mask = 0
    door.add_child(body)
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(row.width, row.panel_height, .06)
    collider.shape = shape
    collider.position = Vector3(row.width*.5, row.panel_gap+row.panel_height*.5, 0)
    body.add_child(collider)
    return door

func _ready() -> void:
    _run.call_deferred()

func finish() -> void:
    print("[B1-STRUCTURE] checks=%d failed=%d" % [checks, failures])
    get_tree().quit(failures)

func _run() -> void:
    spec = Core.read()
    var living: Dictionary = json("res://data/levels/villa_living_wing.json")
    var service: Dictionary = json("res://data/levels/villa_service_runtime.json")
    var full: Dictionary = json("res://data/levels/villa_full_m1.json")
    var combined := living.duplicate(true)
    for key in ["rooms", "portals", "anchors", "routes"]:
        combined[key].append_array(service[key])
        combined[key].append_array(full[key])
    var baseline: Dictionary = Def.parse(combined)
    ok(baseline.ok, "baseline topology parses")
    if not baseline.ok:
        print(baseline.errors)
        finish()
        return
    var parsed: Dictionary = Core.merge_definition(baseline.definition, spec)
    ok(parsed.ok, "B1 + whole-M1 topology parses")
    if not parsed.ok:
        print(parsed.errors)
        finish()
        return
    definition = parsed.definition
    ok(spec.base_sha256 == FileAccess.get_sha256("res://data/levels/villa_full_m1.json"), "base hash pinned")
    ok(Core.validate_geometry(spec).is_empty(), "valid structural spec")
    var bad := spec.duplicate(true)
    bad.geometry[0].size[0] = -1
    ok(not Core.validate_geometry(bad).is_empty(), "negative box rejected")
    bad = spec.duplicate(true)
    bad.doors.pop_back()
    ok(not Core.validate_geometry(bad).is_empty(), "missing leaf rejected")
    bad = spec.duplicate(true)
    bad.stairs[0].end[0] = bad.stairs[0].start[0]
    ok(not Core.validate_geometry(bad).is_empty(), "vertical stair rejected")
    bad = spec.duplicate(true)
    bad.anchor_updates[0].expected = [99, 0, 99]
    ok(not Core.merge_definition(baseline.definition, bad).ok, "anchor drift rejected")
    bad = spec.duplicate(true)
    bad.portals[0].end = [99, -3.2, 99]
    ok(not Core.merge_definition(baseline.definition, bad).ok, "portal outside room rejected")
    var root := Node3D.new()
    add_child(root)
    var nav := NavigationRegion3D.new()
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.cell_size = .125
    mesh.cell_height = .125
    mesh.agent_radius = .375
    mesh.agent_height = 1.875
    mesh.agent_max_climb = .25
    mesh.agent_max_slope = 45
    NavigationServer3D.region_set_use_async_iterations(nav.get_rid(), false)
    nav.navigation_mesh = mesh
    root.add_child(nav)
    var map := get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map, .125)
    NavigationServer3D.map_set_cell_height(map, .125)
    var visual := Node3D.new()
    root.add_child(visual)
    var palette := {}
    for name in ["VL_Plaster", "VL_Stone", "VL_FloorOak", "VL_Walnut"]:
        palette[name] = StandardMaterial3D.new()
    sample = {"root":root,"nav_region":nav,"visual":visual,"m1_visual":visual,"materials":{"shared":palette},"doors":{},"lights":[]}
    # Only M1-generated boxes: not the imported living/service assets. This fixture
    # therefore cannot claim unchanged upper routes or full production integration.
    for row in full.geometry:
        Core.box(nav, visual, row, palette)
        visual.get_node("b1__" + row.id).name = "m1__" + row.id
    bad = spec.duplicate(true)
    bad.replacements[0].expected.size[0] += 1.0
    ok(not Core.apply(sample, bad, fixture_door).ok, "changed physical floor refuses patch")
    ok(nav.has_node("Floor_west_study_Collision"), "refusal preserves baseline floor")
    var result: Dictionary = Core.apply(sample, spec, fixture_door)
    ok(result.ok, "B1 exact geometry applies")
    if not result.ok:
        print(result)
        finish()
        return
    for _i in 3:
        await get_tree().physics_frame
    var space := get_world_3d().direct_space_state
    for row in spec.doors:
        var portal: Dictionary = definition.portals[row.portal]
        var a := Def.vec3(portal.start) + Vector3.UP
        var b := Def.vec3(portal.end) + Vector3.UP
        var query := PhysicsRayQueryParameters3D.create(a,b,4)
        ok(not space.intersect_ray(query).is_empty(), "closed panel blocks " + row.portal)
        var door: Node3D = sample.doors[row.portal]
        door.rotation.y += deg_to_rad(100) * float(row.open_sign)
        for _i in 2:
            await get_tree().physics_frame
        ok(space.intersect_ray(query).is_empty(), "open panel clears " + row.portal)
    # Actual standing capsule and floor, not point-only anchors.
    for row in spec.anchors:
        var foot := Def.vec3(row.position)
        var shape := CapsuleShape3D.new()
        shape.radius = .34
        shape.height = 1.8
        var q := PhysicsShapeQueryParameters3D.new()
        q.shape = shape
        q.transform = Transform3D(Basis(),foot+Vector3.UP*.92)
        q.collision_mask = 1|4
        ok(space.intersect_shape(q).is_empty(), "standing capsule " + row.id)
        var ground := PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.15,foot-Vector3.UP*.25,1)
        ok(not space.intersect_ray(ground).is_empty(), "anchor supported " + row.id)
    NavigationServer3D.map_force_update(map)
    var completion := {"done": false}
    nav.bake_finished.connect(func() -> void: completion.done = true, CONNECT_ONE_SHOT)
    nav.bake_navigation_mesh(true)
    var began := Time.get_ticks_msec()
    var forced := false
    var query_ready := false
    while Time.get_ticks_msec()-began < 10000:
        if completion.done:
            if not forced:
                NavigationServer3D.map_force_update(map)
                forced = true
            if NavigationServer3D.region_get_iteration_id(nav.get_rid()) > 0:
                var vertices := nav.navigation_mesh.get_vertices()
                var poly := nav.navigation_mesh.get_polygon(0)
                var point := Vector3.ZERO
                for index in poly:
                    point += vertices[index]
                point /= float(poly.size())
                if NavigationServer3D.map_get_closest_point_owner(map,point) == nav.get_rid():
                    query_ready = true
                    break
        await get_tree().physics_frame
    ok(query_ready,"navigation query owner ready (not only polygon count)")
    var polygons := nav.navigation_mesh.get_polygon_count()
    print("[B1-NAV] polygons=",polygons," map_iteration=",NavigationServer3D.map_get_iteration_id(map)," active=",NavigationServer3D.map_is_active(map))
    ok(polygons>0,"navigation baked")
    actor = CharacterBody3D.new()
    actor.collision_layer = 2
    actor.collision_mask = 1|4
    actor.floor_snap_length = .35
    actor.floor_max_angle = deg_to_rad(45)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = .34
    capsule.height = 1.8
    collision.shape = capsule
    collision.position.y = .9
    actor.add_child(collision)
    add_child(actor)
    var walks := 0
    for route in spec.routes:
        for reverse in [false,true]:
            var a: Dictionary = definition.anchors[route.to if reverse else route.from]
            var b: Dictionary = definition.anchors[route.from if reverse else route.to]
            var origin := Def.vec3(a.position)
            var goal := Def.vec3(b.position)
            var via: Array = route.get("via", []).duplicate()
            if reverse:
                via.reverse()
            var stops: Array[Vector3] = [origin]
            for ident in via:
                stops.append(Def.vec3(definition.anchors[ident].position))
            stops.append(goal)
            var path := PackedVector3Array()
            var complete := true
            for index in range(1, stops.size()):
                var segment := NavigationServer3D.map_get_path(map,stops[index-1],stops[index],true)
                if segment.size()<2 or segment[segment.size()-1].distance_to(stops[index])>.3:
                    complete = false
                path.append_array(segment)
            var ident: String = route.id + (".reverse" if reverse else ".forward")
            var reachable := complete and path.size()>=2 and path[path.size()-1].distance_to(goal)<.3
            ok(reachable,"navigation endpoint " + ident)
            if not reachable:
                print("[B1-NOPATH] ",ident," ",path)
                continue
            if a.room.begins_with("b1.") and b.room.begins_with("b1."):
                var stays_below := true
                for point in path:
                    stays_below = stays_below and point.y < -2.8
                ok(stays_below,"B1 room route does not detour upstairs " + ident)
            if String(route.id).contains("descent"):
                var length := 0.0
                for index in range(1,path.size()):
                    length += path[index-1].distance_to(path[index])
                ok(length<12,"descent uses its own staircase, not the alternate entrance " + ident)
            var supported: Dictionary = _physical_waypoints(path)
            ok(supported.ok,"nearby physical waypoint support " + ident)
            if not supported.ok:
                print("[B1-UNSUPPORTED-PATH] ",ident," ",supported)
                continue
            var walk: Dictionary = await walk_path(supported.path,origin,goal)
            print("[B1-CAPSULE] ",ident," ",walk)
            ok(walk.passed,"capsule reaches " + ident)
            ok(walk.max_step<.18,"no movement teleport " + ident)
            ok(definition.locate(actor.position).get("room_id","")==b.room,"target room " + ident)
            walks+=1
    print("[B1-COVERAGE] route_directions=",walks," expected=",spec.routes.size()*2)
    ok(walks==spec.routes.size()*2,"all route directions exercised")
    actor.free()
    root.free()
    await get_tree().process_frame
    finish()

func walk_path(path: PackedVector3Array, origin: Vector3, goal: Vector3) -> Dictionary:
    actor.position = origin+Vector3.UP*.03  # Fixture setup only; never during movement.
    actor.velocity = Vector3.ZERO
    for _i in 3:
        await get_tree().physics_frame
    var next := 0
    var frames := 0
    var max_step := 0.0
    var deadline := Time.get_ticks_msec()+15000
    while next<path.size() and frames<2400 and Time.get_ticks_msec()<deadline:
        var delta := path[next]-actor.position
        if Vector2(delta.x,delta.z).length()<.16 and absf(delta.y)<.28:
            next+=1
            continue
        var horizontal := Vector3(delta.x,0,delta.z).normalized()*3.0
        actor.velocity.x = horizontal.x
        actor.velocity.z = horizontal.z
        actor.velocity.y = -1.0 if actor.is_on_floor() else maxf(actor.velocity.y-9.8/60.0,-20)
        var previous := actor.position
        actor.move_and_slide()
        max_step=maxf(max_step,Vector2(actor.position.x-previous.x,actor.position.z-previous.z).length())
        await get_tree().physics_frame
        frames+=1
    var gap := actor.position-goal
    return {"passed":next==path.size() and Vector2(gap.x,gap.z).length()<.25 and absf(gap.y)<.2,
        "frames":frames,"max_step":max_step,"position":actor.position,"gap":gap.length()}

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
