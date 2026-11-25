extends Node3D
## Original coastal feeder vessel "MERIDIAN / 07"; no external game assets.
## Caller adds this node to the tree, then awaits initialize() before spawning.
## GDScript coroutines use `func` + `await` (there is no `async func` keyword).
## Coordinates are feet positions: blue at +Z facing -Z, orange/red at -Z.

const SampleBuilder = preload("res://scripts/world/level_sample_builder.gd")
const NavigationReady = preload("res://scripts/world/legacy_navigation_ready.gd")
const DepotArt = preload("res://scripts/world/depot_reset/art.gd")
const PaintShader = preload("res://scripts/tdm/cargo_surface.gdshader")
const SeaShader = preload("res://scripts/tdm/cargo_sea.gdshader")
const RECIPE_PATH := "res://data/art/depot_reset_recipes.json"
const DECK_SIZE := Vector2(28.0, 56.0)
const CAPSULE_RADIUS := 0.34
const CAPSULE_HEIGHT := 1.8
const FOOT_CLEARANCE := 0.05
const BAKE_BUDGET_MS := 15000
const QUERY_BUDGET_MS := 6000
const CONTRACT_BUDGET_MS := 6000
# Includes door hardware/corner fittings, not just the 2.5 x 2.6 x 6 m shell.
const CONTAINER_ENVELOPE := Vector3(2.72, 2.6, 6.32)
const CONTAINERS := [
    {"at": Vector3(0, 0, 10), "yaw": PI * 0.5, "paint": "cargo_sand", "id": "MRDN 041 207"},
    {"at": Vector3(0, 0, -10), "yaw": -PI * 0.5, "paint": "cargo_sand", "id": "MRDN 041 218"},
    {"at": Vector3(-6, 0, -3.5), "yaw": 0.0, "paint": "cargo_teal", "id": "MRDN 062 431"},
    {"at": Vector3(6, 0, 3.5), "yaw": PI, "paint": "cargo_teal", "id": "MRDN 062 442"},
    {"at": Vector3(-9.5, 0, 10.5), "yaw": 0.0, "paint": "cargo_rust", "id": "MRDN 083 705"},
    {"at": Vector3(9.5, 0, -10.5), "yaw": PI, "paint": "cargo_rust", "id": "MRDN 083 716"},
]
const CRATES := [
    {"at": Vector3(0, 0, 0), "size": Vector3(2.8, 1.05, 2.4)},
    {"at": Vector3(0, 0, 15), "size": Vector3(3.0, 1.05, 1.5)},
    {"at": Vector3(0, 0, -15), "size": Vector3(3.0, 1.05, 1.5)},
]

var nav: NavigationRegion3D
var _visuals: Node3D
var _materials: Dictionary = {}
var _meshes: Dictionary = {}
var _batches: Dictionary = {}
var _recipe_size := Vector3.ZERO
var _started := false
var _result: Dictionary = {}
var _label_count := 0


func initialize() -> Dictionary:
    if _started:
        if _result.is_empty():
            return {"ready": false, "reason": "initialization_in_progress"}
        if bool(_result.get("ready", false)):
            if not is_instance_valid(nav) or not nav.is_inside_tree() or not nav.enabled:
                return {"ready": false, "reason": "region_no_longer_available"}
            if nav.navigation_mesh == null or not SampleBuilder.navigation_status(nav).queryable:
                return {"ready": false, "reason": "region_no_longer_queryable"}
        return _result.duplicate(true)
    if not is_inside_tree():
        return {"ready": false, "reason": "map_not_in_tree"}
    _started = true
    var recipe_result := _read_container_recipe()
    if not recipe_result.ready:
        return _finish(recipe_result)
    _make_materials()
    _make_meshes()
    _visuals = Node3D.new()
    _visuals.name = "CargoVisuals"
    _visuals.set_meta("visual_only", true)
    add_child(_visuals)
    # Configure BEFORE mesh assignment or entering the shared World3D map.
    nav = NavigationRegion3D.new()
    SampleBuilder.configure_navigation_region(nav)
    nav.name = "CargoNavigation"
    var mesh := NavigationMesh.new()
    var map_rid := get_world_3d().navigation_map
    if not map_rid.is_valid():
        nav.free()
        return _finish({"ready": false, "reason": "invalid_world_navigation_map"})
    # Match this world's voxel units without mutating any shared map settings.
    mesh.cell_size = NavigationServer3D.map_get_cell_size(map_rid)
    mesh.cell_height = NavigationServer3D.map_get_cell_height(map_rid)
    mesh.agent_radius = ceilf(CAPSULE_RADIUS / mesh.cell_size) * mesh.cell_size
    mesh.agent_height = ceilf(CAPSULE_HEIGHT / mesh.cell_height) * mesh.cell_height
    mesh.edge_max_error = 0.5
    mesh.detail_sample_distance = 1.0
    mesh.detail_sample_max_error = 0.2
    mesh.agent_max_climb = maxf(0.2, mesh.cell_height)
    mesh.agent_max_slope = 35.0
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.filter_ledge_spans = true
    mesh.filter_walkable_low_height_spans = true
    nav.navigation_mesh = mesh
    add_child(nav)
    set_meta("nav_region", nav)
    set_meta("cargo_recipe", RECIPE_PATH + ":shipping_container")
    _build_ship()
    _build_deck_markings()
    _build_base(0)
    _build_base(1)
    for entry in CONTAINERS:
        _build_container(entry)
    for index in CRATES.size():
        _build_crate(CRATES[index].at, CRATES[index].size, index)
    _build_side_platform(-1.0)
    _build_side_platform(1.0)
    _build_deck_props()
    _build_deck_lamps()
    _build_horizon()
    _build_lighting()
    _flush_batches()
    var tree := get_tree()
    await tree.physics_frame
    if not _construction_alive():
        return _finish({"ready": false, "reason": "cancelled_before_bake"})
    if not nav.enabled or nav.navigation_mesh == null:
        return _finish({"ready": false, "reason": "disabled_or_missing_navigation"})
    # 冲刷排队的 construction 命令再读服务器真值：region 的 sync 设置
    # （configure_navigation_region 里 region_set_use_async_iterations(false)）是排队命令，
    # 从菜单转场进来时地图已被主场景激活、异步迭代在途，一帧不够落库——
    # 不 force_update 会把未落库的旧值读成 region_async_iteration_not_configured 误杀进图。
    # 与 SampleBuilder.bake() 同款姿势（_scratch/probe_tdm/probe_nav 两路对照实证）。
    NavigationServer3D.map_force_update(nav.get_navigation_map())
    if NavigationServer3D.region_get_use_async_iterations(nav.get_rid()):
        return _finish({"ready": false, "reason": "region_async_iteration_not_configured"})
    if not NavigationServer3D.map_is_active(nav.get_navigation_map()):
        return _finish({"ready": false, "reason": "inactive_navigation_map"})
    var completion := {"done": false}
    var finished: Callable = func() -> void: completion.done = true
    nav.bake_finished.connect(finished, CONNECT_ONE_SHOT)
    var began := Time.get_ticks_msec()
    nav.bake_navigation_mesh(true)
    while not completion.done and Time.get_ticks_msec() - began < BAKE_BUDGET_MS:
        await tree.physics_frame
        if not _construction_alive():
            _disconnect_bake(finished)
            return _finish({"ready": false, "reason": "cancelled_during_bake"})
    _disconnect_bake(finished)
    if not completion.done:
        return _finish({"ready": false, "reason": "bake_timeout"})
    if nav.navigation_mesh == null or nav.navigation_mesh.get_polygon_count() == 0:
        return _finish({"ready": false, "reason": "empty_baked_mesh"})
    var query_result: Dictionary = await NavigationReady.wait_queryable(nav, QUERY_BUDGET_MS)
    if not bool(query_result.get("ready", false)):
        return _finish(query_result)
    if not _construction_alive():
        return _finish({"ready": false, "reason": "cancelled_after_navigation_sync"})
    # 网格边合并是多步的：刚 queryable 就连续查询，可能读到合并前后两份几何
    # （实测双次 map_get_closest_point 不幂等 0.05→0.3，anchor_off_navigation 误杀）。
    # 沉降两帧 + 冲刷排队命令，再跑点位契约（_scratch/probe_tdm/probe_snap 实证）。
    await tree.physics_frame
    await tree.physics_frame
    NavigationServer3D.map_force_update(nav.get_navigation_map())
    var contract: Dictionary = await _validate_playable_points()
    if not contract.ready:
        return _finish(contract)
    preload("res://scripts/tdm/tdm_breakables.gd").place(self, "cargo")
    return _finish({"ready": true, "reason": "queryable", "polygons": nav.navigation_mesh.get_polygon_count(),
        "checked_points": contract.checked_points, "checked_paths": contract.checked_paths})


