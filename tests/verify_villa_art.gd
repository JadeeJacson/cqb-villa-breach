extends Node3D
## Real imports + real input-driven Player + production Buddy motor. Not enemy
## decision-making, art, manual-play or target hardware FPS certification.
const Builder = preload("res://scripts/world/villa_living_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
var checks := 0
var failures := 0
var actor: Player
var executed: Array[String] = []
var ai_executed: Array[String] = []
class MovingBuddy extends Buddy:
    func _tick_behavior(delta: float) -> void:
        _move_nav(FOLLOW_SPEED, delta)
func _ok(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
    print("  OK   " if condition else "[FAIL] ", label)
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
    var previous := buddy.global_position
    var max_horizontal_step := 0.0
    var recovery_before := buddy.unstuck_runs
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

func _ready() -> void:
    _run.call_deferred()
func _finish() -> void:
    print("[VILLA-PLAYER-COVERAGE] ", JSON.stringify(executed))
    print("[VILLA-AI-COVERAGE] ", JSON.stringify(ai_executed))
    print("[VILLA-ART] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)
func _configure_sample(_sample: Dictionary) -> void:
    pass  # Optional QA-only policy hook; legacy production builder is unchanged.

func _run() -> void:
    var read: Dictionary = Definition.read(Builder.SPEC)
    _ok(read.ok,"furnished spatial source parses")
    if not read.ok:
        _finish()
        return
    var base: Dictionary = read.definition.data
    for surface in ["stone", "glass", "fabric"]:
        _ok(AudioManager.has_key("step_" + surface) and SoundBus.STEP_LOUD.has(surface),
            "new collision surface has explicit temporary audio and loudness preset: " + surface)
    _ok(Builder.specification_error(base).is_empty(),"supported art/physics/lighting specification")
    var d: Dictionary = base.duplicate(true)
    d.instances.append(d.instances[0].duplicate(true))
    _ok(Builder.specification_error(d) == "invalid_or_duplicate_instance","duplicate furniture identity rejected")
    d = base.duplicate(true)
    d.dynamic_door.panel_gap = .5
    _ok(Builder.specification_error(d) == "invalid_door_profile","floating/oversize door profile rejected")
    d = base.duplicate(true)
    d.material_bindings.VL_Plaster.family = "invented_texture"
    _ok(Builder.specification_error(d) == "invalid_material_binding","missing PBR family cannot silently fall back")
    d = base.duplicate(true)
    d.instances[0].position = [true,0,0]
    _ok(Builder.specification_error(d) == "invalid_or_duplicate_instance","boolean metre coordinate rejected")
    d = base.duplicate(true)
    d.stair_guard.height = .2
    _ok(Builder.specification_error(d) == "unsupported_stair_guard","unsafe rail profile rejected")
    var scaled := Node3D.new()
    add_child(scaled)
    scaled.scale = Vector3.ONE*.01
    _ok(not Builder.create(scaled).ok,"centimetre parent fails, not shrunken silent success")
    scaled.free()
    var sample: Dictionary = Builder.create(self)
    _ok(sample.ok,"actual glTF geometry + complete PBR imports")
    if not sample.ok:
        print("[VILLA-BUILD-ERROR] ",sample.error)
        _finish()
        return
    _ok(sample.stats.triangles <= base.budget.instanced_triangles,"instanced mesh triangle budget")
    _ok(sample.stats.mesh_instances <= base.budget.mesh_instances,"mesh instance budget")
    _ok(sample.stats.shadow_world_lights <= base.budget.shadow_world_lights,"world-shadow budget excludes explicitly counted player flashlight")
    _ok(sample.stats.native_box_occluders > 0,"native opaque wall occluders exist")
    _ok(sample.stats.furniture_instances == base.instances.size(),"every authored furniture/detail instance materializes")
    _ok(sample.stats.matched_architecture == 47,"all named walls/floors/ceilings have real metre/Y-up imported bounds")
    _ok(sample.door._body.get_meta("door") == sample.door,"door retains gameplay identity")
    var door_shape: CollisionShape3D = sample.door._body.get_child(0)
    _ok(absf(door_shape.shape.size.y - base.dynamic_door.panel_height) < .001,"new door physical height matches actual leaf")
    _ok(absf(door_shape.position.y - base.dynamic_door.panel_gap - base.dynamic_door.panel_height*.5) < .001,"door floor gap matches new 18mm art, not old 12cm assumption")
    for name in base.material_bindings:
        _ok(sample.materials.shared[name].albedo_texture != null and sample.binding_counts[name] > 0,"shared real PBR bound: " + name)
    var a: StandardMaterial3D = sample.materials.shared.VL_FabricOat
    var b: StandardMaterial3D = sample.materials.shared.VL_FabricOlive
    _ok(a.albedo_texture == b.albedo_texture and a.normal_texture == b.normal_texture,"fabric variants share actual texture resources")
    Builder.apply_quality(sample.environment,sample.lights,true)
    _ok(not sample.environment.ssao_enabled and not sample.environment.glow_enabled,"Low disables screen ambient occlusion and glow")
    var low_shadows := 0
    for light in sample.lights:
        if light.shadow_enabled:
            low_shadows += 1
    _ok(low_shadows == 1,"Low genuinely reduces shadow worlds to moon only")
    Builder.apply_quality(sample.environment,sample.lights,false)
    _ok(sample.environment.ssao_enabled and sample.environment.glow_enabled,"Balanced restores real effects")
    Builder.set_practicals(sample,false)
    var hidden := true
    for light in sample.lights:
        if light.get_meta("art_light_group") == "practical" and light.visible:
            hidden = false
    _ok(not sample.materials.shared.VL_Practical.emission_enabled,"night switch also disables emissive fixture material")
    _ok(hidden and absf(sample.environment.ambient_light_energy - base.environment.moon_ambient_energy) < .000001,"night switch removes practicals and drops ambient, not fake black filter")
    Builder.set_practicals(sample,true)
    _configure_sample(sample)
    var ready: Dictionary = await Builder.bake(sample.root)
    _ok(ready.ready,"baked nav server really owns queryable polygons")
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
    buddy._player = actor  # initialize the real physics precondition explicitly
    for anchor in base.anchors:
        var point: Vector3 = Definition.vec3(anchor.position)
        _ok(_standing(point) == "clear","actual capsule + floor at anchor: " + anchor.id)
    # Counterexamples exposed by real stair/upper images: enclose the slice,
    # rather than leaving a black unbuilt roof void above the lower-room walls.
    var west_query := PhysicsRayQueryParameters3D.create(Vector3(7.5,4.6,1),Vector3(4.5,4.6,1),1)
    var west_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(west_query)
    _ok(not west_hit.is_empty() and west_hit.collider.get_meta("source_id","") == "StairWestUpper",
        "stair upper west envelope is physical, not an open sky hole")
    var south_query := PhysicsRayQueryParameters3D.create(Vector3(3,4.6,-3.9),Vector3(3,4.6,-2.3),1)
    var south_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(south_query)
    _ok(not south_hit.is_empty() and south_hit.collider.get_meta("source_id","") == "UpperGallerySouth",
        "upper gallery is a resolved enclosed corridor, not an unbuilt roof balcony")
    # Visible sofa is low cover, not a concrete invulnerable whole-person shield.
    var space := get_world_3d().direct_space_state
    var low_ray := PhysicsRayQueryParameters3D.create(Vector3(-6.9,.68,2.3),Vector3(-3.7,.68,2.3),1)
    var low_hit: Dictionary = space.intersect_ray(low_ray)
    _ok(not low_hit.is_empty() and low_hit.collider.get_meta("pen_mat","") == "wood","sofa low cover uses penetrable wooden-frame approximation")
    var high_ray := PhysicsRayQueryParameters3D.create(Vector3(-6.9,1.62,2.3),Vector3(-3.7,1.62,2.3),1)
    _ok(space.intersect_ray(high_ray).is_empty(),"sofa is not invisible standing-height cover")
    # A closed leaf must really block, and opening must really restore access.
    var from: Vector3 = Definition.vec3(sample.definition.anchors["probe.entry"].position)
    var to: Vector3 = Definition.vec3(sample.definition.anchors["probe.living"].position)
    var door_ray := PhysicsRayQueryParameters3D.create(from+Vector3.UP,to+Vector3.UP,4)
    _ok(not space.intersect_ray(door_ray).is_empty(),"closed custom art leaf retains physical/ballistic obstruction")
    sample.door.restore_to(sample.door.global_position,Door.FULL_ANGLE,1)
    await get_tree().physics_frame
    _ok(space.intersect_ray(door_ray).is_empty(),"opened custom leaf is clear, not visual-only open")
    var map: RID = get_world_3d().navigation_map
    for route in base.routes:
        for reverse in [false,true]:
            var origin: Vector3 = Definition.vec3(sample.definition.anchors[route.to if reverse else route.from].position)
            var goal: Vector3 = Definition.vec3(sample.definition.anchors[route.from if reverse else route.to].position)
            var path: PackedVector3Array = NavigationServer3D.map_get_path(map,origin,goal,true)
            var ident: String = route.id + (".reverse" if reverse else ".forward")
            _ok(path.size() >= 2,"real nav path exists: " + ident)
            var report: Dictionary = await _walk(path,origin,goal)
            executed.append(ident)
            print("[VILLA-PLAYER] ",ident," ",report)
            _ok(report.passed,"input-driven Player arrives: " + ident)
            _ok(_standing(actor.global_position) == "clear","arrived Player has true floor and capsule clearance: " + ident)
            actor.global_position = Vector3(-20,2,20)  # isolate second actor AFTER traversal
            for side in [-1.0,1.0]:
                buddy._avoid_side = side
                var ai: Dictionary = await _walk_buddy(buddy,origin,goal)
                var case: String = ident + (".left" if side < 0 else ".right")
                ai_executed.append(case)
                print("[VILLA-AI] ",case," ",ai)
                _ok(ai.passed,"production Buddy motor arrives: " + case)
                _ok(ai.max_horizontal_step <= .18 and ai.motor_recoveries == 0,"no horizontal teleport or unstuck recovery hides route failure: " + case)
                var actual_room: Dictionary = sample.definition.locate(sample.root.to_local(buddy.global_position))
                _ok(actual_room.get("room_id","") == sample.definition.anchors[route.from if reverse else route.to].room,"Buddy really reached target room/floor: " + case)
                _ok(_standing(buddy.global_position) == "clear","arrived Buddy has physical floor/clearance: " + case)
    buddy.queue_free()
    actor.queue_free()
    sample.root.queue_free()
    await get_tree().process_frame
    await get_tree().process_frame
    _finish()
