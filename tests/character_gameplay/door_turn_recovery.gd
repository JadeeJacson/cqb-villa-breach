extends Node3D
var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("  OK   " if value else "[FAIL] ", label)
func _ready() -> void: run.call_deferred()
func wait_space() -> void:
    await get_tree().physics_frame
    await get_tree().physics_frame
func run() -> void:
    Effects.level_root = self
    var buddy := Buddy.new()
    add_child(buddy)
    buddy.set_process(false); buddy.set_physics_process(false)
    buddy._nav.avoidance_enabled = false
    var door := Door.create(self, Vector3(-.7, 0, 0), 1.4, 0)
    door.set_physics_process(false)
    buddy.position = Vector3(0, 0, 1)
    buddy.rotation.y = PI / 2 # Visible/root facing differs from desired travel.
    await wait_space()
    ok(not door.is_busy and door.is_closed(), "closed door fixture is initially stationary")
    buddy._try_open_door(Vector3.FORWARD)
    ok(door.is_busy and buddy._door_in_hand == door, "path-direction ray finds door despite sideways combat/turn facing")
    for i in 100: door._physics_process(1.0 / 60)
    ok(door.is_open, "found door actually swings fully open")
    door.restore_to(Vector3(-.7,0,0), deg_to_rad(20), 1)
    buddy.position = Vector3(0, 0, .30)
    buddy.velocity = Vector3.ZERO
    await wait_space()
    ok(door.doorway_occupied(), "partial-door fixture has real live capsule occupying opening")
    var act := door.ai_clear_way(buddy.global_position)
    ok(act == &"close" and not door.is_busy and door.open_frac > 0, "old close-first policy demonstrably refuses to close on occupant")
    buddy._try_open_door(Vector3.FORWARD)
    ok(door.is_busy and buddy._door_in_hand == door, "occupied narrow leaf switches to push-open rather than retrying refused close forever")
    for i in 100: door._physics_process(1.0 / 60)
    ok(door.is_open, "partial occupied leaf reaches open passage without deleting collision")
    ok(door.get_node_or_null("Body") != null or door.get("_body") != null, "physical door body retained")
    door.restore_to(Vector3(-.7,0,0), 0, 1)
    buddy.position = Vector3(0,0,1)
    buddy.velocity = Vector3(0,0,-4)
    await wait_space()
    for i in 25:
        buddy.velocity = Vector3(0,0,-4)
        buddy.move_and_slide()
        await get_tree().physics_frame
    ok(buddy.get_slide_collision_count() > 0, "actual moving capsule contacts closed leaf")
    buddy._try_open_door(Vector3.RIGHT) # Deliberately wrong ray: contact must win.
    ok(door.is_busy, "real blocking slide contact is preferred over a mismatched facing/ray")
    for i in 100: door._physics_process(1.0/60)
    buddy.position = Vector3(0,0,3);buddy.velocity=Vector3.ZERO
    await wait_space()
    buddy.move_and_slide()
    door.restore_to(Vector3(-.7,0,0),0,1)
    buddy._try_open_door(Vector3.BACK)
    ok(not door.is_busy, "unrelated door behind desired movement is not operated")
    buddy.free();door.free()
    print("[DOOR-TURN-RECOVERY] checks=%d failed=%d" % [checks,failed])
    AudioManager.request_quit(failed)