func spawn_points(team: int) -> Array[Vector3]:
    var points: Array[Vector3] = []
    if team != 0 and team != 1:
        return points
    # Eight separated candidates behind the 14.2 m wide opaque blast screen.
    # The caller owns occupancy selection and any temporary spawn protection.
    var turn := 1.0 if team == 0 else -1.0
    for z in [24.0, 26.0]:
        for x in [-5.4, -1.8, 1.8, 5.4]:
            points.append(to_global(Vector3(x * turn, FOOT_CLEARANCE, z * turn)))
    return points


func route_points(team: int, lane: int) -> Array[Vector3]:
    var result: Array[Vector3] = []
    if (team != 0 and team != 1) or lane < 0 or lane > 2:
        return result
    var points: Array[Vector3] = []
    match lane:
        0:
            # Port loop: the raised stretch has two 3 m long / 4.05 m wide ramps.
            points = [Vector3(-7, 0, 15.5), Vector3(-12, 0, 15.5), Vector3(-12, 0, 6),
                Vector3(-11.8, 0, 4.8), Vector3(-11.8, 1, 1.5), Vector3(-11.8, 1, -1.5),
                Vector3(-11.8, 0, -4.8), Vector3(-11.8, 0, -11.5), Vector3(-7.8, 0, -13.5),
                Vector3(-8.6, 0, -8), Vector3(-8.6, 0, 3.5), Vector3(-6, 0, 7), Vector3(-5.7, 0, 14)]
        1:
            # Central figure-eight gives alternate peeks, not a march into spawn.
            points = [Vector3(-4.8, 0, 14), Vector3(-4.8, 0, 11), Vector3(-3.8, 0, 6.5),
                Vector3(-2.8, 0, 3), Vector3(-2.8, 0, -3), Vector3(0, 0, -6),
                Vector3(4.8, 0, -6), Vector3(4.8, 0, -14), Vector3(4.8, 0, -6),
                Vector3(2.8, 0, -3), Vector3(2.8, 0, 3), Vector3(0, 0, 6), Vector3(-4.8, 0, 6)]
        2:
            # Starboard loop; offset first goal remains reachable from the south.
            points = [Vector3(7.8, 0, 13.5), Vector3(11.8, 0, 11.5), Vector3(11.8, 0, 4.8),
                Vector3(11.8, 1, 1.5), Vector3(11.8, 1, -1.5), Vector3(11.8, 0, -4.8),
                Vector3(12, 0, -6), Vector3(12, 0, -15.5), Vector3(7, 0, -15.5),
                Vector3(5.7, 0, -14), Vector3(6, 0, -7), Vector3(8.6, 0, -3.5), Vector3(8.6, 0, 8)]
    var turn := 1.0 if team == 0 else -1.0
    for point in points:
        result.append(to_global(Vector3(point.x * turn, point.y + FOOT_CLEARANCE, point.z * turn)))
    return result


## 硬点轮换位（P1）：取航路契约点上的开阔段（左舷/中段/右舷南段），
## 零点不压货箱实体（旧值 0,0,0 落在货箱里，导航吸附会被拒）。
func hardpoint_points() -> Array[Vector3]:
    return [Vector3(-6, 0, 7), Vector3(0, 0, -6), Vector3(7, 0, -15.5)]


func overview_transform() -> Transform3D:
    var eye := to_global(Vector3(35, 43, 46))
    var target := to_global(Vector3(0, 0.5, 0))
    return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)


