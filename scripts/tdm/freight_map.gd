extends Node3D
## 港区货运中转场「PORT / 12」：原创港区堆场竞技场，无外部游戏资产。
## 机动风格的第三张 TDM 场（宽走廊、长滑铲线、双翼包抄），同时是普通爆破的
## 双包点地图（SITE_A / SITE_B 常量给 bomb_rules 接线用，2026-11-18）。
## 建图机构与 cargo_map 同款：recipe 集装箱、批量 MultiMesh、导航烘焙 + 点位契约。
## 坐标：X ∈ [-20, 20]（宽 40），Z ∈ [-22, 22]（深 44）；蓝队东端、橙队西端。

const SampleBuilder = preload("res://scripts/world/level_sample_builder.gd")
const NavigationReady = preload("res://scripts/world/legacy_navigation_ready.gd")
const DepotArt = preload("res://scripts/world/depot_reset/art.gd")
const PaintShader = preload("res://scripts/tdm/cargo_surface.gdshader")
const PanelWall = preload("res://scripts/destruction/panel_wall.gd")
const BreachWiring = preload("res://scripts/destruction/breach_wiring.gd")
const RECIPE_PATH := "res://data/art/depot_reset_recipes.json"
const YARD_SIZE := Vector2(40.0, 44.0)
const WALL_H := 4.5
const CAPSULE_RADIUS := 0.34
const CAPSULE_HEIGHT := 1.8
const FOOT_CLEARANCE := 0.05
const BAKE_BUDGET_MS := 15000
const QUERY_BUDGET_MS := 6000
const CONTRACT_BUDGET_MS := 6000
const CONTAINER_ENVELOPE := Vector3(2.72, 2.6, 6.32)
## 普通爆破双包点（S3）：中心点 + 可安放半径；周边开阔、两侧走廊可达。
const SITE_A := Vector3(-6, 0, -6)
const SITE_B := Vector3(6, 0, 6)
const SITE_RADIUS := 3.0
const CONTAINERS := [
    {"at": Vector3(-6, 0, 10), "yaw": PI * 0.5, "paint": "cargo_teal", "id": "PORT 041 207"},
    {"at": Vector3(6, 0, -10), "yaw": PI * 0.5, "paint": "cargo_rust", "id": "PORT 041 218"},
    {"at": Vector3(-11, 0, 0), "yaw": 0.0, "paint": "cargo_sand", "id": "PORT 062 431"},
    {"at": Vector3(11, 0, 0), "yaw": 0.0, "paint": "cargo_teal", "id": "PORT 062 442"},
    {"at": Vector3(0, 0, 15.5), "yaw": PI * 0.5, "paint": "cargo_rust", "id": "PORT 083 705"},
    {"at": Vector3(0, 0, -15.5), "yaw": PI * 0.5, "paint": "cargo_sand", "id": "PORT 083 716"},
    {"at": Vector3(-14.5, 0, -12), "yaw": PI * 0.5, "paint": "cargo_teal", "id": "PORT 095 118"},
    {"at": Vector3(14.5, 0, 12), "yaw": PI * 0.5, "paint": "cargo_rust", "id": "PORT 095 129"},
]
## 中线两座双层箱塔（第 2 层只挡视线/弹道，脚下走廊不变）。
const STACKED := ["PORT 062 431", "PORT 062 442"]
const CRATES := [
    {"at": Vector3(-2.6, 0, -3.4), "size": Vector3(1.4, 1.05, 1.3)},
    {"at": Vector3(2.6, 0, 3.4), "size": Vector3(1.4, 1.05, 1.3)},
    {"at": Vector3(9.5, 0, 17.0), "size": Vector3(1.5, 1.05, 1.5)},
    {"at": Vector3(-9.5, 0, -17.0), "size": Vector3(1.5, 1.05, 1.5)},
]
## 门机廊柱：碰撞柱 0.45²，顶梁只做视觉（4.2m 高够不着，不进导航谎报）。
const COLUMNS := [
    Vector3(-5, 0, 10), Vector3(5, 0, 10), Vector3(-5, 0, -10), Vector3(5, 0, -10),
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
var _panels: Array[Node3D] = []
var _nav_rebake_pending := false
var _nav_rebake_dirty := false
var _breach_opening_registered := false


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
    _visuals.name = "FreightVisuals"
    _visuals.set_meta("visual_only", true)
    add_child(_visuals)
    nav = NavigationRegion3D.new()
    SampleBuilder.configure_navigation_region(nav)
    nav.name = "FreightNavigation"
    var mesh := NavigationMesh.new()
    var map_rid := get_world_3d().navigation_map
    if not map_rid.is_valid():
        nav.free()
        return _finish({"ready": false, "reason": "invalid_world_navigation_map"})
    # 与 cargo 同款：贴本世界体素单位，不改共享 map 设置。烘焙参数取
    # cargo 2026-11-17 实证版（边合并零警告口径）。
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
    _build_yard()
    _build_yard_markings()
    _build_lamps()
    _build_lighting()
    _flush_batches()
    var tree := get_tree()
    await tree.physics_frame
    if not _construction_alive():
        return _finish({"ready": false, "reason": "cancelled_before_bake"})
    if not nav.enabled or nav.navigation_mesh == null:
        return _finish({"ready": false, "reason": "disabled_or_missing_navigation"})
    # 冲刷排队的 construction 命令再读服务器真值（与 cargo 同款姿势）。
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
    while not bool(completion.done) and Time.get_ticks_msec() - began < BAKE_BUDGET_MS:
        await tree.process_frame
        if not _construction_alive():
            _disconnect_bake(finished)
            return _finish({"ready": false, "reason": "cancelled_during_bake"})
    _disconnect_bake(finished)
    if not bool(completion.done):
        return _finish({"ready": false, "reason": "bake_timeout"})
    if nav.navigation_mesh == null or nav.navigation_mesh.get_polygon_count() == 0:
        return _finish({"ready": false, "reason": "empty_baked_mesh"})
    var query_result: Dictionary = await NavigationReady.wait_queryable(nav, QUERY_BUDGET_MS)
    if not bool(query_result.get("ready", false)):
        return _finish(query_result)
    if not _construction_alive():
        return _finish({"ready": false, "reason": "cancelled_after_navigation_sync"})
    # 沉降两帧再冲刷排队命令，防读到合并前后两份几何（cargo 实证）。
    await tree.physics_frame
    await tree.physics_frame
    NavigationServer3D.map_force_update(nav.get_navigation_map())
    var contract: Dictionary = await _validate_playable_points()
    if not contract.ready:
        return _finish(contract)
    preload("res://scripts/tdm/tdm_breakables.gd").place(self, "freight")
    if not BreachWiring.claim(self):
        return _finish({"ready": false, "reason": "breach_owner_busy"})
    EventBus.explosion.connect(_on_blast)
    nav.bake_finished.connect(_on_nav_rebaked)
    Effects.level_root = get_parent()
    return _finish({"ready": true, "reason": "queryable", "polygons": nav.navigation_mesh.get_polygon_count(),
        "checked_points": contract.checked_points, "checked_paths": contract.checked_paths})


func spawn_points(team: int) -> Array[Vector3]:
    var points: Array[Vector3] = []
    if team != 0 and team != 1:
        return points
    # 东蓝西橙：端墙spawn口袋 8 点，前有 20.4m 长挡弹屏，侧向两道口出。
    var turn := 1.0 if team == 0 else -1.0
    for x in [15.6, 17.8]:
        for z in [-6.3, -2.1, 2.1, 6.3]:
            points.append(to_global(Vector3(x * turn, FOOT_CLEARANCE, z)))
    return points


func route_points(team: int, lane: int) -> Array[Vector3]:
    var result: Array[Vector3] = []
    if (team != 0 and team != 1) or lane < 0 or lane > 2:
        return result
    var points: Array = []
    match lane:
        0:
            # 北廊：门机北跨下横穿，包点 B 的北侧外线。
            points = [Vector3(16, 0, 19), Vector3(8, 0, 19), Vector3(0, 0, 19.5),
                Vector3(-8, 0, 19), Vector3(-16, 0, 19)]
        1:
            # 中廊：绕中线箱塔北缘，穿 SITE_B 袋地，长直道供滑铲。
            # 横向点离挡弹屏面（x=13.1）≥1m，不然启动胶囊契约会被拦。
            points = [Vector3(16, 0, 6), Vector3(12, 0, 5.5), Vector3(8, 0, 7),
                Vector3(3, 0, 7.5), Vector3(-3, 0, 7.5), Vector3(-8, 0, 7),
                Vector3(-12, 0, 5.5), Vector3(-16, 0, 6)]
        2:
            # 南廊：与北廊同构镜像。
            points = [Vector3(16, 0, -19), Vector3(8, 0, -19), Vector3(0, 0, -19.5),
                Vector3(-8, 0, -19), Vector3(-16, 0, -19)]
    var turn := 1.0 if team == 0 else -1.0
    for point in points:
        result.append(to_global(Vector3(point.x * turn, point.y + FOOT_CLEARANCE, point.z)))
    return result


## 硬点轮换位（P1，三处）：SITE_A 袋地 / SITE_B 袋地 / 北廊中段——
## 南北廊对称可互替，硬点只取三个（与各图 hardpoint_points 契约同口径）。
func hardpoint_points() -> Array[Vector3]:
    return [SITE_A, SITE_B, Vector3(0, 0, 19.5)]


func bomb_sites() -> Array:
    return [
        {"id": "A", "center": SITE_A, "radius": SITE_RADIUS},
        {"id": "B", "center": SITE_B, "radius": SITE_RADIUS},
    ]


func reset_destruction() -> void:
    if BreachWiring.owner == self:
        BreachWiring.reset()
    _breach_opening_registered = false
    for panel: Node3D in _panels:
        if is_instance_valid(panel):
            panel.reset_panel()


func destruction_status() -> Dictionary:
    var missing := 0.0
    var revisions: Array[int] = []
    for panel: Node3D in _panels:
        if is_instance_valid(panel):
            missing += float(panel.ledger().missing_area)
            revisions.append(int(panel.geometry_revision))
    return {"panels": _panels.size(), "missing_area": missing, "revisions": revisions,
        "rebake_pending": _nav_rebake_pending or _nav_rebake_dirty,
        "rebakes": BreachWiring.rebakes if BreachWiring.owner == self else 0,
        "opening_registered": _breach_opening_registered}


func _on_blast(pos: Vector3, is_flash: bool) -> void:
    if is_flash or not BreachWiring.enabled or BreachWiring.owner != self:
        return
    BreachWiring.note_blast(pos, false)
    var changed := false
    for panel: Node3D in _panels:
        if not is_instance_valid(panel):
            continue
        var center := panel.to_global(Vector3(0, 1.2, 0))
        if pos.distance_to(center) > 4.5:
            continue
        var before := int(panel.geometry_revision)
        var direction := center - pos
        direction = direction.normalized() if direction.length() > 0.05 else -panel.global_basis.z
        var result: Dictionary = panel.apply_blast(pos, {"radius": 3.2, "in_dir": direction,
            "source": "freight_blast"})
        if bool(result.get("accepted", false)) and int(panel.geometry_revision) != before:
            changed = true
    if changed and not _breach_opening_registered:
        _breach_opening_registered = BreachWiring.register_opening("freight_west", "freight_east", pos)


func _on_panel_geometry_changed(_revision: int) -> void:
    if not BreachWiring.enabled or BreachWiring.owner != self or not is_instance_valid(nav):
        return
    _nav_rebake_dirty = true
    if _nav_rebake_pending:
        return
    _nav_rebake_pending = true
    _request_nav_rebake.call_deferred()


func _request_nav_rebake() -> void:
    if not BreachWiring.enabled or BreachWiring.owner != self or not is_instance_valid(nav):
        _nav_rebake_pending = false
        _nav_rebake_dirty = false
        return
    for panel: Node3D in _panels:
        if is_instance_valid(panel) and int(panel.geometry_revision) != int(panel.committed_revision):
            _request_nav_rebake.call_deferred()
            return
    if not _nav_rebake_dirty:
        _nav_rebake_pending = false
        return
    _nav_rebake_dirty = false
    BreachWiring.request_rebake(nav)


func _on_nav_rebaked() -> void:
    _nav_rebake_pending = false
    if _nav_rebake_dirty:
        _nav_rebake_pending = true
        _request_nav_rebake.call_deferred()


func overview_transform() -> Transform3D:
    var eye := to_global(Vector3(30, 40, 34))
    var target := to_global(Vector3(0, 0.5, 0))
    return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)


