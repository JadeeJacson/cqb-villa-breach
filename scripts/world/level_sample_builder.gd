extends RefCounted
## M0 asset/physics/navigation wrapper. Does not replace the production villa yet.
## Imported visuals, physical colliders and spatial semantics are distinct layers.
## Missing/empty/wrong-scale assets fail; no silent primitive fallback.
const Definition = preload("res://scripts/world/level_definition.gd")
const SPEC := "res://data/levels/m0_room_stair.json"
const BOUNDS_TOLERANCE := 0.002  # 2 mm export float tolerance, not body clearance.

static func _failure(message: String) -> Dictionary:
    return {"ok": false, "error": message}

static func geometry_error(spec: Dictionary) -> String:
    var rows: Variant = spec.get("geometry")
    if not rows is Array or rows.is_empty():
        return "missing_geometry"
    var seen := {}
    for row in rows:
        if not row is Dictionary or not row.get("id") is String or row.get("id", "").is_empty():
            return "invalid_geometry_id"
        if seen.has(row.id):
            return "duplicate_geometry_id: " + row.id
        seen[row.id] = true
        if row.get("type") == "box":
            if not Definition._vec(row.get("center"), 3) or not Definition._vec(row.get("size"), 3):
                return "invalid_box_vector: " + row.id
            if minf(row.size[0], minf(row.size[1], row.size[2])) <= 0:
                return "nonpositive_box_size: " + row.id
            if row.get("collision") not in ["static", "none"]:
                return "unknown_box_collision: " + row.id
        elif row.get("type") == "stairs":
            if not Definition._vec(row.get("start"), 3) or not Definition._vec(row.get("end"), 3) or not Definition._number(row.get("width")):
                return "invalid_stair_dimensions: " + row.id
            if not Definition._number(row.get("steps")) or row.steps < 1 or row.steps > 64 or float(row.steps) != floorf(float(row.steps)):
                return "invalid_stair_count: " + row.id
            if absf(row.start[0] - row.end[0]) > 0.0001 or row.start[2] <= row.end[2] or row.start[1] >= row.end[1] or row.width <= 2.0 * spec.profile.radius:
                return "unsupported_stair_orientation_or_size: " + row.id
            var slope := rad_to_deg(atan2(row.end[1] - row.start[1], row.start[2] - row.end[2]))
            if slope > spec.profile.max_slope or row.get("collision") != "ramp":
                return "stair_exceeds_profile_or_missing_ramp: " + row.id
        else:
            return "unknown_geometry_type: " + row.id
    var door: Variant = spec.get("dynamic_door")
    if not door is Dictionary or not Definition._vec(door.get("hinge"), 3) or not Definition._number(door.get("width")) \
            or not Definition._number(door.get("yaw_degrees")) or not Definition._number(door.get("open_sign")):
        return "invalid_dynamic_door"
    if door.width <= 2.0 * spec.profile.radius or absf(float(door.open_sign)) != 1.0:
        return "invalid_dynamic_door_size_or_sign"
    var found := false
    for p in spec.portals:
        if p.id == door.get("portal") and p.kind == "door" and absf(float(p.width) - float(door.width)) < 0.001:
            found = true
    if not found:
        return "dynamic_door_does_not_match_portal"
    var lights: Variant = spec.get("lighting")
    if not lights is Array or lights.is_empty():
        return "missing_lighting"
    var light_ids := {}
    for row in lights:
        if not row is Dictionary or not row.get("id") is String or row.get("id", "").is_empty() or light_ids.has(row.id):
            return "invalid_or_duplicate_light_id"
        light_ids[row.id] = true
        if not Definition._vec(row.get("position"), 3) or not Definition._vec(row.get("color"), 3) \
                or not Definition._number(row.get("energy")) or not Definition._number(row.get("range")) or not row.get("shadow") is bool:
            return "invalid_light_fields: " + row.id
        if minf(row.color[0], minf(row.color[1], row.color[2])) < 0 or row.energy < 0 or row.range <= 0:
            return "invalid_light_values: " + row.id
    return ""