func _finish(value: Dictionary) -> Dictionary:
    _result = value.duplicate(true)
    return _result.duplicate(true)


func _construction_alive() -> bool:
    return is_inside_tree() and not is_queued_for_deletion() and is_instance_valid(nav) and nav.is_inside_tree()


func _disconnect_bake(callback: Callable) -> void:
    if is_instance_valid(nav) and nav.bake_finished.is_connected(callback):
        nav.bake_finished.disconnect(callback)


func _read_container_recipe() -> Dictionary:
    if not FileAccess.file_exists(RECIPE_PATH):
        return {"ready": false, "reason": "missing_shipping_container_recipe"}
    var parser := JSON.new()
    var error := parser.parse(FileAccess.get_file_as_string(RECIPE_PATH))
    if error != OK or not parser.data is Dictionary:
        return {"ready": false, "reason": "invalid_shipping_container_recipe_json"}
    var kinds: Dictionary = parser.data.get("kinds", {})
    var entry: Dictionary = kinds.get("shipping_container", {})
    var size: Array = entry.get("size", [])
    if size.size() != 3 or not entry.has("parts"):
        return {"ready": false, "reason": "invalid_shipping_container_recipe_shape"}
    _recipe_size = Vector3(float(size[0]), float(size[1]), float(size[2]))
    if not _recipe_size.is_equal_approx(Vector3(2.5, 2.6, 6.0)):
        return {"ready": false, "reason": "shipping_container_recipe_dimensions_changed"}
    return {"ready": true, "reason": "recipe_loaded"}


func _validate_playable_points() -> Dictionary:
    # This is a startup geometry contract, not an assertion of completed gameplay.
    # The .05 m server/endpoint tolerance is retained. Voxel-height quantization
    # is considered ONLY when projecting a feet anchor onto the baked surface.
    var map_rid := nav.get_navigation_map()
    var shape := CapsuleShape3D.new()
    shape.radius = CAPSULE_RADIUS
    shape.height = CAPSULE_HEIGHT
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = shape
    query.collision_mask = 1
    query.collide_with_areas = false
    query.margin = 0.005
    var space := get_world_3d().direct_space_state
    var began := Time.get_ticks_msec()
    var checked_points := 0
    var checked_paths := 0
    for team in 2:
        var spawns := spawn_points(team)
        var lists: Array = [spawns, route_points(team, 0), route_points(team, 1), route_points(team, 2)]
        var origin := NavigationServer3D.map_get_closest_point(map_rid, spawns[0])
        for list_index in lists.size():
            var points: Array = lists[list_index]
            var snapped: Array[Vector3] = []
            for index in points.size():
                if Time.get_ticks_msec() - began >= CONTRACT_BUDGET_MS:
                    return {"ready": false, "reason": "point_contract_timeout"}
                var point: Vector3 = points[index]
                var tag := "team_%d_list_%d_point_%d" % [team, list_index, index]
                query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * CAPSULE_HEIGHT * 0.5)
                if not space.intersect_shape(query, 1).is_empty():
                    return {"ready": false, "reason": "capsule_blocked:" + tag}
                var owner := NavigationServer3D.map_get_closest_point_owner(map_rid, point)
                if owner != nav.get_rid():
                    return {"ready": false, "reason": "wrong_nav_owner:" + tag}
                var projected := NavigationServer3D.map_get_closest_point(map_rid, point)
                var horizontal := Vector2(projected.x - point.x, projected.z - point.z).length()
                if horizontal > 0.05 or absf(projected.y - point.y) > nav.navigation_mesh.cell_height * 2.0 + 0.05:
                    return {"ready": false, "reason": "anchor_off_navigation:" + tag}
                snapped.append(projected)
                var path := NavigationServer3D.map_get_path(map_rid, origin, projected, true, nav.navigation_layers)
                if not _path_reaches(path, origin, projected):
                    return {"ready": false, "reason": "anchor_unreachable:" + tag}
                checked_points += 1
                checked_paths += 1
                if checked_points % 8 == 0:
                    await get_tree().physics_frame
                    if not _construction_alive():
                        return {"ready": false, "reason": "cancelled_during_point_contract"}
            if list_index == 0:
                continue
            # Include closing edge, not just consecutive targets on the first lap.
            for index in snapped.size():
                var a := snapped[index]
                var b := snapped[(index + 1) % snapped.size()]
                var path := NavigationServer3D.map_get_path(map_rid, a, b, true, nav.navigation_layers)
                if not _path_reaches(path, a, b):
                    return {"ready": false, "reason": "broken_loop:team_%d_lane_%d_edge_%d" % [team, list_index - 1, index]}
                checked_paths += 1
    return {"ready": true, "reason": "points_connected", "checked_points": checked_points, "checked_paths": checked_paths}


func _path_reaches(path: PackedVector3Array, from: Vector3, target: Vector3) -> bool:
    return not path.is_empty() and path[0].distance_to(from) <= 0.05 and path[path.size() - 1].distance_to(target) <= 0.05


func _make_materials() -> void:
    # Reuse the depot's industrial material resources without editing shared ones.
    for key in ["steel", "zinc", "yellow", "rubber", "paper", "white", "dark", "lens"]:
        _materials[key] = DepotArt.mat(key)
    _paint("deck", Color("697778"), 0.85, 0.32, 0.30)
    _paint("hull", Color("35474c"), 0.8, 0.4, 0.45)
    _paint("waterline", Color("794634"), 0.88, 0.20, 0.4)
    _paint("cargo_teal", Color("477c77"), 0.72, 0.38, 0.30)
    _paint("cargo_rust", Color("9b6249"), 0.78, 0.30, 0.33)
    _paint("cargo_sand", Color("b1aa8c"), 0.78, 0.30, 0.28)
    _paint("blue", Color("285c87"), 0.72, 0.32, 0.1)
    _paint("orange", Color("c07637"), 0.72, 0.32, 0.1)
    _paint("wood", Color("8d704e"), 0.9, 0.0, 0.15, true)
    _paint("wood_light", Color("b0956a"), 0.88, 0.0, 0.15, true)
    var window := StandardMaterial3D.new()
    window.albedo_color = Color("37545e")
    window.metallic = 0.45
    window.roughness = 0.24
    _materials["window"] = window
    var island := StandardMaterial3D.new()
    island.albedo_color = Color("728883")
    island.roughness = 1.0
    _materials["island"] = island
    var water := ShaderMaterial.new()
    water.shader = SeaShader
    _materials["sea"] = water