func _finish(value: Dictionary) -> Dictionary:
    _result = value.duplicate(true)
    return _result.duplicate(true)


func _exit_tree() -> void:
    if EventBus.explosion.is_connected(_on_blast):
        EventBus.explosion.disconnect(_on_blast)
    if is_instance_valid(nav) and nav.bake_finished.is_connected(_on_nav_rebaked):
        nav.bake_finished.disconnect(_on_nav_rebaked)
    BreachWiring.release(self)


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


func _flush_batches_pass() -> Dictionary:
    _flush_batches()
    return {"ready": true, "reason": ""}


func _validate_playable_points() -> Dictionary:
    # 启动几何契约（与 cargo 同款 0.05m 容差）：出生/航路点胶囊不卡、
    # 归属本图导航、贴面误差内、点间路径可达。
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
    for key in ["steel", "zinc", "yellow", "rubber", "paper", "white", "dark", "lens"]:
        _materials[key] = DepotArt.mat(key)
    _paint("apron", Color("6e6a62"), 0.94, 0.0, 0.35)
    _paint("wall", Color("8a8578"), 0.92, 0.0, 0.4)
    _paint("stripe", Color("c8b23a"), 0.86, 0.05, 0.3)
    _paint("cargo_teal", Color("477c77"), 0.72, 0.38, 0.30)
    _paint("cargo_rust", Color("9b6249"), 0.78, 0.30, 0.33)
    _paint("cargo_sand", Color("b1aa8c"), 0.78, 0.30, 0.28)
    _paint("blue", Color("285c87"), 0.72, 0.32, 0.1)
    _paint("orange", Color("c07637"), 0.72, 0.32, 0.1)
    _paint("wood", Color("8d704e"), 0.9, 0.0, 0.15, true)
    _paint("wood_light", Color("b0956a"), 0.88, 0.0, 0.15, true)
    _paint("dusk_sky", Color("4a4a5e"), 1.0, 0.0, 0.0)
    var site := StandardMaterial3D.new()
    site.albedo_color = Color("d8a23a")
    site.roughness = 0.8
    _materials["site"] = site


