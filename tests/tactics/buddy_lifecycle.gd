extends Node3D
var checks := 0
var failures := 0
var events: Array[Dictionary] = []
var buddy: Buddy

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("[FAIL] ", label)

func event(_buddy: Node, id: int, action: int, phase: String, reason: String) -> void:
    events.append({"id": id, "action": action, "phase": phase, "reason": reason})

func _ready() -> void:
    Effects.level_root = self
    EventBus.buddy_command_changed.connect(event)
    var region := NavigationRegion3D.new()
    var mesh := NavigationMesh.new()
    mesh.agent_radius = 0.5
    mesh.agent_height = 2.0
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    region.navigation_mesh = mesh
    add_child(region)
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(14, 0.2, 14)
    shape.shape = box
    floor_body.add_child(shape)
    region.add_child(floor_body)
    floor_body.position.y = -0.1
    region.bake_navigation_mesh(false)
    # Bounded synchronization predicate, not a guessed number of warm-up frames.
    for i in 180:
        await get_tree().physics_frame
        if not region.is_baking() and NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) > 0:
            break
    check(not region.is_baking() and mesh.get_polygon_count() > 0, "real navmesh bake complete")
    check(NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) > 0, "nav server synchronized")
    var player := Player.new()
    add_child(player)
    player.position = Vector3(3, 0, 1)
    player.process_mode = Node.PROCESS_MODE_DISABLED
    buddy = Buddy.new()
    add_child(buddy)
    buddy.position = Vector3(0.7, 0, 1)
    buddy.set("_player", player)
    var door := Door.create(self, Vector3(0, 0, -4), 1.5, 0)
    await get_tree().physics_frame
    buddy.command_breach(door)
    var id := buddy.command_id
    var start := buddy.position
    check(buddy.command_phase == "accepted", "valid breach accepted")
    for frame in 600:
        await get_tree().physics_frame
        if buddy.command_phase in ["completed", "failed"]:
            break
    check(buddy.position.distance_to(start) > 2.0, "real body moved toward door without relocation")
    check(buddy.command_phase == "completed" and door.is_open, "real breach completed after arrival and door open")
    var phases: Array[String] = []
    for e in events:
        if e.id == id:
            phases.append(e.phase)
    check(phases == ["accepted", "executing", "completed"], "breach lifecycle ordered exactly once")
    var hostage := Hostage.new()
    add_child(hostage)
    hostage.position = door.gap_slot(buddy.global_position).at
    hostage.process_mode = Node.PROCESS_MODE_DISABLED
    buddy.frag_count = 1
    buddy.command_frag(door)
    for frame in 100:
        await get_tree().physics_frame
        if buddy.command_phase == "failed": break
    check(buddy.command_phase == "failed" and buddy.command_reason == "hostage_nearby", "real unsafe frag command explains hostage refusal")
    check(buddy.frag_count == 1, "hostage-safe refusal does not consume frag")
    hostage.queue_free()
    var prisoner := Enemy.new()
    add_child(prisoner)
    prisoner.position = buddy.position + Vector3(0.5,0,0.4)
    prisoner.call("_surrender")
    prisoner.process_mode = Node.PROCESS_MODE_DISABLED
    buddy.command_cuff_sweep()
    for frame in 150:
        await get_tree().physics_frame
        if buddy.command_phase in ["completed", "failed"]: break
    check(prisoner.state == Enemy.State.ARRESTED, "commanded cuff uses real arrest after hold time")
    check(buddy.command_phase == "completed" and buddy.order == Buddy.Order.FOLLOW, "actual cuff sweep completion returns to follow")
    buddy.set_order(Buddy.Order.HOLD)
    var hold_id := buddy.command_id
    buddy.flash_count = 0
    buddy.command_crack_flash(door)
    check(buddy.order == Buddy.Order.HOLD and buddy.command_id == hold_id, "reject preserves running valid order and id")
    check(events[-1].phase == "rejected" and events[-1].reason == "no_ammo", "empty flash explains rejection")
    buddy.command_breach(door)
    check(events[-2].phase == "cancelled" and events[-2].id == hold_id, "reassignment cancels old request")
    buddy.set_order(Buddy.Order.FOLLOW)
    check(events[-3].phase == "cancelled" and events[-3].reason == "reassigned", "F1 explicitly cancels door task")
    check(buddy.cmd_door == null and buddy.order == Buddy.Order.FOLLOW, "cancel clears door target")
    buddy.command_breach(door)
    buddy.set("_cmd_left", 0.001)
    buddy.call("_tick_cmd", 0.01)
    check(buddy.command_phase == "failed" and buddy.command_reason == "navigation_or_door_timeout", "timeout is failure not fake completion")
    buddy.command_breach(door)
    buddy.cmd_door = null
    buddy.call("_tick_cmd", 0.01)
    check(buddy.command_phase == "failed" and buddy.command_reason == "invalid_door", "lost target explains failure")
    buddy.set_order(Buddy.Order.HOLD)
    buddy.command_cuff_sweep()
    check(events[-1].phase == "rejected" and events[-1].reason == "no_prisoner", "empty cuff request rejected")
    check(buddy.order == Buddy.Order.HOLD, "empty cuff request does not interrupt hold")
    buddy.command_breach(door)
    buddy.call("_go_down")
    check(buddy.command_phase == "failed" and buddy.command_reason == "buddy_downed", "downed buddy fails pending command")
    buddy.command_frag(door)
    check(events[-1].phase == "rejected" and events[-1].reason == "buddy_downed", "downed buddy cannot accept commands")
    check(buddy.collision_layer == 2 and buddy.collision_mask == (1 | 4 | 8), "no collision shrink or layer cheat")
    Effects.level_root = null
    print("[TACTICAL-E-BUDDY-DONE] checks=%d failures=%d" % [checks, failures])
    await AudioManager.request_quit(1 if failures else 0)
