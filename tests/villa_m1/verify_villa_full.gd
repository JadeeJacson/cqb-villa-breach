extends "res://tests/verify_villa_service.gd"
## M1 gate: whole-villa structure. Real imports + grey-box architecture, actual
## input-driven Player and production Buddy motor, both directions on every
## authored route. No enemies: NOT AI tactics / art / hardware-FPS certification.
const FullBuilder = preload("res://scripts/world/villa_full_builder.gd")
var buddy_frame_limit := 900

func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[M1-COVERAGE] ", JSON.stringify({"player": executed.size(), "buddy": ai_executed.size()}))
    var failed: Array = []
    for row in reports:
        if not row.result.get("passed", false) and not String(row.id).begins_with("negative."):
            failed.append(row.id)
    print("[M1-FAILED-WALKS] ", JSON.stringify(failed))
    print("[VILLA-M1] checks=%d failed=%d" % [checks, failures])
    get_tree().quit(failures)

func _walk_buddy(buddy: Buddy, origin: Vector3, goal: Vector3) -> Dictionary:
    buddy.set_physics_process(false)
    buddy.global_position = origin + Vector3.UP * .03
    buddy.velocity = Vector3.ZERO
    buddy._nav.target_position = goal
    for _sync in 3:
        await get_tree().physics_frame
    buddy.set_physics_process(true)
    var frames := 0
    var previous := buddy.global_position
    var max_step := 0.0
    var recovery_before := buddy.unstuck_runs
    var began := Time.get_ticks_msec()
    while Time.get_ticks_msec() - began < 40000 and frames < buddy_frame_limit:
        var delta := buddy.global_position - goal
        if Vector2(delta.x, delta.z).length() <= buddy._nav.target_desired_distance + .02 and absf(delta.y) < .18:
            break
        await get_tree().physics_frame
        frames += 1
        var step := buddy.global_position - previous
        max_step = maxf(max_step, Vector2(step.x, step.z).length())
        previous = buddy.global_position
    buddy.set_physics_process(false)
    buddy.velocity = Vector3.ZERO
    var diff := buddy.global_position - goal
    return {"passed": Vector2(diff.x, diff.z).length() <= buddy._nav.target_desired_distance + .02 and absf(diff.y) < .18,
        "frames": frames, "position": buddy.global_position, "endpoint_gap": diff.length(),
        "max_horizontal_step": max_step, "motor_recoveries": buddy.unstuck_runs - recovery_before}

## Same input-driven walker as verify_villa_service, with a wall-clock budget sized
## for 40-50 m whole-villa routes (frame cap from path length is the real limit).
func _walk(path: PackedVector3Array, origin: Vector3, goal: Vector3) -> Dictionary:
    actor.set_physics_process(false)
    actor.global_position = origin + Vector3.UP * .03  # before movement only
    actor.velocity = Vector3.ZERO
    for _settle in 2:
        await get_tree().physics_frame
    var next := 0
    var frames := 0
    var previous := actor.global_position
    var max_step := 0.0
    var deadline := Time.get_ticks_msec() + 60000  # long whole-villa routes; frame cap still applies
    Input.action_press("move_forward")
    actor.set_physics_process(true)
    while next < path.size() and frames < walk_frame_limit and Time.get_ticks_msec() < deadline:
        var delta := path[next] - actor.global_position
        if Vector2(delta.x,delta.z).length() <= .16 and absf(delta.y) <= .26:
            next += 1
            continue
        actor._yaw = atan2(-delta.x,-delta.z)
        actor.rotation.y = actor._yaw
        await get_tree().physics_frame
        frames += 1
        var step := actor.global_position - previous
        max_step = maxf(max_step,Vector2(step.x,step.z).length())
        previous = actor.global_position
    Input.action_release("move_forward")
    actor.set_physics_process(false)
    actor.velocity = Vector3.ZERO
    var diff := actor.global_position - goal
    return {"passed": not path.is_empty() and next == path.size() and Vector2(diff.x,diff.z).length() < .22 and absf(diff.y) < .18,
        "frames":frames,"max_horizontal_step":max_step,"position":actor.global_position,"endpoint_gap":diff.length(),"points_completed":next,"points":path.size()}

