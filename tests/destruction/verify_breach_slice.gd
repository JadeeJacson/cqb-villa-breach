extends Node3D
## freight 双房间破坏切片：真爆炸事件 → 面板开口 → navmesh 重烘焙 → 路径缩短。

const FreightMap = preload("res://scripts/tdm/freight_map.gd")
const NavigationReady = preload("res://scripts/world/legacy_navigation_ready.gd")
const BreachWiring = preload("res://scripts/destruction/breach_wiring.gd")

var checks := 0
var failed := 0
var game: Node3D


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func wait_frames(count: int) -> void:
    for frame in count:
        await get_tree().physics_frame


func crossing_blocked() -> bool:
    var query := PhysicsRayQueryParameters3D.create(Vector3(-1.0, 1.5, 0), Vector3(1.0, 1.5, 0), 1)
    return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func route(from: Vector3, to: Vector3) -> Dictionary:
    var rid: RID = game.nav.get_navigation_map()
    var path := NavigationServer3D.map_get_path(rid, from, to, false)
    var length := 0.0
    for index in range(1, path.size()):
        length += path[index - 1].distance_to(path[index])
    var gap := INF if path.is_empty() else path[path.size() - 1].distance_to(to)
    return {"length": length, "gap": gap, "points": path.size()}


func wait_for_rebake(previous: int) -> bool:
    for frame in 600:
        await get_tree().physics_frame
        var status: Dictionary = game.destruction_status()
        if int(status.rebakes) > previous and not bool(status.rebake_pending):
            var ready: Dictionary = await NavigationReady.wait_queryable(game.nav, 5000)
            await wait_frames(2)
            NavigationServer3D.map_force_update(game.nav.get_navigation_map())
            return bool(ready.get("ready", false))
    return false


func run() -> void:
    game = FreightMap.new()
    add_child(game)
    var result: Dictionary = await game.initialize()
    check(bool(result.get("ready", false)), "freight initializes with breach rooms: " + str(result.get("reason", "")))
    if not bool(result.get("ready", false)):
        _complete()
        return
    check(game.destruction_status().panels == 2, "two destructible panels form the room partition")
    check(BreachWiring.enabled, "freight explicitly enables breach wiring")
    check(crossing_blocked(), "intact partition blocks the direct room crossing")
    var rid: RID = game.nav.get_navigation_map()
    var west := NavigationServer3D.map_get_closest_point(rid, Vector3(-2.5, 0, 0))
    var east := NavigationServer3D.map_get_closest_point(rid, Vector3(2.5, 0, 0))
    var before: Dictionary = route(west, east)
    check(before.points >= 2 and before.gap < 0.1, "both rooms are reachable before breach")
    check(before.length > 8.0, "intact partition forces a route around the outer doors")

    EventBus.explosion.emit(Vector3(0, 0.2, 0), false)
    check(await wait_for_rebake(0), "panel change requests and completes a real nav rebake")
    var opened: Dictionary = route(west, east)
    check(not crossing_blocked(), "blast opens a physical ray corridor between rooms")
    check(game.destruction_status().missing_area > 0.0, "freight records missing panel area")
    check(opened.points >= 2 and opened.gap < 0.1, "opened rooms remain connected end to end")
    check(opened.length < before.length and opened.length < 8.0 and opened.length < before.length * 0.3,
        "navmesh uses the new opening instead of the old outer route")
    check(game.destruction_status().opening_registered, "breach registers a hearing opening edge")
    check(BreachWiring.openings.size() == 1, "one logical opening is registered for the two rooms")

    EventBus.explosion.emit(Vector3(0, 0.2, 0), false)
    for frame in 120:
        await get_tree().physics_frame
        if int(BreachWiring.rebakes) > 0:
            break
    game.reset_destruction()
    check(await wait_for_rebake(0), "destruction changes during a rebake are not lost")
    var restored: Dictionary = route(west, east)
    check(crossing_blocked(), "reset restores the physical partition")
    check(restored.length > 8.0 and restored.gap < 0.1,
        "reset navigation returns to the outer-door route")
    check(game.destruction_status().missing_area == 0.0, "reset clears the destruction ledger")
    game.queue_free()
    await wait_frames(2)
    _complete()


func _complete() -> void:
    print("[BREACH-SLICE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