func _paint(key: String, color: Color, roughness: float, metallic: float, wear: float, timber: bool = false) -> void:
    var material := ShaderMaterial.new()
    material.shader = PaintShader
    material.set_shader_parameter("base_color", color)
    material.set_shader_parameter("surface_roughness", roughness)
    material.set_shader_parameter("surface_metallic", metallic)
    material.set_shader_parameter("weathering", wear)
    material.set_shader_parameter("timber", timber)
    _materials[key] = material


func _make_meshes() -> void:
    var box := BoxMesh.new()
    box.size = Vector3.ONE
    _meshes["box"] = box
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = 1.0
    cylinder.bottom_radius = 1.0
    cylinder.height = 1.0
    cylinder.radial_segments = 12
    cylinder.rings = 1
    _meshes["cylinder"] = cylinder
    var cone := CylinderMesh.new()
    cone.top_radius = 0.16
    cone.bottom_radius = 1.0
    cone.height = 1.0
    cone.radial_segments = 9
    cone.rings = 1
    _meshes["cone"] = cone
    # Unit wedge: +Z is the low end, -Z the high end. One shared render mesh.
    var vertices := _ramp_vertices()
    var faces := [0, 1, 2, 0, 2, 3, 4, 7, 6, 4, 6, 5, 0, 4, 5, 0, 5, 1,
        3, 2, 6, 3, 6, 7, 0, 3, 7, 0, 7, 4, 1, 5, 6, 1, 6, 2]
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for face in range(0, faces.size(), 3):
        var a := vertices[faces[face]]
        var b := vertices[faces[face + 2]]
        var c := vertices[faces[face + 1]]
        # Godot uses clockwise fronts; normals point opposite the vertex cross.
        var normal := (c - a).cross(b - a).normalized()
        for vertex in [a, b, c]:
            surface.set_normal(normal)
            surface.set_uv(Vector2(vertex.x, vertex.z))
            surface.add_vertex(vertex)
    _meshes["ramp"] = surface.commit()


func _ramp_vertices() -> PackedVector3Array:
    return PackedVector3Array([Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5),
        Vector3(0.5, 1, -0.5), Vector3(-0.5, 1, -0.5),
        Vector3(-0.5, -0.15, 0.5), Vector3(0.5, -0.15, 0.5),
        Vector3(0.5, -0.15, -0.5), Vector3(-0.5, -0.15, -0.5)])


func _build_ship() -> void:
    _solid_box("MainDeck", Vector3(DECK_SIZE.x, 0.45, DECK_SIZE.y), Vector3(0, -0.225, 0), "deck")
    # The 3 m high cargo bulwarks are actual opaque shot/player blockers. With
    # platforms capped at 1 m, no low rail or decorative gap leads into the sea.
    for side in [-1.0, 1.0]:
        _solid_box("Bulwark", Vector3(0.5, 3.0, 56.5), Vector3(side * 14, 1.5, 0), "hull")
        _vbox(Vector3(0.56, 0.12, 56.6), Vector3(side * 14, 3.02, 0), "yellow")
        _vbox(Vector3(0.09, 0.16, 56), Vector3(side * 13.73, 1.15, 0), "zinc")
        for z in range(-26, 28, 4):
            _vbox(Vector3(0.12, 2.82, 0.14), Vector3(side * 13.71, 1.45, z), "steel")
            for y in [0.25, 2.7]:
                _cylinder(Vector3(side * 13.63, y, z), 0.045, 0.035, "zinc", Basis(Vector3.FORWARD, PI * 0.5))
    for end in [-1.0, 1.0]:
        _solid_box("EndBulkhead", Vector3(28, 3.0, 0.5), Vector3(0, 1.5, end * 28), "hull")
        _vbox(Vector3(28.1, 0.12, 0.6), Vector3(0, 3.02, end * 28), "yellow")
    # Below-deck hull plus tapered bow/stern sections beyond the sealed arena.
    _vbox(Vector3(28.45, 1.65, 56.5), Vector3(0, -1.05, 0), "hull")
    _vbox(Vector3(26.2, 1.55, 55.6), Vector3(0, -2.5, 0), "waterline")
    for end in [-1.0, 1.0]:
        for step in 4:
            _vbox(Vector3(26.4 - step * 4.8, 2.6, 1.8), Vector3(0, -1.7, end * (28.7 + step * 1.35)), "hull")
    for side in [-1.0, 1.0]:
        _vbox(Vector3(0.28, 0.65, 48), Vector3(side * 14.3, -0.75, 0), "rubber")
    _label("MERIDIAN  /  07", Vector3(14.32, -0.55, 18), Vector2(5, 0.7), PI * 0.5)
    _label("COASTAL FREIGHT", Vector3(-14.32, -0.55, -18), Vector2(5, 0.55), -PI * 0.5)


func _build_deck_markings() -> void:
    # Fine seams, weld cover strips and fixings: visual only, never nav obstacles.
    for x in range(-12, 13, 4):
        _vbox(Vector3(0.022, 0.008, 55.4), Vector3(x, 0.004, 0), "dark")
    for z in range(-26, 28, 4):
        _vbox(Vector3(27.5, 0.008, 0.022), Vector3(0, 0.004, z), "dark")
        for x in range(-12, 13, 4):
            for offset in [-0.12, 0.12]:
                _cylinder(Vector3(x + offset, 0.009, z + 0.12), 0.024, 0.01, "zinc")
    for side in [-1.0, 1.0]:
        _vbox(Vector3(0.10, 0.009, 54.6), Vector3(side * 13.35, 0.006, 0), "yellow")
        for z in range(-24, 25, 3):
            _vbox(Vector3(0.12, 0.01, 1.45), Vector3(side * 7.95, 0.009, z), "paper")
    for entry in CONTAINERS:
        var frame := Transform3D(Basis(Vector3.UP, float(entry.yaw)), entry.at)
        for side in [-1.0, 1.0]:
            _vbox(Vector3(0.09, 0.012, 6.85), Vector3(side * 1.66, 0.009, 0), "yellow", frame)
        for end in [-1.0, 1.0]:
            _vbox(Vector3(3.4, 0.012, 0.09), Vector3(0, 0.009, end * 3.42), "yellow", frame)
    for z in [-6.0, 6.0]:
        var floor_frame := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.023, z))
        _label("07 / CARGO", Vector3.ZERO, Vector2(2.5, 0.42), 0, floor_frame)


