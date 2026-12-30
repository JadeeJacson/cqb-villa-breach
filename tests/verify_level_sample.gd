extends Node3D
## Actual imported geometry + input-driven Player + production Buddy motor.
## Does not certify enemy decision making, art quality, or Windows/4060 performance.
const Builder = preload("res://scripts/world/level_sample_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
const NavContract = preload("res://tests/support/nav_audit_contract.gd")
var checks := 0
var failures := 0
var executed: Array[String] = []
var actor: Player
var ai_executed: Array[String] = []

class MovingBuddy extends Buddy:
    # Isolate route intent, NOT the motor: production physics, agent, avoidance,
    # recovery and door interaction remain active. Not a combat-decision test.
    func _tick_behavior(delta: float) -> void:
        _move_nav(FOLLOW_SPEED, delta)

func _ok(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
    print("  OK   " if condition else "[FAIL] ", label)

func _bad_geometry(source: Dictionary, prefix: String, label: String) -> void:
    _ok(Builder.geometry_error(source).begins_with(prefix), label)

func _standing(feet: Vector3) -> String:
    var space := get_world_3d().direct_space_state
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = actor._capsule_shape
    query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (actor._capsule_shape.height * .5 + .02))
    query.collision_mask = 1 | 4
    query.exclude = [actor.get_rid()]
    if not space.intersect_shape(query, 1).is_empty():
        return "blocked"
    var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * .2, feet - Vector3.UP * .3, 1)
    var floor := space.intersect_ray(ray)
    if floor.is_empty() or floor.normal.y < .7:
        return "no_floor"
    return "clear"

