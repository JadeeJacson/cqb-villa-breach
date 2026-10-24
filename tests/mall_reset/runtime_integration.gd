extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
var runtime: Node3D
func check(ok: bool, label: String) -> void:
    if ok: passed += 1; print("PASS ",label)
    else: failed += 1; push_error("FAIL "+label)
func _ready() -> void:
    runtime = Runtime.new()
    runtime.spawn_actors = false
    add_child(runtime)
    await runtime.built
    check(runtime.failure.is_empty(),"runtime builds without failure: "+runtime.failure)
    check(runtime.nav_ready,"nav server owns queryable 4-level region")
    check(runtime.doors.size()==78,"78 real CQB Door instances")
    check(runtime.stats.get("dressing",{}).get("real_model_instances",0)>50,"source glTF models instantiated across four floors")
    if not runtime.nav_ready:
        print("MALL_INTEGRATION passed=%d failed=%d" % [passed,failed]);AudioManager.request_quit(1);return
    for row: Dictionary in runtime.level.anchors:
        var p: Vector3 = Runtime.vec(row.position)
        check(runtime.route_report(runtime.anchor("mall.a.entry"),p).ok,"3D nav route to "+row.id)
    var elevations: Dictionary = {}
    for floor: Dictionary in runtime.level.floors: elevations[floor.id] = floor.elevation
    for room: Dictionary in runtime.level.rooms:
        var b: Array = room.bounds
        var center := Vector3((b[0]+b[1])*.5,float(elevations[room.floor]),(b[2]+b[3])*.5)
        check(runtime.route_report(runtime.anchor("mall.a.entry"),center).ok,"dressed room reachable "+room.id)
    var capsule_body := CharacterBody3D.new()
    capsule_body.collision_layer = 0
    capsule_body.collision_mask = 1
    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = .34
    shape.height = 1.8
    collision.shape = shape
    collision.position.y = .9
    capsule_body.add_child(collision)
    add_child(capsule_body)
    for i in 3: await get_tree().physics_frame
    for portal: Dictionary in runtime.level.portals:
        if portal.kind=="stairs":continue
        for reverse in [false,true]:
            var a: Vector3 = Runtime.vec(portal.end if reverse else portal.start)+Vector3.UP*.02
            var b: Vector3 = Runtime.vec(portal.start if reverse else portal.end)+Vector3.UP*.02
            var params := PhysicsTestMotionParameters3D.new()
            params.from = Transform3D(Basis(),a)
            params.motion = b-a
            check(not PhysicsServer3D.body_test_motion(capsule_body.get_rid(),params),"dressed threshold capsule-clear "+portal.id+" reverse="+str(reverse))
    # Threshold-only tests miss a fixture 1.15m behind a door. Check the 2m approach
    # on each side of every shop/service door, with the real standing capsule.
    for portal: Dictionary in runtime.level.portals:
        if portal.kind!="door" or not "shop_" in portal.from:continue
        var a: Vector3 = Runtime.vec(portal.start)
        var b: Vector3 = Runtime.vec(portal.end)
        var center := (a+b)*.5
        var along := (b-a).normalized()
        var inside := center-along*2.0
        var outside := center+along*.6
        for reverse in [false,true]:
            var origin := outside if reverse else inside
            var target := inside if reverse else outside
            var params := PhysicsTestMotionParameters3D.new()
            params.from = Transform3D(Basis(),origin+Vector3.UP*.02)
            params.motion = target-origin
            check(not PhysicsServer3D.body_test_motion(capsule_body.get_rid(),params),"shop back-door full approach "+portal.id+" reverse="+str(reverse))
    capsule_body.collision_mask = 5
    for i in 3: await get_tree().physics_frame
    for portal: Dictionary in runtime.level.portals:
        if portal.kind!="door":continue
        var params := PhysicsTestMotionParameters3D.new()
        params.from = Transform3D(Basis(),Runtime.vec(portal.start)+Vector3.UP*.02)
        params.motion = Runtime.vec(portal.end)-Runtime.vec(portal.start)
        check(PhysicsServer3D.body_test_motion(capsule_body.get_rid(),params),"actual closed Door blocks capsule "+portal.id)
    capsule_body.queue_free()
    var first: Door = runtime.doors.values()[0]
    check(first.get_script()==Door,"doors use production script, not SiteDoor")
    check(first.is_closed(),"production door starts closed")
    first.swing_open(first.global_position+Vector3(2,0,2))
    for i in 90: await get_tree().physics_frame
    check(not first.is_closed(),"production swing interaction opens door")
    runtime.collected = 1
    check(not runtime.can_extract(runtime.anchor("mall.a.exit")),"one evidence cannot extract")
    runtime.collected = 2
    check(not runtime.can_extract(runtime.anchor("mall.a.office")),"wrong-floor extraction is rejected")
    check(runtime.can_extract(runtime.anchor("mall.a.exit")),"two evidence plus clear scene at exit can extract")
    runtime.nav_ready = false
    check(not runtime.can_extract(runtime.anchor("mall.a.exit")),"navigation failure closes completion gate")
    print("MALL_INTEGRATION passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