func _build_base(team: int) -> void:
    var turn := 1.0 if team == 0 else -1.0
    var frame := Transform3D(Basis(Vector3.UP, 0.0 if team == 0 else PI), Vector3.ZERO)
    var key := "blue" if team == 0 else "orange"
    var title := "AFT / BLUE" if team == 0 else "FORE / ORANGE"
    _solid_box("SpawnBlastScreen_%d" % team, Vector3(14.2, 3.1, 0.6), Vector3(0, 1.55, 20.4 * turn), key)
    # Side exits are each 6.65 m wide, then turn through a 2.8 m deep dogleg.
    # These outboard ventilation banks overlap the screen in X, stopping even
    # the thin |x|=8 sightline between the staggered cargo rows.
    for side in [-1.0, 1.0]:
        _solid_box("Generator_%d" % team, Vector3(7.15, 2.65, 1.0), Vector3(side * 10.175, 1.325, turn * 16.8), "steel")
        _vbox(Vector3(7.0, 0.18, 0.94), Vector3(side * 10.175, 2.68, 16.8), key, frame)
        for slot in 17:
            _vbox(Vector3(0.18, 1.05, 0.045), Vector3(side * 10.175 - 2.4 + slot * 0.3, 1.5, 17.323), "dark", frame)
        _label("VENT / 07", Vector3(side * 10.175, 2.2, 17.35), Vector2(2.0, 0.26), 0, frame)
        _vbox(Vector3(0.22, 3.0, 0.65), Vector3(side * 6.97, 1.55, 20.4), "yellow", frame)
        for stripe in 6:
            _vbox(Vector3(0.23, 0.16, 0.66), Vector3(side * 6.97, 0.3 + stripe * 0.47, 20.4), "dark", frame)
        _vbox(Vector3(3.8, 0.014, 0.18), Vector3(side * 9.5, 0.012, 21.8), key, frame)
        _label("EXIT", Vector3(side * 6, 2.4, 20.72), Vector2(1.1, 0.3), 0, frame)
    _label(title, Vector3(0, 2.0, 20.752), Vector2(5, 0.65), 0, frame)
    _label(title, Vector3(0, 2.0, 20.048), Vector2(5, 0.65), PI, frame)
    _label("MERIDIAN    07", Vector3(0, 0.95, 20.752), Vector2(3.2, 0.32), 0, frame)
    for x in range(-6, 7, 2):
        _vbox(Vector3(0.06, 2.8, 0.67), Vector3(x, 1.55, 20.4), "zinc", frame)
    _vbox(Vector3(25, 0.01, 0.22), Vector3(0, 0.015, 22.5), key, frame)
    var floor_frame := frame * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.024, 24.8))
    _label("BLUE / 01" if team == 0 else "ORANGE / 02", Vector3.ZERO, Vector2(4.8, 0.7), 0, floor_frame)
    # Recessed lockers stay outside all eight spawn candidates and escape paths.
    for x in [-9.2, 9.2]:
        _solid_box("BaseLocker_%d" % team, Vector3(1.8, 2.0, 0.65), frame * Vector3(x, 1.0, 27.3), key)
        for hinge in [-0.6, 0.6]:
            _vbox(Vector3(0.06, 0.12, 0.07), Vector3(x + hinge, 1.2, 26.95), "zinc", frame)
        _label("07", Vector3(x, 1.65, 26.96), Vector2(0.6, 0.36), PI, frame)


func _build_container(entry: Dictionary) -> void:
    # Adapt the existing shipping_container recipe: fixed shell + corner posts +
    # ribbed panels, enriched with door seals, four locking rods and own markings.
    var frame := Transform3D(Basis(Vector3.UP, float(entry.yaw)), entry.at)
    var key := String(entry.paint)
    _collision_box("Container_" + String(entry.id).replace(" ", "_"), CONTAINER_ENVELOPE,
        frame * Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)), "metal")
    _vbox(Vector3(_recipe_size.x, 2.5, _recipe_size.z), Vector3(0, 1.3, 0), key, frame)
    for side in [-1.0, 1.0]:
        for end in [-1.0, 1.0]:
            _vbox(Vector3(0.13, 2.6, 0.17), Vector3(side * 1.25, 1.3, end * 2.98), "steel", frame)
            for y in [0.10, 2.5]:
                _vbox(Vector3(0.21, 0.19, 0.23), Vector3(side * 1.25, y, end * 2.98), "zinc", frame)
        for y in [0.13, 2.48]:
            _vbox(Vector3(0.13, 0.13, 5.95), Vector3(side * 1.26, y, 0), "steel", frame)
        for rib in 26:
            _vbox(Vector3(0.055, 2.21, 0.075), Vector3(side * 1.278, 1.3, -2.75 + rib * 0.22), key, frame)
        var side_yaw: float = side * PI * 0.5
        _label("MERIDIAN", Vector3(side * 1.315, 1.72, 0.1), Vector2(3.9, 0.63), side_yaw, frame)
        _label(String(entry.id), Vector3(side * 1.318, 0.67, 0.25), Vector2(2.8, 0.30), side_yaw, frame)
    for rib in 13:
        _vbox(Vector3(2.35, 0.036, 0.07), Vector3(0, 2.571, -2.65 + rib * 0.43), key, frame)
    for end in [-1.0, 1.0]:
        _vbox(Vector3(2.34, 2.22, 0.035), Vector3(0, 1.31, end * 3.015), "dark", frame)
        for side in [-1.0, 1.0]:
            _vbox(Vector3(1.12, 2.14, 0.045), Vector3(side * 0.588, 1.31, end * 3.045), key, frame)
            for offset in [-0.3, 0.3]:
                var x: float = side * 0.588 + offset
                _cylinder(Vector3(x, 1.31, end * 3.09), 0.022, 2.12, "zinc", Basis.IDENTITY, frame)
                for y in [0.45, 1.38, 2.19]:
                    _vbox(Vector3(0.085, 0.085, 0.06), Vector3(x, y, end * 3.085), "steel", frame)
                _vbox(Vector3(0.19, 0.043, 0.048), Vector3(x + 0.06, 1.14, end * 3.107), "zinc", frame)
        var yaw := 0.0 if end > 0 else PI
        _label(String(entry.id), Vector3(0, 2.12, end * 3.13), Vector2(1.95, 0.28), yaw, frame)
        _label("22G1  /  MAX 30.480 KG", Vector3(0, 0.65, end * 3.13), Vector2(1.85, 0.16), yaw, frame)
        _vbox(Vector3(0.34, 0.24, 0.026), Vector3(0.78, 1.82, end * 3.085), "yellow", frame)