static func _gather(node: Node, parent_transform: Transform3D, nodes: Dictionary, meshes: Array) -> void:
    var xf := parent_transform
    if node is Node3D:
        xf = parent_transform * node.transform
        nodes[String(node.name)] = {"node": node, "transform": xf}
    if node is MeshInstance3D and node.mesh != null:
        meshes.append({"node": node, "bounds": xf * node.mesh.get_aabb()})
    for child in node.get_children():
        _gather(child, xf, nodes, meshes)

static func visual_contract(visual: Node, spec: Dictionary) -> Dictionary:
    var nodes := {}
    var meshes: Array = []
    _gather(visual, Transform3D.IDENTITY, nodes, meshes)
    if meshes.is_empty():
        return _failure("empty_visual_asset")
    for row in spec.geometry:
        if not nodes.has(row.id):
            return _failure("missing_visual_node: " + row.id)
        if row.type == "box":
            var node: Node = nodes[row.id].node
            if not node is MeshInstance3D or node.mesh == null:
                return _failure("box_not_mesh: " + row.id)
            var actual: AABB = nodes[row.id].transform * node.mesh.get_aabb()
            var size := Definition.vec3(row.size)
            var expected := AABB(Definition.vec3(row.center) - size * 0.5, size)
            if actual.position.distance_to(expected.position) > BOUNDS_TOLERANCE or actual.size.distance_to(expected.size) > BOUNDS_TOLERANCE:
                return _failure("visual_scale_or_axis_mismatch: %s actual=%s expected=%s" % [row.id, actual, expected])
        elif row.type == "stairs":
            if not nodes.has(row.id + "_Treads"):
                return _failure("missing_stair_treads: " + row.id)
            var tread: Node = nodes[row.id + "_Treads"].node
            if not tread is MeshInstance3D or tread.mesh == null:
                return _failure("invalid_stair_mesh")
            var actual: AABB = nodes[row.id + "_Treads"].transform * tread.mesh.get_aabb()
            var expected := AABB(Vector3(row.start[0] - row.width * .5, row.start[1] - .1, row.end[2]),
                Vector3(row.width, row.end[1] - row.start[1] + .1, row.start[2] - row.end[2]))
            if actual.position.distance_to(expected.position) > BOUNDS_TOLERANCE or actual.size.distance_to(expected.size) > BOUNDS_TOLERANCE:
                return _failure("stair_scale_or_axis_mismatch")
    return {"ok": true, "mesh_instances": meshes.size(), "matched_geometry": spec.geometry.size()}