func _paint(key: String, color: Color, roughness: float, metallic: float, wear: float, timber: bool = false) -> void:
    var material := ShaderMaterial.new()
    material.shader = PaintShader
    material.set_shader_parameter("base_color", color)
    material.set_shader_parameter("surface_roughness", roughness)
    material.set_shader_parameter("metallic", metallic)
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


func _build_yard() -> void:
    # 混凝土地坪 + 四周围墙 + 端部挡弹屏与出袋。
    _solid_box("YardApron", Vector3(YARD_SIZE.x, 0.4, YARD_SIZE.y), Vector3(0, -0.2, 0), "apron")
    for side in [-1.0, 1.0]:
        _solid_box("YardWallNS", Vector3(YARD_SIZE.x + 0.8, WALL_H, 0.5), Vector3(0, WALL_H * 0.5, side * (YARD_SIZE.y * 0.5 + 0.05)), "wall")
        _solid_box("YardWallEW", Vector3(0.5, WALL_H, YARD_SIZE.y - 1.2), Vector3(side * (YARD_SIZE.x * 0.5 + 0.05), WALL_H * 0.5, 0), "wall")
    # 端部挡弹屏（同 cargo 口径）：宽 20.4 挡中央视线，两侧各留 ~2.6m 出袋口。
    for team in 2:
        var turn := 1.0 if team == 0 else -1.0
        var key := "blue" if team == 0 else "orange"
        _solid_box("SpawnScreen_%d" % team, Vector3(0.6, 3.1, 20.4), Vector3(turn * 13.4, 1.55, 0), key)
        _vbox(Vector3(0.66, 0.14, 20.5), Vector3(turn * 13.4, 3.12, 0), "yellow")
        for z in range(-9, 10, 3):
            _vbox(Vector3(0.1, 3.0, 0.18), Vector3(turn * 13.35, 1.55, z), "zinc")
        _label("PORT / 12", Vector3(turn * 13.72, 2.0, 4.5), Vector2(3.4, 0.5), PI * 0.5 * turn)
    # 集装箱：单层 8 座 + 中线两座双层塔。
    for entry in CONTAINERS:
        _build_container(entry)
        if entry.id in STACKED:
            var upper: Dictionary = entry.duplicate(true)
            upper["at"] = entry["at"] + Vector3(0, 2.6, 0)
            upper["paint"] = "cargo_sand" if String(entry.paint) != "cargo_sand" else "cargo_teal"
            upper["id"] = String(entry.id) + "U"
            _build_container(upper)
    # 木箱散件。
    var index := 0
    for crate in CRATES:
        _build_crate(crate["at"], crate["size"], index)
        index += 1
    _build_breach_rooms()
    # 门机廊柱：实体柱进导航/弹道；顶梁仅视觉（够不着，不进烘焙谎报）。
    for at in COLUMNS:
        _solid_box("GantryColumn", Vector3(0.45, WALL_H, 0.45), Vector3(at.x, WALL_H * 0.5, at.z), "steel")
        _vbox(Vector3(0.5, 0.14, 0.5), Vector3(at.x, WALL_H + 0.05, at.z), "yellow")
    for z in [10.0, -10.0]:
        _beam(Vector3(-5, WALL_H + 0.1, z), Vector3(5, WALL_H + 0.1, z), 0.14, "steel", false)
    # 走廊边散件（避开航路点 ≥1m）：托盘堆 / 桶堆 / 缆绳圈。
    for x in [8.5, -8.5]:
        for z in [14.0, -14.0]:
            _solid_box("YardPallet", Vector3(1.05, 0.51, 0.85), Vector3(x, 0.255, z), "wood")
            for slab in 3:
                _vbox(Vector3(1.05, 0.12, 0.85), Vector3(x, 0.06 + slab * 0.13, z),
                    "wood" if slab % 2 == 0 else "wood_light")
        _solid_cylinder("YardBarrel", Vector3(x, 0.43, 0), 0.31, 0.86, "cargo_rust")
        _solid_cylinder("YardBarrel", Vector3(x + 0.6, 0.43, 0.62), 0.31, 0.86, "steel")
        _solid_cylinder("YardCoil", Vector3(x, 0.18, 21.0 if x > 0 else -21.0), 0.42, 0.36, "dark")


