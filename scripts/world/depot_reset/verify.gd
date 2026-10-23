extends Node3D
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
var checks := 0
var failures := 0
var samples: Array = []
func check(ok: bool, name: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("FAIL ",name)
func _ready() -> void:
    await _run()
    var report := {"checks":checks,"failures":failures,"samples":samples,"scope":"isolated_same_geometry_proxy_capsules_not_production_CQB","engine":Engine.get_version_info().string}
    var path := OS.get_environment("DEPOT_REPORT")
    if not path.is_empty():
        var f := FileAccess.open(path,FileAccess.WRITE)
        f.store_string(JSON.stringify(report,"  "))
    print("DEPOT_RESET_VERIFY checks=",checks," failures=",failures)
    get_tree().quit(0 if failures==0 else 1)
func _run() -> void:
    var data := Geometry.build(self)
    check(not data.is_empty(),"definition_valid")
    if data.is_empty():
        return
    check(data.rooms.size()==14,"room_count")
    for d in get_tree().get_nodes_in_group("depot_preview_doors"):
        d.force_open()
    await get_tree().physics_frame
    Geometry.bake(self)
    var nav_ok: bool = await Geometry.wait_ready(self)
    check(nav_ok,"navigation_ready")
    if not nav_ok:
        return
    var map := get_world_3d().navigation_map
    var anchor_by_id := {}
    for a in data.anchors:
        anchor_by_id[a.id] = a
        var actual := NavigationServer3D.map_get_closest_point(map,Geometry.v(a.position))
        var error := actual.distance_to(Geometry.v(a.position))
        check(error<.3,"anchor_nav_"+a.id+" error="+str(error))
        samples.append({"anchor":a.id,"nav_error":error})
    # Proxy capsules: player radius and conservative buddy/navigation envelope.
    for radius in [.34,.375]:
        var actor := CharacterBody3D.new()
        actor.collision_layer = 2
        actor.collision_mask = 5
        var col := CollisionShape3D.new()
        var cap := CapsuleShape3D.new()
        cap.radius = radius
        cap.height = 1.75
        col.shape = cap
        col.position.y = .875
        actor.add_child(col)
        add_child(actor)
        for route in data.routes:
            var a := Geometry.v(anchor_by_id[route.from].position)
            var b := Geometry.v(anchor_by_id[route.to].position)
            # Both directions, not graph-only connectivity.
            for reverse in [false,true]:
                var from := b if reverse else a
                var to := a if reverse else b
                var path := NavigationServer3D.map_get_path(map,from,to,true)
                var valid := not path.is_empty() and path[-1].distance_to(to)<.35
                check(valid,"route_nav_"+route.id+str(reverse))
                if not valid:
                    continue
                actor.position = from+Vector3(0,.06,0)
                actor.velocity = Vector3.ZERO
                await get_tree().physics_frame
                var reached: bool = await _walk(actor,path,to)
                check(reached,"route_body_"+route.id+" reverse="+str(reverse)+" r="+str(radius))
        actor.queue_free()
        await get_tree().physics_frame
    # Door closed MUST physically obstruct a straight capsule crossing.
    # Open door MUST allow it. Sweep is geometric; walking above tested dynamics.
    var space := get_world_3d().direct_space_state
    for p in data.portals:
        if p.kind != "door":
            continue
        var door := get_node("Doors/"+p.id)
        door.pivot.rotation.y = 0
        await get_tree().physics_frame
        var q := PhysicsRayQueryParameters3D.create(Geometry.v(p.start)+Vector3(0,1,0),Geometry.v(p.end)+Vector3(0,1,0),1)
        check(not space.intersect_ray(q).is_empty(),"closed_door_blocks_"+p.id)
        door.force_open()
        await get_tree().physics_frame
        check(space.intersect_ray(q).is_empty(),"open_door_clear_"+p.id)
func _walk(actor: CharacterBody3D, path: PackedVector3Array, target: Vector3) -> bool:
    var idx := 0
    var distance := 0.0
    for i in range(1,path.size()):
        distance += path[i-1].distance_to(path[i])
    var frames := int((distance/3.0+5)*60)
    for frame in frames:
        while idx<path.size() and Vector2(actor.position.x-path[idx].x,actor.position.z-path[idx].z).length()<.13:
            idx += 1
        if idx>=path.size():
            return Vector2(actor.position.x-target.x,actor.position.z-target.z).length()<.35 and absf(actor.position.y-target.y)<.25
        var dir := path[idx]-actor.position
        dir.y = 0
        dir = dir.normalized()
        actor.velocity = Vector3(dir.x*3,-2,dir.z*3)
        actor.move_and_slide()
        await get_tree().physics_frame
    samples.append({"blocked_at":actor.position,"target":target,"radius":actor.get_child(0).shape.radius})
    return false