func _walk(path: PackedVector3Array, origin: Vector3, goal: Vector3) -> Dictionary:
    actor.set_physics_process(false)
    actor.global_position = origin + Vector3.UP * .03  # fixture setup only
    actor.velocity = Vector3.ZERO
    for _settle in 2:
        await get_tree().physics_frame
    if path.is_empty():
        return {"passed": false, "frames": 0, "reason": "empty_path"}
    var next := 0
    var frames := 0
    var deadline := Time.get_ticks_msec() + 15000
    Input.action_press("move_forward")
    actor.set_physics_process(true)
    while next < path.size() and frames < 900 and Time.get_ticks_msec() < deadline:
        var delta := path[next] - actor.global_position
        if Vector2(delta.x, delta.z).length() <= .16 and absf(delta.y) <= .26:
            next += 1
            continue
        actor._yaw = atan2(-delta.x, -delta.z)
        actor.rotation.y = actor._yaw
        # Never set position during traversal: the real Player motor owns movement.
        await get_tree().physics_frame
        frames += 1
    Input.action_release("move_forward")
    actor.set_physics_process(false)
    actor.velocity = Vector3.ZERO
    var difference := actor.global_position - goal
    return {"passed": next == path.size() and Vector2(difference.x, difference.z).length() < .22 and absf(difference.y) < .18,
        "frames": frames, "position": actor.global_position, "endpoint_gap": difference.length(), "points_completed": next, "points": path.size()}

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
    while Time.get_ticks_msec() - began < 15000 and frames < 900:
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
    buddy.set_physics_process(false)
    buddy.velocity = Vector3.ZERO
    var difference := buddy.global_position - goal
    var reached := Vector2(difference.x, difference.z).length() <= buddy._nav.target_desired_distance + .02 and absf(difference.y) < .18
    if not reached:
        print("[M0-AI-TRACE] ", {"target": goal, "path": buddy._nav.get_current_navigation_path(), "trace": trace})
    return {"passed": Vector2(difference.x, difference.z).length() <= buddy._nav.target_desired_distance + .02 and absf(difference.y) < .18,
        "frames": frames, "position": buddy.global_position, "endpoint_gap": difference.length(),
        "arrival_policy": "existing Buddy target_desired_distance", "yield_side": buddy._avoid_side, "teleport_during_route": false}

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    var loaded := Definition.read(Builder.SPEC)
    _ok(loaded.ok, "authoring definition loaded")
    if not loaded.ok:
        _finish()
        return
    var base: Dictionary = loaded.definition.data
    _ok(Builder.geometry_error(base).is_empty(), "all authoring geometry supported")
    var d := base.duplicate(true)
    d.geometry.append(d.geometry[0].duplicate(true))
    _bad_geometry(d, "duplicate_geometry_id", "duplicate geometry cannot silently overwrite collider")
    d = base.duplicate(true)
    d.geometry[0].size = [0, .2, 1]
    _bad_geometry(d, "nonpositive_box_size", "zero size rejected")
    d = base.duplicate(true)
    d.geometry[0].center = [true, 0, 0]
    _bad_geometry(d, "invalid_box_vector", "boolean coordinate rejected")
    d = base.duplicate(true)
    d.geometry[0].collision = "make_it_green"
    _bad_geometry(d, "unknown_box_collision", "unknown collision policy rejected")
    d = base.duplicate(true)
    d.geometry[0].type = "magic_room"
    _bad_geometry(d, "unknown_geometry_type", "unsupported shape is not a placeholder pass")
    d = base.duplicate(true)
    d.geometry[28].steps = 0
    _bad_geometry(d, "invalid_stair_count", "empty stair flight rejected")
    d = base.duplicate(true)
    d.geometry[28].end[1] = 10
    _bad_geometry(d, "stair_exceeds_profile", "unwalkable stair slope rejected at authoring boundary")
    d = base.duplicate(true)
    d.dynamic_door.width = 1.5
    _bad_geometry(d, "dynamic_door_does_not_match_portal", "door visual/physical width must match portal")
    d = base.duplicate(true)
    d.erase("lighting")
    _bad_geometry(d, "missing_lighting", "missing lighting is explicit failure")
    d = base.duplicate(true)
    d.lighting[0].range = -1
    _bad_geometry(d, "invalid_light_values", "invalid light range rejected")
    d = base.duplicate(true)
    d.lighting[0].shadow = "true"
    _bad_geometry(d, "invalid_light_fields", "string is not a shadow flag")
    var empty := Node3D.new()
    _ok(not Builder.visual_contract(empty, base).ok, "empty visual scene fails, no procedural fallback")
    empty.free()
    var absent := Builder.create(self, Builder.SPEC, "res://assets/environment/m0/missing_asset.gltf")
    _ok(not absent.ok and absent.error.begins_with("missing_visual_asset"), "missing import fails before constructing placeholder")
    var raw := load(base.visual_asset) as PackedScene
    _ok(raw != null, "actual exported glTF imported as PackedScene")
    if raw == null:
        _finish()
        return
    var visual := raw.instantiate() as Node3D
    visual.scale = Vector3.ONE * .01
    _ok(not Builder.visual_contract(visual, base).ok, "centimetre-scaled imported visual rejected")
    visual.free()
    var sample := Builder.create(self)
    _ok(sample.ok, "actual Blender visual/physics wrapper built")
    if not sample.ok:
        print(sample.error)
        _finish()
        return
    actor = Player.new()
    add_child(actor)
    actor.position = Vector3(0, .03, 4)
    actor.set_physics_process(false)
    _ok(is_equal_approx(actor._capsule_shape.height, base.profile.height), "profile matches instantiated real Player height")
    _ok(is_equal_approx(actor._capsule_shape.radius, base.profile.radius), "profile matches instantiated real Player radius")
    _ok(sample.asset_validation.matched_geometry == base.geometry.size(), "every authored box/stair has measured imported dimensions")
    _ok(sample.root.get_meta("level_definition") == sample.definition, "runtime owns the same spatial definition")
    var markers := 0
    for node in sample.root.get_children():
        if node is Marker3D and node.has_meta("anchor_id"):
            markers += 1
    _ok(markers == base.anchors.size(), "all semantic anchors instantiated")
    _ok(Vector2(sample.door.opening_center().x, sample.door.opening_center().z).distance_to(Vector2(2, 4)) < .001,
        "dynamic door matches authored opening")
    var ready: Dictionary = await Builder.bake(sample.root)
    _ok(ready.ready, "bake plus actual server ownership ready within budget")
    if not ready.ready:
        print(ready)
        _finish()
        return
    _ok(sample.nav_region.navigation_mesh.agent_height >= actor._capsule_shape.height, "navigation uses full standing height")
    _ok(sample.nav_region.navigation_mesh.agent_radius >= actor._capsule_shape.radius, "navigation includes real body radius")
    _ok(_standing(Vector3(0, 0, 4)) == "clear", "supported room position fits real standing capsule")
    _ok(_standing(Vector3(3.3, 0, 4)) == "clear", "corridor position fits")
    _ok(_standing(Definition.vec3(sample.definition.anchors["probe.upper"].position)) == "clear", "upper landing fits, no hidden head collision")
    _ok(_standing(Vector3(30, 0, 30)) == "no_floor", "empty air is not valid standing point")
    _ok(_standing(Vector3(-3.45, 0, 3.9)) == "blocked", "real console blocks body, not visual-only cover")
    var ray := PhysicsRayQueryParameters3D.create(Vector3(1, 1, 4), Vector3(3, 1, 4), 4)
    _ok(not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "closed leaf blocks actual world ray")
    _ok(_standing(Vector3(2, 0, 4)) == "blocked", "closed leaf blocks standing body despite static nav connection")
    var low := StaticBody3D.new()
    var low_shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(1, .16, 1)
    low_shape.shape = box
    low.add_child(low_shape)
    low.position = Vector3(-1, 1.84, 1)
    add_child(low)
    for _sync in 3:
        await get_tree().physics_frame
    _ok(_standing(Vector3(-1, 0, 1)) == "blocked", "independent 1.76 m ceiling rejects real 1.8 m capsule")
    low.free()
    sample.door.swing_open(Vector3(0, 0, 4))
    var began := Time.get_ticks_msec()
    while sample.door.open_frac < .999 and Time.get_ticks_msec() - began < 2000:
        await get_tree().physics_frame
    _ok(sample.door.open_frac >= .999, "real door transition completes with bounded wait")
    _ok(_standing(Vector3(2, 0, 4)) == "clear", "open door clears same standing volume")
    var map := get_world_3d().navigation_map
    for route in base.routes:
        for reverse in [false, true]:
            var origin_id: String = route.to if reverse else route.from
            var goal_id: String = route.from if reverse else route.to
            var origin := Definition.vec3(sample.definition.anchors[origin_id].position)
            var goal := Definition.vec3(sample.definition.anchors[goal_id].position)
            var key: String = route.id + (".reverse" if reverse else ".forward")
            executed.append(key)
            var status := NavContract.route(map, origin, goal, .22)
            _ok(status.status == "reachable", "native both-endpoint route: " + key)
            var path := NavigationServer3D.map_get_path(map, origin, goal, true) if status.status == "reachable" else PackedVector3Array()
            var movement: Dictionary = await _walk(path, origin, goal)
            print("[M0-TRAVERSE] ", key, " ", movement)
            _ok(movement.passed, "real Player input/physics traversal: " + key)
    actor.global_position = Vector3(-1.4, .03, 5.2)  # leader does not occupy the tested lane
    # Cover both values generated by Buddy instance identity; never cherry-pick a green side.
    for side in [-1.0, 1.0]:
        var buddy := MovingBuddy.new()
        add_child(buddy)
        buddy.set_physics_process(false)
        buddy._player = actor
        buddy._avoid_side = side
        var cap: CapsuleShape3D = (buddy.get_child(0) as CollisionShape3D).shape
        _ok(cap.height <= base.profile.nav_height and cap.radius <= base.profile.nav_radius,
            "baked profile covers actual Buddy capsule as well as Player")
        for route in base.routes:
            for reverse in [false, true]:
                var origin_id: String = route.to if reverse else route.from
                var goal_id: String = route.from if reverse else route.to
                var origin := Definition.vec3(sample.definition.anchors[origin_id].position)
                var goal := Definition.vec3(sample.definition.anchors[goal_id].position)
                var key: String = route.id + (".reverse" if reverse else ".forward") + (".left" if side < 0 else ".right")
                ai_executed.append(key)
                var movement: Dictionary = await _walk_buddy(buddy, origin, goal)
                print("[M0-AI-TRAVERSE] ", key, " ", movement)
                _ok(movement.passed, "production Buddy navigation/avoidance/physics motor: " + key)
                var where: Dictionary = sample.definition.locate(sample.root.to_local(buddy.global_position))
                _ok(where.get("room_id", "") == sample.definition.anchors[goal_id].room,
                    "Buddy arrives in intended space, not just near another floor: " + key)
                _ok(_standing(buddy.global_position) == "clear", "arrived body has floor and no wall/head overlap: " + key)
        buddy.free()
    actor.free()
    actor = null
    sample.root.free()
    for _sync in 3:
        await get_tree().physics_frame
    var frame := Node3D.new()
    frame.position = Vector3(18, .5, 2)
    frame.rotation.y = PI * .5
    add_child(frame)
    var rotated := Builder.create(frame)
    _ok(rotated.ok, "same sample instantiates in translated/yaw-rotated level wrapper")
    if rotated.ok:
        var center: Vector3 = rotated.root.to_local(rotated.door.opening_center())
        _ok(Vector2(center.x, center.z).distance_to(Vector2(2, 4)) < .001, "door semantic point stays aligned after wrapper rotation")
        var second_ready: Dictionary = await Builder.bake(rotated.root)
        _ok(second_ready.ready, "transformed region uses actual world-space server sample")
        if second_ready.ready:
            var start: Vector3 = rotated.root.to_global(Vector3(0, 0, 4))
            var goal: Vector3 = rotated.root.to_global(Definition.vec3(rotated.definition.anchors["probe.upper"].position))
            _ok(NavContract.route(map, start, goal, .22).status == "reachable", "transformed cross-layer native route")
        _ok(rotated.definition.locate(rotated.root.to_local(rotated.root.to_global(Vector3(3.3, 0, 4)))).room_id == "sample.corridor",
            "local spatial identity independent of world placement")
    frame.free()
    var scaled := Node3D.new()
    scaled.scale = Vector3.ONE * .01
    add_child(scaled)
    var bad_frame := Builder.create(scaled)
    _ok(not bad_frame.ok and bad_frame.error == "parent_metre_Y_up_frame_required", "scaled wrapper cannot silently invalidate metre contract")
    scaled.free()
    var invalid_budget: Dictionary = await Builder.bake(null, 0)
    _ok(not invalid_budget.ready, "invalid asynchronous budget fails without hanging")
    Effects.level_root = null
    _finish()

func _finish() -> void:
    Input.action_release("move_forward")
    print("[LEVEL-SAMPLE-COVERAGE] ", JSON.stringify(executed))
    print("[LEVEL-SAMPLE-AI-COVERAGE] ", JSON.stringify(ai_executed))
    print("[LEVEL-SAMPLE] checks=%d failed=%d" % [checks, failures])
    get_tree().quit(mini(failures, 1))