func _build_crate(at: Vector3, size: Vector3, index: int) -> void:
    _collision_box("TimberCover_%d" % index, size, Transform3D(Basis.IDENTITY, at + Vector3.UP * size.y * 0.5), "wood")
    _vbox(size - Vector3(0.08, 0.06, 0.08), at + Vector3.UP * size.y * 0.5, "wood")
    for end in [-1.0, 1.0]:
        for plank in 5:
            _vbox(Vector3(size.x - 0.10, 0.17, 0.035), at + Vector3(0, 0.13 + plank * 0.196, end * (size.z * 0.5 - 0.025)), "wood_light")
        for side in [-1.0, 1.0]:
            _vbox(Vector3(0.16, size.y, 0.07), at + Vector3(side * (size.x * 0.5 - 0.14), size.y * 0.5, end * (size.z * 0.5 - 0.035)), "wood")
        _vbox(Vector3(0.78, 0.30, 0.008), at + Vector3(0, 0.58, end * (size.z * 0.5 + 0.003)), "paper")
        _label("M / %03d" % (index + 1), at + Vector3(0, 0.58, end * (size.z * 0.5 + 0.009)), Vector2(0.7, 0.23), 0.0 if end > 0 else PI, Transform3D.IDENTITY, Color("303a40"))
    for side in [-1.0, 1.0]:
        for plank in 5:
            _vbox(Vector3(0.035, 0.17, size.z - 0.08), at + Vector3(side * (size.x * 0.5 - 0.025), 0.13 + plank * 0.196, 0), "wood_light")
        var x: float = side * size.x * 0.30
        _vbox(Vector3(0.075, 0.018, size.z), at + Vector3(x, size.y, 0), "steel")
        for end in [-1.0, 1.0]:
            _vbox(Vector3(0.075, size.y, 0.013), at + Vector3(x, size.y * 0.5, end * size.z * 0.5), "steel")
    for plank in 8:
        _vbox(Vector3(size.x / 8.0 - 0.012, 0.045, size.z - 0.045), at + Vector3(-size.x * 0.5 + (plank + 0.5) * size.x / 8.0, size.y - 0.025, 0), "wood_light")


func _build_side_platform(side: float) -> void:
    # Flush against the wall: no accidental sub-2m passage behind the platform.
    # Inner edge |x|=9.7, adjacent container edge |x|=7.36 => 2.34m clear.
    var x := side * 11.725
    _solid_box("SidePlatform", Vector3(4.05, 1.0, 3.0), Vector3(x, 0.5, 0), "deck")
    for end in [-1.0, 1.0]:
        var frame := Transform3D(Basis(Vector3.UP, 0.0 if end > 0 else PI), Vector3(x, 0, end * 3.0))
        var size := Vector3(4.05, 1.0, 3.0)
        var shape := ConvexPolygonShape3D.new()
        var points := _ramp_vertices()
        for index in points.size():
            points[index] *= size
        shape.points = points
        var body := StaticBody3D.new()
        body.name = "AccessRamp"
        body.collision_layer = 1
        body.collision_mask = 0
        body.set_meta("surf", "metal")
        nav.add_child(body)
        body.transform = frame
        var collision := CollisionShape3D.new()
        collision.shape = shape
        body.add_child(collision)
        _instance("ramp", "deck", frame * Transform3D(Basis.IDENTITY.scaled(size), Vector3.ZERO))
        # Longitudinal safety strips follow the actual slope, not floating stairs.
        for strip_side in [-1.0, 1.0]:
            var a := frame * Vector3(strip_side * 1.85, 0.018, 1.5)
            var b := frame * Vector3(strip_side * 1.85, 1.018, -1.5)
            _beam(a, b, 0.045, "yellow")
    for z in [-1.35, 1.35]:
        _vbox(Vector3(3.95, 0.012, 0.09), Vector3(x, 1.008, z), "yellow")
    _label("01 / PORT" if side < 0 else "02 / STARBOARD", Vector3(side * 13.72, 2.2, 0), Vector2(2.5, 0.38), PI * 0.5 if side < 0 else -PI * 0.5)


