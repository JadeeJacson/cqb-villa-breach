extends Node3D
## Independent geometry oracle: compare world queries against the actual door body
## under parent transforms. Original builders used identity parents and missed this.
var checks := 0
var failures := 0

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    for yaw in [0.0, PI * .5, -PI * .5, PI]:
        var frame := Node3D.new()
        frame.position = Vector3(18, .5, 6)
        frame.rotation.y = yaw
        add_child(frame)
        var local_hinge := Vector3(2, 0, 3.475)
        var door := Door.create(frame, frame.to_global(local_hinge), 1.05, -PI * .5)
        var normal: Vector3 = frame.global_transform.basis * Vector3(-1, 0, 0)
        var above := frame.to_global(Vector3(2, 1, 4))
        var physical_center: Vector3 = door._body.get_child(0).global_position
        var midpoint := door.opening_center()
        _ok(Vector2(midpoint.x, midpoint.z).distance_to(Vector2(physical_center.x, physical_center.z)) < .001,
            "closed opening center matches physical leaf, parent yaw %.2f" % yaw)
        _ok(midpoint.distance_to(above) < .001, "authored closed center transforms with parent, yaw %.2f" % yaw)
        _ok(door.side_of(above + normal) == 1 and door.side_of(above - normal) == -1,
            "both side labels follow physical closed normal, yaw %.2f" % yaw)
        _ok(door.push_dir(above + normal) == 1 and door.push_dir(above - normal) == -1,
            "push direction follows world normal, yaw %.2f" % yaw)
        _ok(door.pull_dir(above + normal) == -1 and door.pull_dir(above - normal) == 1,
            "pull is opposite push in transformed world, yaw %.2f" % yaw)
        door.restore_to(door.global_position, Door.CRACK_ANGLE, 1)
        _ok(door.tip_world().distance_to(door._body.to_global(Vector3(1.05, 0, 0))) < .001,
            "moving tip matches actual transformed body, yaw %.2f" % yaw)
        _ok(door.opening_center().distance_to(above) < .001,
            "opening center stays closed-frame while leaf moves, yaw %.2f" % yaw)
        var slot := door.gap_slot(above + normal)
        _ok(not slot.is_empty() and slot.dir.dot(-normal) > .999,
            "peek/throw slot points through physical gap, yaw %.2f" % yaw)
        door.restore_to(door.global_position, 0, 1)
        door.set_physics_process(false)
        _ok(door.arm_trap(Door.Trap.TRIPWIRE), "tripwire fixture armed, yaw %.2f" % yaw)
        var expected_wire := door.global_position - normal * Door.TRIPWIRE_BEHIND + Vector3.UP * .04
        _ok(door._trap_vis.global_position.distance_to(expected_wire) < .001,
            "wire visual lies at authored closed-frame location, yaw %.2f" % yaw)
        var right: Vector3 = frame.global_transform.basis * Vector3(0, 0, 1)
        _ok(door._trap_vis.global_transform.basis.x.normalized().dot(right) > .999,
            "wire visual spans physical opening, not double-rotated, yaw %.2f" % yaw)
        var query_mid := door.global_position - normal * Door.TRIPWIRE_BEHIND + Vector3.UP
        _ok(door.trap_pos.distance_to(door.global_position - normal * Door.TRIPWIRE_BEHIND + Vector3.UP * .06) < .001,
            "tripwire rule position uses same closed frame, yaw %.2f" % yaw)
        var visual_before := door._trap_vis.global_transform
        door.restore_to(door.global_position, Door.CRACK_ANGLE, 1)
        _ok(door._trap_vis.global_transform.origin.distance_to(visual_before.origin) < .001,
            "stationary wire does not swing with door leaf, yaw %.2f" % yaw)
        for pair in [[right * .6, 2], [normal * .6, 8]]:
            var body := StaticBody3D.new()
            body.collision_layer = pair[1]
            body.collision_mask = 0
            var sphere := CollisionShape3D.new()
            var shape := SphereShape3D.new()
            shape.radius = .08
            sphere.shape = shape
            body.add_child(sphere)
            frame.add_child(body)
            body.global_position = query_mid + pair[0]
        for _sync in 3:
            await get_tree().physics_frame
        _ok(door._count_bodies_in(query_mid, 2) == 1,
            "oriented trigger includes body along wire, yaw %.2f" % yaw)
        _ok(door._count_bodies_in(query_mid, 8) == 0,
            "oriented trigger excludes off-strip body, yaw %.2f" % yaw)
        var handle := Door.create(frame, frame.to_global(local_hinge + Vector3(3, 0, 0)), 1.05, -PI * .5)
        handle.set_physics_process(false)
        handle.arm_trap(Door.Trap.HANDLE_GRENADE)
        _ok(handle.trap_pos.distance_to(handle._trap_vis.global_position) < .001,
            "handle grenade rule position matches visual anchor, yaw %.2f" % yaw)
        frame.free()
    print("[DOOR-SPACE] checks=%d failed=%d" % [checks, failures])
    get_tree().quit(mini(failures, 1))