func _build_breach_rooms() -> void:
    # 两间侧翼房：外墙留门，中央两道 4m 面板墙组成可炸开的捷径。
    for z in [-4.2, 4.2]:
        _solid_box("BreachRoomNS", Vector3(10.8, 3.0, 0.4), Vector3(0, 1.5, z), "wall")
    for x in [-5.2, 5.2]:
        for z in [-2.75, 2.75]:
            _solid_box("BreachRoomEW", Vector3(0.4, 3.0, 2.9), Vector3(x, 1.5, z), "wall")
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/destruction/panel_wall.json"))
    if not parsed is Dictionary:
        push_error("Freight breach panel data is invalid")
        return
    for z in [-2.0, 2.0]:
        var panel := PanelWall.new()
        panel.name = "BreachPanel_%d" % int(z)
        panel.anchor_mode = "ground"
        nav.add_child(panel)
        panel.position = Vector3(0, 0, z)
        panel.rotation.y = PI * 0.5
        panel.build_from_dict(parsed)
        panel.geometry_changed.connect(_on_panel_geometry_changed)
        _panels.append(panel)


func _build_yard_markings() -> void:
    # 地坪车道线 + 集装箱footprint黄框 + 双包点 A/B 划线（纯视觉）。
    for x in range(-16, 17, 4):
        _vbox(Vector3(0.022, 0.008, YARD_SIZE.y - 2.0), Vector3(x, 0.004, 0), "dark")
    for z in range(-18, 19, 4):
        _vbox(Vector3(YARD_SIZE.x - 2.0, 0.008, 0.022), Vector3(0, 0.004, z), "dark")
    for entry in CONTAINERS:
        var frame := Transform3D(Basis(Vector3.UP, float(entry.yaw)), entry.at)
        for side in [-1.0, 1.0]:
            _vbox(Vector3(0.09, 0.012, 6.85), Vector3(side * 1.66, 0.009, 0), "yellow", frame)
        for end in [-1.0, 1.0]:
            _vbox(Vector3(3.4, 0.012, 0.09), Vector3(0, 0.009, end * 3.42), "yellow", frame)
    for site in [[SITE_A, "A", "blue"], [SITE_B, "B", "orange"]]:
        var at: Vector3 = site[0]
        var frame := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at + Vector3(0, 0.02, 0))
        _label(str(site[1]) + " / SITE", Vector3.ZERO, Vector2(2.6, 0.6), 0, frame, Color("e8b53a"))
        for side in [-1.0, 1.0]:
            _vbox(Vector3(0.12, 0.01, SITE_RADIUS * 2.0), Vector3(at.x, 0.012, at.z + side * SITE_RADIUS), "site")
            _vbox(Vector3(SITE_RADIUS * 2.0, 0.01, 0.12), Vector3(at.x + side * SITE_RADIUS, 0.012, at.z), "site")
    for end in [-1.0, 1.0]:
        var floor_frame := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(end * 17.5, 0.024, 0))
        _label("BLUE / 03" if end > 0 else "ORANGE / 04", Vector3.ZERO, Vector2(4.8, 0.7), PI * 0.5 * end, floor_frame)