func _build_deck_props() -> void:
    # 甲板散件（对齐北仓的道具密度）：桶/托盘堆/缆绳圈/小箱，全走两侧安全带
    # （|x|≈12.5-13.2，舷墙与航路吸附点之间）与首尾掩体外沿。出生区（|z|≥24）不摆。
    # 航路/出生池都跑导航吸附（TdmMaps.snap_route/sample_zone），道具雕刻导航后
    # 贴点自动让位——但仍然刻意离航路点 ≥0.8m，别拿契约当挡箭牌堆死角。
    for side in [-1.0, 1.0]:
        # 桶堆 z 避开航路点带（|z|∈{1.5,4.8,6,11.5,15.5}±1）：18 / 9 / -3.4 / -18。
        # 启动胶囊校验（_validate_playable_points，半径 0.34+桶 0.31+余量）是硬闸。
        for z in [18.0, 9.0, -3.4, -18.0]:
            _solid_cylinder("DeckBarrel", Vector3(side * 12.95, 0.43, z), 0.31, 0.86, "cargo_rust")
            _solid_cylinder("DeckBarrel", Vector3(side * 12.45, 0.43, z + 0.62), 0.31, 0.86, "steel")
            _solid_cylinder("DeckBarrel", Vector3(side * 12.95, 0.43, z + 0.62), 0.31, 0.86, "cargo_teal")
        for z in [-16.8, -2.8, 12.8]:
            # 碰撞整块（0.51 高 > max_climb 0.2，导航不会把托盘顶当台阶爬上去），
            # 视觉仍分层——微台阶会喂出双层导航面，点位契约被吸附漂移误杀。
            _solid_box("DeckPallet", Vector3(1.05, 0.51, 0.85), Vector3(side * 13.0, 0.255, z), "wood")
            for slab in 3:
                _vbox(Vector3(1.05, 0.12, 0.85), Vector3(side * 13.0, 0.06 + slab * 0.13, z),
                    "wood" if slab % 2 == 0 else "wood_light")
            _solid_box("DeckPalletCargo", Vector3(0.72, 0.72, 0.72), Vector3(side * 13.0, 0.75, z), "wood_light")
        for z in [-22.0, 8.0, 22.0]:
            # 缆绳圈同理：碰撞 0.36 一整块，视觉两片。
            _solid_cylinder("DeckCoil", Vector3(side * 12.5, 0.18, z), 0.42, 0.36, "dark")
            _vbox(Vector3(0.86, 0.03, 0.86), Vector3(side * 12.5, 0.375, z), "dark")
    for side in [-1.0, 1.0]:
        for z_side in [-1.0, 1.0]:
            _solid_box("DeckCrate", Vector3(0.78, 0.78, 0.78), Vector3(side * 10.6, 0.39, z_side * 21.6), "wood_light")
            _solid_box("DeckCrate", Vector3(0.78, 0.78, 0.78), Vector3(side * 10.6, 1.17, z_side * 21.6), "wood")
            _vbox(Vector3(0.8, 0.05, 0.12), Vector3(side * 10.6, 1.58, z_side * 21.6), "paper")


func _build_deck_lamps() -> void:
    # 甲板工作灯：无影 omni（影子预算只给太阳，与 mall/depot 同口径），
    # 灯头自发光给暖色点缀。白天日照下的层次补光，也是夜战改型的现成锚点。
    for side in [-1.0, 1.0]:
        for z in [-16.0, -4.0, 8.0, 20.0]:
            # 灯杆纯视觉（与舷墙系缆桩同口径）：细杆进导航烘焙会喂出边缘合并噪声。
            _cylinder(Vector3(side * 13.25, 1.58, z), 0.055, 3.15, "steel")
            _vbox(Vector3(0.5, 0.07, 0.16), Vector3(side * 12.99, 3.12, z), "steel")
            _vbox(Vector3(0.34, 0.12, 0.2), Vector3(side * 12.8, 3.02, z), "lens")
            var lamp := OmniLight3D.new()
            lamp.name = "DeckLamp"
            lamp.position = Vector3(side * 12.75, 2.9, z)
            lamp.light_color = Color(1.0, 0.86, 0.66)
            lamp.light_energy = 1.25
            lamp.omni_range = 12.5
            lamp.shadow_enabled = false
            add_child(lamp)


func _build_horizon() -> void:
    _vbox(Vector3(1800, 0.1, 1800), Vector3(0, -3.15, 0), "sea", Transform3D.IDENTITY, false)
    # Raised aft bridge is OUTSIDE the sealed battle area, never a playable perch.
    _vbox(Vector3(16, 4.8, 4.3), Vector3(0, 1.6, 30.8), "cargo_sand")
    _vbox(Vector3(17, 0.28, 4.7), Vector3(0, 4.05, 30.8), "steel")
    for x in range(-7, 8, 2):
        _vbox(Vector3(1.6, 1.0, 0.07), Vector3(x, 3.0, 28.61), "window")
        _vbox(Vector3(1.75, 0.08, 0.26), Vector3(x, 3.59, 28.55), "white")
    _cylinder(Vector3(0, 9.0, 30.8), 0.15, 10.0, "white")
    _beam(Vector3(-4.4, 10.6, 30.8), Vector3(4.4, 10.6, 30.8), 0.095, "white")
    _beam(Vector3(-2.6, 13.0, 30.8), Vector3(2.6, 13.0, 30.8), 0.07, "steel")
    for side in [-1.0, 1.0]:
        _beam(Vector3(side * 6.7, 4.1, 30.8), Vector3(0, 12.3, 30.8), 0.027, "steel")
        _cylinder(Vector3(side * 4.3, 10.78, 30.8), 0.17, 0.26, "lens")
    _vbox(Vector3(1.8, 0.64, 0.028), Vector3(1.12, 12.1, 30.8), "blue")
    _vbox(Vector3(0.6, 0.64, 0.03), Vector3(1.65, 12.1, 30.8), "paper")
    _cylinder(Vector3(0, 14.12, 30.8), 0.16, 0.26, "lens")
    # Forward winch / derrick silhouette, plus two channel marks in the water.
    _cylinder(Vector3(0, 3, -31), 0.25, 7.2, "steel")
    _beam(Vector3(0, 5.8, -31), Vector3(7.0, 8.3, -30), 0.18, "cargo_sand")
    _beam(Vector3(0, 6.5, -31), Vector3(7.0, 8.3, -30), 0.025, "steel")
    _beam(Vector3(7.0, 8.3, -30), Vector3(7.0, 3.4, -30), 0.022, "steel")
    for side in [-1.0, 1.0]:
        var at := Vector3(side * 28, -2.8, -44)
        _cylinder(at, 1.5, 0.45, "steel")
        _cylinder(at + Vector3.UP * 1.6, 0.3, 3.0, "orange" if side > 0 else "cargo_teal")
        _cylinder(at + Vector3.UP * 2.2, 0.31, 0.4, "white")
        _cylinder(at + Vector3.UP * 3.15, 0.24, 0.24, "lens")
    # Deterministic, low-poly horizon silhouettes; no randf or imported props.
    for index in 11:
        var at := Vector3(-360 + index * 68, -1, -420 - (index % 3) * 24)
        var scale_value := Vector3(68 + (index % 3) * 18, 22 + (index % 4) * 7, 70)
        _instance("cone", "island", Transform3D(Basis.IDENTITY.scaled(scale_value), at), false)
    for x in [-165.0, -115.0]:
        var z := -160.0
        for leg in [-1.0, 1.0]:
            _beam(Vector3(x + leg * 7, -3, z), Vector3(x + leg * 7, 22, z), 0.55, "island", false)
        _beam(Vector3(x - 7, 22, z), Vector3(x + 7, 22, z), 0.6, "island", false)
        _beam(Vector3(x, 22, z), Vector3(x + 22, 27, z), 0.5, "island", false)
        _beam(Vector3(x + 22, 27, z), Vector3(x + 22, 6, z), 0.08, "island", false)


