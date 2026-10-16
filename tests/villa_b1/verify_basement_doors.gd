extends "res://tests/villa_b1/verify_basement_production.gd"
## Actual production Door API + Player motor at every B1 portal, both sides,
## push and pull. This is NOT a mouse/F-key interaction or simultaneous AI test.
var cases := 0

func _frames(number: int) -> void:
    for index in number:
        await get_tree().physics_frame

func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[B1-DYNAMIC-DOORS] cases=%d checks=%d failed=%d" % [cases,checks,failures])
    get_tree().quit(failures)

func _blocked(door: Door, origin: Vector3, goal: Vector3) -> bool:
    var query := PhysicsRayQueryParameters3D.create(origin+Vector3.UP,goal+Vector3.UP,4)
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    return not hit.is_empty() and hit.collider==door._body

func _run() -> void:
    var sample: Dictionary = Basement.create(self)
    _ok(sample.ok,"whole villa + B1 constructs for dynamic door gate")
    if not sample.ok:
        _finish()
        return
    var def: RefCounted = sample.definition
    for ident in sample.doors:
        sample.doors[ident].swing_open(Definition.vec3(def.portals[ident].start))
    await _frames(30)
    actor=Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    actor.global_position=Vector3(-30,2,30)
    for row in sample.b1_spec.doors:
        var portal: Dictionary = def.portals[row.portal]
        var door: Door = sample.doors[row.portal]
        for reverse in [false,true]:
            var origin := Definition.vec3(portal.end if reverse else portal.start)
            var goal := Definition.vec3(portal.start if reverse else portal.end)
            for pull in [false,true]:
                var ident: String = row.portal + (".reverse" if reverse else ".forward") + (".pull" if pull else ".push")
                cases+=1
                actor.global_position=Vector3(-30,2,30)
                await _frames(2)
                door.close_door()
                await _frames(55)
                _ok(door.is_closed() and _blocked(door,origin,goal),"closed leaf blocks " + ident)
                door.crack_open(origin,pull)
                await _frames(30)
                _ok(absf(door.open_frac-Door.CRACK_ANGLE/Door.FULL_ANGLE)<.01,"crack opens to authored angle " + ident)
                var expected := door.pull_dir(origin) if pull else door.push_dir(origin)
                _ok(door.swing_side()==int(signf(door._open_sign*expected)),"swing side matches approach " + ident)
                door.swing_open(origin,pull)
                await _frames(30)
                _ok(door.open_frac>.99,"full swing settles " + ident)
                var report: Dictionary = await _walk(PackedVector3Array([origin,goal]),origin,goal)
                _ok(report.passed and report.max_horizontal_step<=.18,"real Player passes fully open leaf " + ident)
                print("[B1-DOOR-WALK] ",ident," ",report)
                actor.global_position=Vector3(-30,2,30)
                await _frames(2)
                door.close_door()
                await _frames(55)
                _ok(door.is_closed() and _blocked(door,origin,goal),"leaf closes and blocks again " + ident)
        # Restore default swing for other portal cases, not a teleport during a walk.
        door.swing_open(Definition.vec3(portal.start))
        await _frames(30)
    _ok(cases==32,"8 B1 portals x 2 approach sides x push/pull")
    actor.free()
    sample.root.free()
    Effects.level_root=null
    await get_tree().process_frame
    _finish()