func _build_lamps() -> void:
    # 堆场高杆工作灯：无影 omni（影子预算只给黄昏太阳）。
    for x in [-15.0, 15.0]:
        for z in [-14.0, 0.0, 14.0]:
            _cylinder(Vector3(x, 2.6, z), 0.07, 5.2, "steel")
            _vbox(Vector3(0.62, 0.09, 0.2), Vector3(x + (-0.28 if x > 0 else 0.28), 5.2, z), "steel")
            _vbox(Vector3(0.4, 0.13, 0.24), Vector3(x + (-0.44 if x > 0 else 0.44), 5.08, z), "lens")
            var lamp := OmniLight3D.new()
            lamp.name = "YardLamp"
            lamp.position = Vector3(x + (-0.5 if x > 0 else 0.5), 5.0, z)
            lamp.light_color = Color(1.0, 0.83, 0.58)
            lamp.light_energy = 1.5
            lamp.omni_range = 14.0
            lamp.shadow_enabled = false
            add_child(lamp)


func _build_lighting() -> void:
    # 黄昏口径（与运输船白天区分）：低角度暖阳 + 偏蓝环境，机动变体的现成锚点。
    var world := WorldEnvironment.new()
    world.name = "FreightDusk"
    var environment := Environment.new()
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color("3d4668")
    sky_material.sky_horizon_color = Color("c99a6b")
    sky_material.ground_bottom_color = Color("4a443c")
    sky_material.ground_horizon_color = Color("b08a62")
    sky_material.sun_angle_max = 4.0
    sky.sky_material = sky_material
    environment.background_mode = Environment.BG_SKY
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("9aa0b8")
    environment.ambient_light_energy = 0.5
    environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.ssao_enabled = true
    environment.ssao_radius = 0.9
    environment.ssao_intensity = 1.1
    environment.glow_enabled = true
    environment.glow_intensity = 0.5
    environment.glow_bloom = 0.04
    environment.glow_hdr_threshold = 1.1
    environment.fog_enabled = true
    environment.fog_light_color = Color("a8918a")
    environment.fog_density = 0.0012
    world.environment = environment
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.name = "DuskSun"
    sun.rotation_degrees = Vector3(-24, -55, 0)
    sun.light_color = Color(1.0, 0.83, 0.62)
    sun.light_energy = 1.05
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 95.0
    add_child(sun)