static func create(parent: Node3D, spec_path: String = SPEC, asset_path: String = "") -> Dictionary:
    if parent == null or not parent.is_inside_tree():
        return _failure("parent_not_in_world")
    var frame := parent.global_transform.basis
    if frame.get_scale().distance_to(Vector3.ONE) > 0.0001 or frame.y.dot(Vector3.UP) < .9999 or frame.determinant() < .9999:
        return _failure("parent_metre_Y_up_frame_required")
    var loaded := Definition.read(spec_path)
    if not loaded.ok:
        return _failure("invalid_level_definition: " + str(loaded.errors))
    var definition: RefCounted = loaded.definition
    var spec: Dictionary = definition.data
    var bad_geometry := geometry_error(spec)
    if not bad_geometry.is_empty():
        return _failure(bad_geometry)
    var path := asset_path if not asset_path.is_empty() else String(spec.get("visual_asset", ""))
    if not path.begins_with("res://") or not ResourceLoader.exists(path):
        return _failure("missing_visual_asset: " + path)
    var resource := load(path)
    if not resource is PackedScene:
        return _failure("visual_asset_not_packed_scene")
    var visual: Node = (resource as PackedScene).instantiate()
    var validation := visual_contract(visual, spec)
    if not validation.ok:
        visual.free()
        return validation
    var root := Node3D.new()
    root.name = "M0RoomStair"
    parent.add_child(root)
    root.add_child(visual)
    root.set_meta("level_definition", definition)
    Effects.level_root = root
    var nav := NavigationRegion3D.new()
    nav.name = "NavigationSource"
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.cell_size = spec.profile.cell_size
    mesh.cell_height = spec.profile.cell_height
    mesh.agent_radius = spec.profile.nav_radius
    mesh.agent_height = spec.profile.nav_height
    mesh.agent_max_climb = spec.profile.max_climb
    mesh.agent_max_slope = spec.profile.max_slope
    configure_navigation_region(nav)
    nav.navigation_mesh = mesh
    root.add_child(nav)
    root.set_meta("nav_region", nav)
    var map := root.get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map, mesh.cell_size)
    NavigationServer3D.map_set_cell_height(map, mesh.cell_height)
    var physical_count := 0
    for row in spec.geometry:
        if row.collision == "none":
            continue
        var body := StaticBody3D.new()
        body.name = row.id + "_Collision"
        body.collision_layer = 1
        body.collision_mask = 0
        var collider := CollisionShape3D.new()
        if row.type == "box":
            var shape := BoxShape3D.new()
            shape.size = Definition.vec3(row.size)
            collider.shape = shape
            body.position = Definition.vec3(row.center)
        else:
            var shape := ConvexPolygonShape3D.new()
            var x0: float = row.start[0] - row.width * .5
            var x1: float = row.start[0] + row.width * .5
            var z0: float = row.end[2]
            var z1: float = row.start[2]
            var low: float = row.start[1] - .1
            shape.points = PackedVector3Array([
                Vector3(x0, low, z0), Vector3(x1, low, z0), Vector3(x0, low, z1), Vector3(x1, low, z1),
                Vector3(x0, row.end[1], z0), Vector3(x1, row.end[1], z0),
                Vector3(x0, row.start[1], z1), Vector3(x1, row.start[1], z1)])
            collider.shape = shape
        body.add_child(collider)
        body.set_meta("source_id", row.id)
        body.set_meta("surf", "wood" if row.material in ["oak", "walnut"] else "concrete")
        nav.add_child(body)
        physical_count += 1
    var d: Dictionary = spec.dynamic_door
    var door := Door.create(root, root.to_global(Definition.vec3(d.hinge)), d.width,
        deg_to_rad(d.yaw_degrees), d.open_sign)
    door.set_meta("portal_id", d.portal)
    for ident in definition.anchors:
        var row: Dictionary = definition.anchors[ident]
        var marker := Marker3D.new()
        marker.name = ident.replace(".", "_")
        marker.position = Definition.vec3(row.position)
        marker.set_meta("anchor_id", ident)
        marker.set_meta("role", row.role)
        root.add_child(marker)
    _lighting(root, spec)
    return {"ok": true, "root": root, "nav_region": nav, "door": door, "definition": definition,
        "physical_bodies": physical_count, "asset_validation": validation}

static func _lighting(root: Node3D, spec: Dictionary) -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(.025, .042, .07)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(.43, .52, .66)
    env.ambient_light_energy = .24
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = env
    root.add_child(world)
    for row in spec.lighting:
        var light := OmniLight3D.new()
        light.name = row.id
        light.position = Definition.vec3(row.position)
        light.light_color = Color(row.color[0], row.color[1], row.color[2])
        light.light_energy = row.energy
        light.omni_range = row.range
        light.shadow_enabled = row.shadow
        root.add_child(light)

static func configure_navigation_region(nav: NavigationRegion3D) -> void:
    # Godot 4.7.2 can commit an initial empty region iteration after the in-place
    # asynchronous geometry bake dirties it, losing that pending update. Configure
    # BEFORE assigning the mesh/entering the map, not after the empty build starts.
    # Only these small new regions use synchronous iteration. Recast baking and
    # map iteration remain asynchronous; old production maps are not changed.
    NavigationServer3D.region_set_use_async_iterations(nav.get_rid(), false)

