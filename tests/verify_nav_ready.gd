extends Node
## Independent readiness contract; no art-quality or manual-play acceptance.
const Sample = preload("res://scripts/world/level_sample_builder.gd")
var checks := 0
var failed := 0
func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("  OK   " if value else "[FAIL] ", label)
func _ready() -> void:
    _run.call_deferred()
func _fixture(floor_present: bool, configured: bool = true) -> Node3D:
    var root := Node3D.new()
    var nav := NavigationRegion3D.new()
    if configured: Sample.configure_navigation_region(nav)
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.cell_size = .125
    mesh.cell_height = .125
    mesh.agent_height = 1.875
    mesh.agent_radius = .375
    nav.navigation_mesh = mesh
    root.add_child(nav)
    root.set_meta("nav_region", nav)
    if floor_present:
        var floor := StaticBody3D.new()
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = Vector3(8,.2,8)
        shape.shape = box
        floor.position.y = -.1
        floor.add_child(shape)
        nav.add_child(floor)
    add_child(root)
    NavigationServer3D.map_set_cell_size(root.get_world_3d().navigation_map,.125)
    NavigationServer3D.map_set_cell_height(root.get_world_3d().navigation_map,.125)
    return root
func _remove(root: Node3D) -> void:
    if is_instance_valid(root): root.free()
    await get_tree().physics_frame
    await get_tree().process_frame
func _run() -> void:
    var result: Dictionary = await Sample.bake(null)
    _ok(not result.ready and result.reason == "invalid_region_or_budget", "null root rejected")
    var detached := Node3D.new()
    result = await Sample.bake(detached)
    _ok(not result.ready and result.reason == "invalid_region_or_budget", "detached root rejected")
    detached.free()
    var bare := Node3D.new()
    add_child(bare)
    result = await Sample.bake(bare)
    _ok(not result.ready, "missing region rejected")
    result = await Sample.bake(bare,0)
    _ok(not result.ready and result.reason == "invalid_region_or_budget", "nonpositive budget rejected")
    bare.set_meta("nav_region", "not_a_navigation_node")
    result = await Sample.bake(bare)
    _ok(not result.ready and result.reason == "invalid_region_or_budget", "wrong-type region rejected without engine cast error")
    var null_mesh := NavigationRegion3D.new()
    bare.add_child(null_mesh);bare.set_meta("nav_region",null_mesh)
    result = await Sample.bake(bare)
    _ok(not result.ready and result.reason == "invalid_region_or_budget", "missing navigation mesh rejected")
    await _remove(bare)
    var root := _fixture(true,false)
    var nav: NavigationRegion3D = root.get_meta("nav_region")
    result = await Sample.bake(root)
    _ok(not result.ready and result.reason == "region_async_iteration_not_configured", "late/unconfigured region iteration is not silently repaired")
    _ok(NavigationServer3D.region_get_use_async_iterations(nav.get_rid()), "rejected region configuration remains unchanged")
    await _remove(root)
    root = _fixture(true)
    nav = root.get_meta("nav_region")
    var map := nav.get_navigation_map()
    var map_async_before := NavigationServer3D.map_get_use_async_iterations(map)
    NavigationServer3D.map_force_update(map)
    _ok(not NavigationServer3D.region_get_use_async_iterations(nav.get_rid()), "per-region configuration was committed before baking")
    _ok(not Sample.navigation_status(nav).queryable, "initial empty server iteration is not ready")
    nav.enabled = false
    result = await Sample.bake(root)
    _ok(not result.ready and result.reason == "disabled_region", "disabled region rejected")
    _ok(not nav.enabled, "readiness never silently enables a region")
    nav.enabled = true
    result = await Sample.bake(root)
    _ok(result.ready, "real asynchronous collider bake becomes queryable")
    _ok(result.get("polygons",0) > 0, "real baked polygon count positive")
    _ok(result.reason == "queryable", "readiness requires actual query proof")
    var state: Dictionary = result.get("diagnostics",{})
    _ok(state.get("region_iteration",0) > 0, "region iteration—not only map iteration—committed")
    _ok(state.get("map_iteration",0) > 0, "map iteration committed")
    _ok(state.get("sample_owner","") == state.get("expected_owner","missing"), "sample owned by this region, not an old scene")
    _ok(state.get("sample_distance",-1) >= 0 and state.get("sample_distance",-1) <= .05, "original 5cm surface tolerance not relaxed")
    _ok(not state.get("region_async_iterations",true), "only local region iteration is synchronous")
    _ok(state.get("map_async_iterations") == map_async_before, "map iteration configuration unchanged")
    _ok(NavigationServer3D.map_get_closest_point_owner(map,Vector3(0,.125,0)) == nav.get_rid(), "independent floor-center query reaches the intended region")
    await _remove(root)
    root = _fixture(false)
    nav = root.get_meta("nav_region")
    result = await Sample.bake(root)
    _ok(not result.ready and result.reason == "empty_bake", "empty real collider bake cannot pass")
    _ok(nav.navigation_mesh.get_polygon_count() == 0, "empty bake not replaced with invented geometry")
    _ok(not result.get("diagnostics",{}).get("queryable",true), "empty server iteration does not certify readiness")
    await _remove(root)
    root = _fixture(true)
    nav = root.get_meta("nav_region");map = nav.get_navigation_map()
    NavigationServer3D.map_set_active(map,false)
    result = await Sample.bake(root)
    _ok(not result.ready and result.reason == "inactive_map", "inactive map rejected")
    _ok(not NavigationServer3D.map_is_active(map), "readiness never silently activates the world map")
    NavigationServer3D.map_set_active(map,true)
    await _remove(root)
    root = _fixture(true)
    root.queue_free()
    result = await Sample.bake(root)
    _ok(not result.ready and result.reason == "cancelled", "scene removal cancels readiness without accessing freed nodes")
    _ok(not is_instance_valid(root), "cancellation fixture really removed its physical root")
    print("[NAV-READY] checks=%d failed=%d" % [checks,failed])
    get_tree().quit(failed)
