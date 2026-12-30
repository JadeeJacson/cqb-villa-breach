extends Node3D
## Independent physical fixtures: audit conclusions must match actual body clearance and route endpoints.
const NavContract = preload("res://tests/support/nav_audit_contract.gd")

class QuietProbe extends "res://tests/probe_map_audit.gd":
    func _ready() -> void:
        pass
    func _fatal(message: String) -> void:
        # Expected negative fixture; keep evidence without emitting a false external failure line.
        _fatal_errors.append(message)

var _checks := 0
var _errors := 0

func _ready() -> void:
    _run.call_deferred()

func _ok(good: bool, label: String) -> void:
    _checks += 1
    if not good:
        _errors += 1
    print("  OK   " if good else "[FAIL] ", label)

func _box(at: Vector3, size: Vector3) -> void:
    var body := StaticBody3D.new()
    body.position = at
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collider.shape = shape
    body.add_child(collider)
    add_child(body)

func _region(x: float) -> NavigationRegion3D:
    var region := NavigationRegion3D.new()
    var mesh := NavigationMesh.new()
    mesh.set_vertices(PackedVector3Array([
        Vector3(x - 4, 0.1, -4), Vector3(x + 4, 0.1, -4),
        Vector3(x + 4, 0.1, 4), Vector3(x - 4, 0.1, 4),
    ]))
    mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
    region.navigation_mesh = mesh
    add_child(region)
    return region

func _is_clear(result: Variant) -> bool:
    if result is Dictionary:
        return result.get("status", "") == "clear"
    # Historical API: [] conflated 'no floor found' with 'can stand'. Keep red evidence executable.
    return result is Array and result.is_empty()

func _run() -> void:
    _box(Vector3(0, -0.25, 0), Vector3(10, 0.5, 10))
    _box(Vector3(2, 1.9, 0), Vector3(1, 0.28, 1))  # Ceiling underside 1.76 m.
    var first := _region(0)
    var second := _region(24)
    var probe := QuietProbe.new()
    add_child(probe)
    var player := Player.new()
    player.position = Vector3(-3, 0, -3)
    add_child(player)
    player.set_physics_process(false)
    player.set_process(false)
    for _sync in 3:
        await get_tree().physics_frame
    var first_ready := await NavContract.wait_for_region(first, 1000)
    var second_ready := await NavContract.wait_for_region(second, 1000)
    _ok(first_ready["ready"] and second_ready["ready"], "fixtures wait for actual server ownership, not a fixed frame count")
    var map := get_world_3d().navigation_map
    NavigationServer3D.map_force_update(map)
    var sp := get_world_3d().direct_space_state
    var same := Vector3.ZERO + Vector3.UP * 0.1
    _ok(probe._reachable(map, same, same, 0.05), "already at a valid destination is reachable (same location)")
    _ok(probe._reachable(map, same, Vector3(-2, 0.1, 0), 0.05), "connected fixture gives a complete path")
    _ok(not probe._reachable(map, same, Vector3(24, 0.1, 0), 0.05), "disconnected fixture is not reachable")
    _ok(not _is_clear(probe._fit_at(sp, Vector3(50, 0, 50))), "no supporting floor is not a clear standing point")
    _ok(is_equal_approx(probe.PLAYER_H, player._capsule_shape.height), "audit height matches the instantiated standing player collider")
    _ok(not _is_clear(probe._fit_at(sp, Vector3(2, 0, 0))), "1.76 m ceiling blocks the real 1.8 m standing body")
    _ok(not probe._nav_origin(sp, Vector3(14, 0, 0)).is_finite(), "invalid entry cannot silently teleport the audit origin to another area")
    _ok(not probe._nav_origin(sp, Vector3(24, 0.1, 0)).is_finite(), "navigation polygon without physical support cannot validate the entry")
    _ok(probe._fatal_errors.size() == 2, "invalid entries are recorded as explicit fixture failures")
    _ok(not probe._reachable(map, Vector3(14, 0.1, 0), Vector3(24, 0.1, 0), 0.05),
        "path endpoint success cannot hide an off-mesh starting point")
    _ok(NavContract.route(RID(), same, same, 0.05)["status"] == "not_ready", "invalid map is not classified as disconnected")
    _ok(NavContract.route(map, Vector3.INF, same, 0.05)["status"] == "invalid_input", "nonfinite query rejected before native call")
    var cases := [
        [PackedVector3Array([same]), same, same, 0.0, "reachable", "one-point path can complete a zero-distance request"],
        [PackedVector3Array(), same, same, 0.1, "no_path", "empty path never passes, even at goal"],
        [PackedVector3Array([same]), same, Vector3(1, 0.1, 0), 0.1, "partial", "one point far from goal is incomplete"],
        [PackedVector3Array([same, Vector3(1, 0.1, 0)]), Vector3(-1, 0.1, 0), Vector3(1, 0.1, 0), 0.1, "partial", "wrong starting endpoint fails independently of goal"],
        [PackedVector3Array([same, Vector3.INF]), same, same, 0.1, "invalid_path", "nonfinite path point is explicit invalid data"],
        [PackedVector3Array([same]), Vector3(NAN, 0, 0), same, 0.1, "invalid_input", "NaN origin is not reachability evidence"],
        [PackedVector3Array([same]), same, same, -0.1, "invalid_input", "negative tolerance rejected"],
        [PackedVector3Array([same]), same, same, INF, "invalid_input", "infinite tolerance cannot accept everything"],
        [PackedVector3Array([same, Vector3(1, 0.1, 0)]), same, Vector3(1, 0.1, 0), 0.1, "reachable", "both endpoints complete"],
    ]
    for sample in cases:
        var result := NavContract.inspect_path(sample[0], sample[1], sample[2], sample[3])
        _ok(result["status"] == sample[4], sample[5])
    var off_tree := NavigationRegion3D.new()
    var absent := await NavContract.wait_for_region(off_tree, 20)
    _ok(not absent["ready"] and absent["reason"] == "invalid_region_or_budget", "off-tree region fails immediately")
    off_tree.free()
    var empty := NavigationRegion3D.new()
    empty.navigation_mesh = NavigationMesh.new()
    add_child(empty)
    var empty_result := await NavContract.wait_for_region(empty, 20)
    _ok(not empty_result["ready"] and empty_result["reason"] == "timeout_bake", "empty mesh has bounded explicit failure")
    empty.free()
    var disabled := _region(48)
    disabled.enabled = false
    var disabled_result := await NavContract.wait_for_region(disabled, 20)
    _ok(not disabled_result["ready"], "disabled region cannot be ready")
    disabled.free()
    var translated := _region(0)
    translated.position = Vector3(48, 0, 8)
    var translated_ready := await NavContract.wait_for_region(translated, 1000)
    _ok(translated_ready["ready"], "readiness samples world-space coordinates of a translated region")
    set_meta("nav_region", translated)
    probe._gather_nav_points(self)
    var world_vertex: Vector3 = translated.global_transform * translated.navigation_mesh.get_vertices()[0]
    _ok(not probe._nav_pts.is_empty() and probe._nav_pts[0].distance_to(world_vertex) < 0.001,
        "audit vertices are transformed to world space rather than assuming identity")
    _ok(_is_clear(probe._fit_at(sp, Vector3(-2, 0, 0))), "supported unobstructed standing point remains clear")
    player.free()
    probe.free()
    print("[AUDIT-CONTRACT] checks=%d failed=%d" % [_checks, _errors])
    get_tree().quit(mini(_errors, 1))