func _build_lighting() -> void:
    var world := WorldEnvironment.new()
    world.name = "CargoDaylight"
    var environment := Environment.new()
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color("668fac")
    sky_material.sky_horizon_color = Color("cbd5ce")
    sky_material.ground_bottom_color = Color("596d74")
    sky_material.ground_horizon_color = Color("b8c9ca")
    sky_material.sun_angle_max = 4.0
    sky.sky_material = sky_material
    environment.background_mode = Environment.BG_SKY
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("c4d3de")
    environment.ambient_light_energy = 0.55
    environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    # 与商场/北仓同款后期：SSAO 咬出箱体贴地感，glow 给灯头/天光一点呼吸。
    environment.ssao_enabled = true
    environment.ssao_radius = 0.9
    environment.ssao_intensity = 1.1
    environment.glow_enabled = true
    environment.glow_intensity = 0.5
    environment.glow_bloom = 0.04
    environment.glow_hdr_threshold = 1.1
    environment.fog_enabled = true
    environment.fog_light_color = Color("b5c6c7")
    environment.fog_density = 0.0011
    world.environment = environment
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.name = "WarmWhiteSun"
    sun.rotation_degrees = Vector3(-53, -31, 0)
    sun.light_color = Color(1.0, 0.956, 0.89)
    sun.light_energy = 1.18
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 95.0
    add_child(sun)


func _solid_box(title: String, size: Vector3, at: Vector3, key: String) -> void:
    _collision_box(title, size, Transform3D(Basis.IDENTITY, at), "metal")
    _vbox(size, at, key)


## 圆柱散件（桶/缆绳圈）：碰撞圆柱 + 批量视觉圆柱，与 _solid_box 同语义。
func _solid_cylinder(title: String, at: Vector3, radius: float, height: float, key: String) -> void:
    var body := StaticBody3D.new()
    body.name = title
    body.collision_layer = 1
    body.collision_mask = 0
    body.set_meta("surf", "metal")
    nav.add_child(body)
    body.position = at
    var shape := CollisionShape3D.new()
    var cyl := CylinderShape3D.new()
    cyl.radius = radius
    cyl.height = height
    shape.shape = cyl
    body.add_child(shape)
    _cylinder(at, radius, height, key)


func _collision_box(title: String, size: Vector3, frame: Transform3D, surface: String) -> void:
    var body := StaticBody3D.new()
    body.name = title
    body.collision_layer = 1
    body.collision_mask = 0
    body.set_meta("surf", surface) # LevelBuilder.surface_at reads this exact key.
    nav.add_child(body)
    body.transform = frame
    var shape := BoxShape3D.new()
    shape.size = size
    var collision := CollisionShape3D.new()
    collision.shape = shape
    body.add_child(collision)


func _vbox(size: Vector3, at: Vector3, key: String, frame: Transform3D = Transform3D.IDENTITY, shadows: bool = true) -> void:
    _instance("box", key, frame * Transform3D(Basis.IDENTITY.scaled(size), at), shadows)


func _cylinder(at: Vector3, radius: float, height: float, key: String, basis: Basis = Basis.IDENTITY, frame: Transform3D = Transform3D.IDENTITY) -> void:
    _instance("cylinder", key, frame * Transform3D(basis * Basis.from_scale(Vector3(radius, height, radius)), at))


func _beam(a: Vector3, b: Vector3, radius: float, key: String, shadows: bool = true) -> void:
    var direction := (b - a).normalized()
    var basis := Basis(Quaternion(Vector3.UP, direction))
    _instance("cylinder", key, Transform3D(basis * Basis.from_scale(Vector3(radius, a.distance_to(b), radius)), (a + b) * 0.5), shadows)


func _instance(mesh_key: String, material_key: String, frame: Transform3D, shadows: bool = true) -> void:
    var key := mesh_key + ":" + material_key + (":shadow" if shadows else ":unshadowed")
    if not _batches.has(key):
        _batches[key] = {"mesh": mesh_key, "material": material_key, "shadows": shadows, "transforms": []}
    _batches[key].transforms.append(frame)


func _flush_batches() -> void:
    for key in _batches:
        var batch: Dictionary = _batches[key]
        var multi := MultiMesh.new()
        multi.transform_format = MultiMesh.TRANSFORM_3D
        multi.mesh = _meshes[batch.mesh]
        multi.instance_count = batch.transforms.size()
        for index in batch.transforms.size():
            multi.set_instance_transform(index, batch.transforms[index])
        var instance := MultiMeshInstance3D.new()
        instance.name = String(key).replace(":", "_")
        instance.multimesh = multi
        instance.material_override = _materials[batch.material]
        if not batch.shadows:
            instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _visuals.add_child(instance)
    _batches.clear()


func _label(text: String, at: Vector3, size: Vector2, yaw: float = 0.0, frame: Transform3D = Transform3D.IDENTITY, color: Color = Color("e8e4cf")) -> void:
    var label := Label3D.new()
    label.name = "CargoStencil_%d" % _label_count
    _label_count += 1
    label.text = text
    label.font_size = 56
    label.pixel_size = minf(size.x / (maxi(1, text.length()) * 56.0 * 0.63), size.y / 70.0)
    label.modulate = color
    label.outline_size = 0
    label.double_sided = false
    label.no_depth_test = false
    label.shaded = true
    label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _visuals.add_child(label)
    label.transform = frame * Transform3D(Basis(Vector3.UP, yaw), at)