static func _length(path: PackedVector3Array) -> float:
    var total := 0.0
    for i in range(1, path.size()):
        total += path[i].distance_to(path[i - 1])
    return total

## Runtime nav must only cross room boundaries where the plan declares a portal.
func _undeclared_crossings(def: RefCounted, path: PackedVector3Array) -> Array:
    var rooms: Array[String] = []
    for i in range(1, path.size()):
        var a := path[i - 1]
        var b := path[i]
        var steps := maxi(1, int(a.distance_to(b) / .2))
        for k in steps + 1:
            var located: Dictionary = def.locate(a.lerp(b, float(k) / steps))
            var room: String = located.get("room_id", "")
            if located.status == "room" and (rooms.is_empty() or rooms[rooms.size() - 1] != room):
                rooms.append(room)
    var bad: Array = []
    for i in range(1, rooms.size()):
        var ok := false
        for ident in def.portals:
            var p: Dictionary = def.portals[ident]
            if (p.from == rooms[i - 1] and p.to == rooms[i]) or (p.to == rooms[i - 1] and p.from == rooms[i]):
                ok = true
        if not ok:
            bad.append(rooms[i - 1] + "->" + rooms[i])
    return bad

func _run() -> void:
    var spec: Dictionary = Builder._json(FullBuilder.SPEC)
    var merged: Dictionary = FullBuilder.definition(spec)
    _ok(merged.ok, "full villa spec merges with living + service definitions")
    if not merged.ok:
        print("[M1-DEF-ERROR] ", merged.error)
        _finish()
        return
    var bad: Dictionary = spec.duplicate(true)
    bad.base_sha256.living = "drift"
    _ok(not FullBuilder.definition(bad).ok, "drifted base spec rejected (regenerate required)")
    bad = spec.duplicate(true)
    bad.doors.pop_back()
    _ok(not FullBuilder.definition(bad).ok, "door portal without physical leaf rejected")
    bad = spec.duplicate(true)
    bad.portals[0].end = [40, 0, 40]
    _ok(not FullBuilder.definition(bad).ok, "portal endpoint outside declared room rejected")
    var def: RefCounted = merged.definition
    # Topology: every room reachable from the front apron through declared portals.
    for room in def.rooms:
        _ok(not def.room_path("exterior.front", room).is_empty(), "graph reaches room from front entrance: " + room)
    var sample: Dictionary = FullBuilder.create(self)
    _ok(sample.ok, "full villa constructs (living + service + north bedroom + M1 grey-box)")
    if not sample.ok:
        print("[M1-BUILD-ERROR] ", sample.error)
        _finish()
        return
    print("[M1-STATS] ", JSON.stringify(sample.m1_stats))
    for ident in spec.remove_base_geometry:
        _ok(sample.nav_region.get_node_or_null(ident + "_Collision") == null, "replaced base collider removed: " + ident)
    _ok(sample.visual.find_child("shell__UpperNorth", true, false) == null, "uncut UpperNorth visual removed")
    _ok(sample.bedroom_visual.get_child_count() >= 8, "north bedroom imported geometry integrated")
    var m1_boxes := 0
    for row in spec.geometry:
        if sample.nav_region.get_node_or_null(String(row.id) + "_Collision") != null and sample.m1_visual.get_node_or_null("m1__" + row.id) != null:
            m1_boxes += 1
    _ok(m1_boxes == spec.geometry.size(), "every grey-box row has visual + collider from the same spec row")
    for _sync in 3:
        await get_tree().physics_frame
    var space := get_world_3d().direct_space_state
    var door_rows: Array = spec.doors.duplicate()
    door_rows.append(spec.bedroom_door)
    for row in door_rows:
        var portal: Dictionary = def.portals[row.portal]
        var door: Door = sample.doors[row.portal]
        var from: Vector3 = Definition.vec3(portal.start)
        var to: Vector3 = Definition.vec3(portal.end)
        var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP, to + Vector3.UP, 4)
        var hit: Dictionary = space.intersect_ray(query)
        _ok(not hit.is_empty() and hit.collider == door._body, "closed leaf blocks its portal: " + row.portal)
        door.swing_open(from)
        for _animation in 30:
            await get_tree().physics_frame
        _ok(door.open_frac > .99 and space.intersect_ray(query).is_empty(), "leaf really opens: " + row.portal)
    # Openings must be physically clear (static world, layer 1) at chest height.
    for ident in def.portals:
        var portal: Dictionary = def.portals[ident]
        if portal.kind != "opening" or not String(ident).begins_with("m1."):
            continue
        var query := PhysicsRayQueryParameters3D.create(Definition.vec3(portal.start) + Vector3.UP, Definition.vec3(portal.end) + Vector3.UP, 1)
        _ok(space.intersect_ray(query).is_empty(), "opening physically clear: " + ident)
    # Re-open base service/living doors too so long mission routes run with every leaf open.
    for ident in sample.doors:
        var door: Door = sample.doors[ident]
        if door.open_frac < .99:
            door.swing_open(Definition.vec3(def.portals[ident].start))
    for _animation in 30:
        await get_tree().physics_frame
    var ready: Dictionary = await FullBuilder.bake(sample.root)
    _ok(ready.ready, "whole villa static source baked; navigation server query-ready")
    print("[M1-NAV] ", ready)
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
    buddy._player = actor
    for ident in def.anchors:
        _ok(_standing(Definition.vec3(def.anchors[ident].position)) == "clear", "true capsule + floor at anchor " + ident)
    var map: RID = get_world_3d().navigation_map
    var only: String = OS.get_environment("M1_ROUTE_FILTER")
    for route in def.data.routes:
        if not only.is_empty():
            var keep := false
            for token in only.split(","):
                keep = keep or String(route.id).contains(token)
            if not keep:
                continue
        for reverse in [false, true]:
            var origin: Vector3 = Definition.vec3(def.anchors[route.to if reverse else route.from].position)
            var goal: Vector3 = Definition.vec3(def.anchors[route.from if reverse else route.to].position)
            var goal_room: String = def.anchors[route.from if reverse else route.to].room
            var path: PackedVector3Array = NavigationServer3D.map_get_path(map, origin, goal, true)
            var ident: String = route.id + (".reverse" if reverse else ".forward")
            _ok(path.size() >= 2 and path[path.size() - 1].distance_to(goal) < .3, "real nav path endpoint: " + ident)
            var leaks: Array = _undeclared_crossings(def, path)
            if not leaks.is_empty():
                print("[M1-LEAK] ", ident, " ", leaks)
            _ok(leaks.is_empty(), "nav path crosses rooms only through declared portals: " + ident)
            if OS.get_environment("M1_PATH_ONLY") == "1":
                continue
            walk_frame_limit = maxi(900, int(_length(path) / .055 * 1.4))
            buddy_frame_limit = walk_frame_limit
            var report: Dictionary = await _walk(path, origin, goal)
            report["path_length"] = _length(path)
            reports.append({"id": ident, "actor": "Player", "result": report})
            executed.append(ident)
            print("[M1-PLAYER] ", ident, " ", report)
            _ok(report.passed, "input-driven Player arrives: " + ident)
            _ok(report.max_horizontal_step <= .18, "no hidden teleport: " + ident)
            _ok(def.locate(actor.global_position).get("room_id", "") == goal_room, "Player in declared target room: " + ident)
            actor.global_position = Vector3(-30, 2, 30)
            for side in [-1.0, 1.0]:
                buddy._avoid_side = side
                var ai: Dictionary = await _walk_buddy(buddy, origin, goal)
                var case: String = ident + (".left" if side < 0 else ".right")
                reports.append({"id": case, "actor": "Buddy", "result": ai})
                ai_executed.append(case)
                print("[M1-BUDDY] ", case, " ", ai)
                _ok(ai.passed, "production Buddy motor arrives: " + case)
                _ok(ai.max_horizontal_step <= .18 and ai.motor_recoveries == 0, "no teleport / unstuck recovery: " + case)
            buddy.global_position = Vector3(-30, 2, -30)
    buddy.free()
    actor.free()
    sample.root.free()
    Effects.level_root = null
    await get_tree().process_frame
    _finish()