static func navigation_status(nav: NavigationRegion3D) -> Dictionary:
    var map := nav.get_navigation_map()
    var state := {"baking": nav.is_baking(), "polygons": nav.navigation_mesh.get_polygon_count(),
        "region_iteration": NavigationServer3D.region_get_iteration_id(nav.get_rid()),
        "map_iteration": NavigationServer3D.map_get_iteration_id(map),
        "region_async_iterations": NavigationServer3D.region_get_use_async_iterations(nav.get_rid()),
        "map_async_iterations": NavigationServer3D.map_get_use_async_iterations(map),
        "map_active": NavigationServer3D.map_is_active(map),
        "server_bounds": str(NavigationServer3D.region_get_bounds(nav.get_rid())),
        "expected_owner": str(nav.get_rid()), "sample_owner": str(RID()),
        "sample_distance": -1.0, "queryable": false}
    if state.polygons == 0 or state.map_iteration == 0 or state.region_iteration == 0 or not state.map_active:
        return state
    var vertices := nav.navigation_mesh.get_vertices()
    var polygon := nav.navigation_mesh.get_polygon(0)
    if polygon.size() < 3:
        return state
    var sample := Vector3.ZERO
    for index in polygon:
        if index < 0 or index >= vertices.size():
            return state
        sample += vertices[index]
    sample = nav.global_transform * (sample / float(polygon.size()))
    var owner := NavigationServer3D.map_get_closest_point_owner(map, sample)
    state.sample_owner = str(owner)
    state.sample_distance = NavigationServer3D.map_get_closest_point(map, sample).distance_to(sample)
    state.queryable = owner == nav.get_rid() and state.sample_distance <= .05
    return state

static func bake(root: Node3D, budget_ms: int = 6000) -> Dictionary:
    if not is_instance_valid(root) or not root.is_inside_tree() or budget_ms <= 0:
        return {"ready": false, "reason": "invalid_region_or_budget"}
    if not root.has_meta("nav_region"):
        return {"ready": false, "reason": "invalid_region_or_budget"}
    var candidate: Variant = root.get_meta("nav_region")
    if not candidate is NavigationRegion3D:
        return {"ready": false, "reason": "invalid_region_or_budget"}
    var nav: NavigationRegion3D = candidate
    if nav.navigation_mesh == null:
        return {"ready": false, "reason": "invalid_region_or_budget"}
    if not nav.enabled:
        return {"ready": false, "reason": "disabled_region"}
    if nav.is_baking():
        return {"ready": false, "reason": "already_baking"}
    var tree := root.get_tree()
    var began := Time.get_ticks_msec()
    await tree.physics_frame
    if not is_instance_valid(root) or not root.is_inside_tree() or not is_instance_valid(nav):
        return {"ready": false, "reason": "cancelled"}
    # Flush queued construction commands before inspecting their server values.
    # This also completes the configured synchronous initial empty iteration.
    NavigationServer3D.map_force_update(nav.get_navigation_map())
    if NavigationServer3D.region_get_use_async_iterations(nav.get_rid()):
        return {"ready": false, "reason": "region_async_iteration_not_configured"}
    if not NavigationServer3D.map_is_active(nav.get_navigation_map()):
        return {"ready": false, "reason": "inactive_map"}
    var completion := {"done": false}
    var finished: Callable = func() -> void: completion.done = true
    nav.bake_finished.connect(finished, CONNECT_ONE_SHOT)
    nav.bake_navigation_mesh(true)
    var requested := false
    var phase := "bake"
    var state: Dictionary = {}
    while Time.get_ticks_msec() - began < budget_ms:
        if not is_instance_valid(root) or not root.is_inside_tree() or not is_instance_valid(nav):
            return {"ready": false, "reason": "cancelled"}
        if completion.done:
            if nav.navigation_mesh.get_polygon_count() == 0:
                return {"ready": false, "reason": "empty_bake", "diagnostics": navigation_status(nav)}
            phase = "map_sync"
            if not requested:
                # The real completion signal is the commit boundary, not only
                # is_baking()==false. Force the map once; do not churn iterations.
                NavigationServer3D.map_force_update(nav.get_navigation_map())
                requested = true
            state = navigation_status(nav)
            if state.queryable:
                return {"ready": true, "reason": "queryable", "polygons": state.polygons,
                    "elapsed_ms": Time.get_ticks_msec() - began, "diagnostics": state}
        await tree.physics_frame
    if is_instance_valid(nav) and nav.bake_finished.is_connected(finished):
        nav.bake_finished.disconnect(finished)
    if is_instance_valid(nav):
        state = navigation_status(nav)
    return {"ready": false, "reason": "timeout_" + phase,
        "elapsed_ms": Time.get_ticks_msec() - began, "diagnostics": state}
