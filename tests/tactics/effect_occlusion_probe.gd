extends Node3D
const Cover = preload("res://scripts/tactics/effect_occlusion.gd")
var checks := 0
var failures := 0

func _ready() -> void:
    _run.call_deferred()

func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
        print("[E-FAIL] ", label)

func block(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = layer
    body.collision_mask = 0
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    add_child(body)
    body.position = at
    return body

func sync() -> void:
    await get_tree().physics_frame
    await get_tree().physics_frame
    await get_tree().process_frame

func _run() -> void:
    var space := get_world_3d().direct_space_state
    var origin := Vector3(-2, 1, 0)
    var points := PackedVector3Array([Vector3(2, .5, 0), Vector3(2, 1, 0), Vector3(2, 1.5, 0)])
    await sync()
    var result: Dictionary = Cover.sample(space, origin, points)
    check(result.ok, "open query valid")
    check(result.clear == 3, "open three samples")
    check(is_equal_approx(result.exposure, 1.0), "open full exposure")
    var wall := block(Vector3(0, 1, 0), Vector3(.2, 4, 5), 1)
    await sync()
    result = Cover.sample(space, origin, points)
    check(result.ok and result.clear == 0, "solid wall blocks all")
    check(is_zero_approx(result.exposure), "solid wall zero exposure")
    check(not result.origin_blocked, "wall does not contain origin")
    # Independent baseline counterexample: old distance-only admission passes
    # this same covered target; it is NOT a production damage/actor test.
    check(origin.distance_to(points[1]) < 6.5, "covered target inside old frag radius")
    check(origin.distance_to(points[1]) < 9.5, "covered target inside old flash radius")
    result = Cover.sample(space, Vector3.ZERO + Vector3.UP, points)
    check(result.origin_blocked and result.clear == 0, "embedded origin rejected")
    var omitted: Array[RID] = [wall.get_rid()]
    result = Cover.sample(space, origin, points, omitted)
    check(result.clear == 3, "explicit source exclude honored")
    wall.queue_free()
    await sync()
    var door := block(Vector3(0, 1, 0), Vector3(.12, 2.3, 1.1), 4)
    await sync()
    result = Cover.sample(space, origin, points)
    check(result.clear == 0, "closed door bit4 blocks")
    # Door transform really changes in physics; no fake query return.
    door.rotation.y = PI * .5
    door.position.z = 1.0
    await sync()
    result = Cover.sample(space, origin, points)
    check(result.clear == 3, "open moved door clears")
    door.queue_free()
    await sync()
    var low := block(Vector3(0, .5, 0), Vector3(.2, 1.1, 4), 1)
    await sync()
    result = Cover.sample(space, origin, points)
    check(result.clear == 1 and result.total == 3, "low cover blocks lower samples only")
    check(absf(result.exposure - 1.0 / 3.0) < .00001, "partial exposure not all-or-nothing")
    low.queue_free()
    await sync()
    var floor_body := block(Vector3(0, 0, 0), Vector3(5, .2, 5), 1)
    await sync()
    result = Cover.sample(space, Vector3(0, 1, 0), PackedVector3Array([Vector3(0, -1, 0)]))
    check(result.clear == 0, "floor blocks cross-storey ray")
    result = Cover.sample(space, Vector3(0, 1, 0), PackedVector3Array([Vector3(1, 1, 0)]))
    check(result.clear == 1, "floor does not block same-storey ray")
    floor_body.queue_free()
    await sync()
    var npc := block(Vector3(0, 1, 0), Vector3(.4, 2, .4), 8)
    await sync()
    result = Cover.sample(space, origin, points)
    check(result.clear == 3, "character bit8 not accidental solid cover")
    npc.queue_free()
    await sync()
    var area := Area3D.new()
    area.collision_layer = 1
    var trigger := CollisionShape3D.new()
    var trigger_box := BoxShape3D.new()
    trigger_box.size = Vector3(1, 4, 4)
    trigger.shape = trigger_box
    area.add_child(trigger)
    add_child(area)
    await sync()
    result = Cover.sample(space, origin, points)
    check(result.clear == 3, "trigger area does not block")
    area.queue_free()
    await sync()
    result = Cover.sample(space, origin, PackedVector3Array([origin]))
    check(result.ok and result.clear == 1, "same-point clear in open space")
    result = Cover.sample(null, origin, points)
    check(not result.ok and result.error == "missing_space", "missing world explicit failure")
    result = Cover.sample(space, Vector3(INF, 0, 0), points)
    check(not result.ok and result.error == "invalid_origin", "nonfinite source failure")
    result = Cover.sample(space, origin, PackedVector3Array())
    check(not result.ok and result.error == "missing_targets", "empty target failure")
    result = Cover.sample(space, origin, PackedVector3Array([Vector3(NAN, 0, 0)]))
    check(not result.ok and result.error == "invalid_target", "nonfinite target failure")
    result = Cover.sample(space, origin, points, [], 0)
    check(not result.ok and result.error == "invalid_mask", "zero mask failure")
    result = Cover.sample(space, origin, points, [], -1)
    check(not result.ok and result.error == "invalid_mask", "negative mask failure")
    check(not result.has("exposure"), "invalid query cannot impersonate zero exposure")
    # Repeated queries are read-only and consume no shared gameplay RNG.
    seed(1977)
    var expected := randi()
    seed(1977)
    for i in range(20):
        result = Cover.sample(space, origin, points)
        check(result.clear == 3, "repeat query " + str(i))
    check(randi() == expected, "shared random stream untouched")
    print("[TACTICAL-E-OCCLUSION-DONE] checks=", checks, " failures=", failures)
    get_tree().quit(0 if failures == 0 else 1)