func _build_container(entry: Dictionary) -> void:
    # 与 cargo 同构的 recipe 集装箱（壳体 + 角柱 + 瓦楞板 + 锁杆 + 涂装字号）。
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
        _label("PORT 12", Vector3(side * 1.315, 1.72, 0.1), Vector2(3.9, 0.63), side_yaw, frame)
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
        var yaw := 0.0 if end > 0 else PI
        _label(String(entry.id), Vector3(0, 2.12, end * 3.13), Vector2(1.95, 0.28), yaw, frame)


func _build_crate(at: Vector3, size: Vector3, index: int) -> void:
    _collision_box("TimberCover_%d" % index, size, Transform3D(Basis.IDENTITY, at + Vector3.UP * size.y * 0.5), "wood")
    _vbox(size - Vector3(0.08, 0.06, 0.08), at + Vector3.UP * size.y * 0.5, "wood")
    for end in [-1.0, 1.0]:
        for plank in 5:
            _vbox(Vector3(size.x - 0.10, 0.17, 0.035), at + Vector3(0, 0.13 + plank * 0.196, end * (size.z * 0.5 - 0.025)), "wood_light")
        _vbox(Vector3(0.78, 0.30, 0.008), at + Vector3(0, 0.58, end * (size.z * 0.5 + 0.003)), "paper")
        _label("M / %03d" % (index + 1), at + Vector3(0, 0.58, end * (size.z * 0.5 + 0.009)), Vector2(0.7, 0.23), 0.0 if end > 0 else PI, Transform3D.IDENTITY, Color("303a40"))


func _solid_box(title: String, size: Vector3, at: Vector3, key: String) -> void:
    _collision_box(title, size, Transform3D(Basis.IDENTITY, at), "metal")
    _vbox(size, at, key)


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
    body.set_meta("surf", surface)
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
    label.name = "FreightStencil_%d" % _label_count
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
