extends SceneTree
const Builder = preload("res://site/site_builder.gd")
var checks := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("FAIL ",label)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var world := Node3D.new()
    root.add_child(world)
    var builder := Builder.new()
    builder.build_on_ready = false
    builder.geometry_path = "res://data/mall.geometry.json"
    world.add_child(builder)
    var counts: Dictionary = builder.build()
    check(counts.get("stairs",0) == 6,"six generated stairs")
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mall.level.json"))
    var actor := CharacterBody3D.new()
    actor.collision_layer = 2
    actor.collision_mask = 1
    actor.floor_snap_length = .35
    actor.floor_max_angle = deg_to_rad(45)
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = .34
    capsule.height = 1.8
    shape.shape = capsule
    shape.position.y = .9
    actor.add_child(shape)
    world.add_child(actor)
    for i in 3: await physics_frame
    for portal in data.portals:
        if portal.kind == "stairs": continue
        for reverse in [false,true]:
            var a: Array = portal.end if reverse else portal.start
            var b: Array = portal.start if reverse else portal.end
            var pos := Vector3(a[0],a[1]+.02,a[2])
            var end := Vector3(b[0],b[1]+.02,b[2])
            var params := PhysicsTestMotionParameters3D.new()
            params.from = Transform3D(Basis(),pos)
            params.motion = end-pos
            var hit := PhysicsTestMotionResult3D.new()
            var blocked := PhysicsServer3D.body_test_motion(actor.get_rid(),params,hit)
            check(not blocked,"wall-clear capsule portal %s reverse=%s" % [portal.id,reverse])
    # Same geometry with real leaf collision enabled: closed doors must block.
    actor.collision_mask = 5
    for i in 3: await physics_frame
    for portal in data.portals:
        if portal.kind != "door": continue
        var a: Array = portal.start
        var b: Array = portal.end
        var params := PhysicsTestMotionParameters3D.new()
        params.from = Transform3D(Basis(),Vector3(a[0],a[1]+.02,a[2]))
        params.motion = Vector3(b[0]-a[0],b[1]-a[1],b[2]-a[2])
        check(PhysicsServer3D.body_test_motion(actor.get_rid(),params),"closed leaf blocks "+portal.id)
    actor.collision_mask = 1
    for portal in data.portals:
        if portal.kind != "stairs": continue
        for reverse in [false,true]:
            var a: Array = portal.end if reverse else portal.start
            var b: Array = portal.start if reverse else portal.end
            actor.position = Vector3(a[0],a[1]+.05,a[2])
            actor.velocity = Vector3.ZERO
            var target := Vector3(b[0],b[1],b[2])
            var arrived := false
            for frame in 420:
                await physics_frame
                var delta := 1.0 / 60.0
                var toward := target-actor.position
                var horizontal := Vector3(toward.x,0,toward.z)
                if horizontal.length()<.16 and absf(toward.y)<.2:
                    arrived = true
                    break
                var direction := horizontal.normalized()
                actor.velocity.x = direction.x*2.5
                actor.velocity.z = direction.z*2.5
                actor.velocity.y = -1.0 if actor.is_on_floor() else actor.velocity.y-9.8*delta
                actor.move_and_slide()
            check(arrived,"capsule stair %s reverse=%s final=%s target=%s" % [portal.id,reverse,actor.position,target])
    var space := world.get_world_3d().direct_space_state
    var q := PhysicsRayQueryParameters3D.create(Vector3(0,8.5,0),Vector3(0,.2,0),1)
    check(space.intersect_ray(q).is_empty(),"upper atrium has no invisible intermediate slab")
    actor.queue_free()
    world.queue_free()
    for i in 3: await process_frame
    print("MALL_PHYSICS_COMPLETE checks=%d failed=%d engineering_capsule_not_production_player=true" % [checks,failed])
    quit(1 if failed else 0)
