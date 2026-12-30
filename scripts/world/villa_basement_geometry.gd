extends RefCounted
## B1 geometry shared by the integrated preview and the independent engine fixture.
## Door ownership stays with the injected factory (production Door in the preview).
const Definition = preload("res://scripts/world/level_definition.gd")
const SPEC := "res://data/levels/villa_basement_m1.json"

static func read() -> Dictionary:
    var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    return value if value is Dictionary else {}

static func merge_definition(base: RefCounted, spec: Dictionary) -> Dictionary:
    if spec.get("version") != 1 or spec.get("stage") != "m1_basement_structure":
        return {"ok": false, "errors": ["unsupported_b1_spec"]}
    var data: Dictionary = base.data.duplicate(true)
    data.map_key = "villa_full_m1_b1"
    data.status = "technical_sample"
    for key in ["floors", "rooms", "portals", "anchors", "routes"]:
        if not spec.get(key) is Array or spec[key].is_empty():
            return {"ok": false, "errors": ["missing_b1_" + key]}
        data[key].append_array(spec[key].duplicate(true))
    for patch in spec.get("anchor_updates", []):
        var found := false
        for row in data.anchors:
            if row.id == patch.id:
                if row.position != patch.expected:
                    return {"ok": false, "errors": ["anchor_drift: " + patch.id]}
                row.position = patch.position.duplicate()
                found = true
        if not found:
            return {"ok": false, "errors": ["anchor_missing: " + patch.id]}
    return Definition.parse(data)

static func validate_geometry(spec: Dictionary) -> String:
    var seen := {}
    if not spec.get("geometry") is Array or spec.geometry.is_empty():
        return "missing_b1_geometry"
    for row in spec.geometry:
        if not row is Dictionary or not row.get("id") is String or seen.has(row.id) \
                or not Definition._vec(row.get("center"), 3) or not Definition._vec(row.get("size"), 3):
            return "invalid_or_duplicate_b1_box"
        for edge in row.size:
            if edge <= 0:
                return "nonpositive_b1_box: " + row.id
        if row.has("pen_mat") and row.pen_mat not in ["wood","wood_door","glass","drywall"]:
            return "unsupported_b1_penetration_material: " + row.id
        seen[row.id] = true
    for flight in spec.get("stairs", []):
        if not Definition._vec(flight.get("start"), 3) or not Definition._vec(flight.get("end"), 3) \
                or not Definition._number(flight.get("width")) or flight.width < 1.2 \
                or not Definition._number(flight.get("steps")) or flight.steps < 2:
            return "invalid_b1_stair"
        var a: Vector3 = Definition.vec3(flight.start)
        var b: Vector3 = Definition.vec3(flight.end)
        var horizontal := Vector2(a.x-b.x, a.z-b.z).length()
        if horizontal < .1 or a.y <= b.y or rad_to_deg(atan2(a.y-b.y, horizontal)) > 40:
            return "unsupported_b1_stair_slope"
    var portals := {}
    for row in spec.portals:
        portals[row.id] = row
    var leaves := {}
    for row in spec.get("doors", []):
        if leaves.has(row.get("portal")) or not portals.has(row.get("portal")) \
                or not Definition._vec(row.get("hinge"), 3) or not Definition._number(row.get("width")) \
                or row.width < 1.2 or absf(row.width - float(portals[row.portal].width)) > .05:
            return "invalid_b1_door"
        leaves[row.portal] = true
    for row in spec.portals:
        if row.kind == "door" and not leaves.has(row.id):
            return "b1_door_without_leaf"
    return ""

static func material(name: String, palette: Dictionary) -> StandardMaterial3D:
    if palette.has(name):
        return palette[name]
    return null  # Runtime must not silently substitute missing production resources.

static func box(parent: Node3D, visuals: Node3D, row: Dictionary, palette: Dictionary) -> void:
    var body := StaticBody3D.new()
    body.name = row.id + "_Collision"
    body.position = Definition.vec3(row.center)
    body.collision_layer = 1
    body.collision_mask = 0
    body.set_meta("source_id", row.id)
    body.set_meta("surf", row.get("surf", "concrete"))
    if row.has("pen_mat"):
        body.set_meta("pen_mat",row.pen_mat)
    elif row.get("surf") == "wood":
        body.set_meta("pen_mat", "wood")
    var shape := BoxShape3D.new()
    shape.size = Definition.vec3(row.size)
    var collider := CollisionShape3D.new()
    collider.shape = shape
    body.add_child(collider)
    parent.add_child(body)
    var mesh := MeshInstance3D.new()
    mesh.name = "b1__" + row.id
    mesh.position = body.position
    var cube := BoxMesh.new()
    cube.size = shape.size
    mesh.mesh = cube
    mesh.material_override = material(row.material, palette)
    visuals.add_child(mesh)

static func flight(parent: Node3D, visuals: Node3D, row: Dictionary, palette: Dictionary) -> void:
    var top := Definition.vec3(row.start)
    var bottom := Definition.vec3(row.end)
    var direction := Vector3(bottom.x-top.x, 0, bottom.z-top.z).normalized()
    var side := Vector3(-direction.z, 0, direction.x) * float(row.width) * .5
    var points := PackedVector3Array()
    for p in [top, bottom]:
        for sign in [-1.0, 1.0]:
            points.append(p + side * sign)
            points.append(Vector3(p.x, bottom.y-.18, p.z) + side * sign)
    var body := StaticBody3D.new()
    body.name = row.id + "_Collision"
    body.collision_layer = 1
    body.collision_mask = 0
    body.set_meta("surf", row.surf)
    var shape := ConvexPolygonShape3D.new()
    shape.points = points
    var collider := CollisionShape3D.new()
    collider.shape = shape
    body.add_child(collider)
    parent.add_child(body)
    # Discrete visible treads; continuous collision ramp (not per-step colliders).
    var run := Vector2(bottom.x-top.x, bottom.z-top.z).length()
    for i in int(row.steps):
        var start := float(i) / float(row.steps)
        var end := float(i+1) / float(row.steps)
        var p := top.lerp(bottom, (start+end)*.5)
        var height := lerpf(top.y, bottom.y, start) - (bottom.y-.18)
        var mesh := MeshInstance3D.new()
        mesh.name = row.id + "_Step%d" % i
        var cube := BoxMesh.new()
        cube.size = Vector3(row.width, height, run/float(row.steps))
        mesh.mesh = cube
        mesh.position = Vector3(p.x, bottom.y-.18+height*.5, p.z)
        mesh.rotation.y = atan2(direction.x, direction.z)
        mesh.material_override = material(row.material, palette)
        visuals.add_child(mesh)

static func apply(sample: Dictionary, spec: Dictionary, door_factory: Callable) -> Dictionary:
    var error := validate_geometry(spec)
    if not error.is_empty():
        return {"ok": false, "error": error}
    if not door_factory.is_valid():
        return {"ok": false, "error": "production_door_factory_required"}
    # Check every dependency before removing any baseline geometry.
    for row in spec.geometry:
        if material(row.material, sample.materials.shared) == null:
            return {"ok": false, "error": "missing_b1_material: " + row.material}
    for patch in spec.replacements:
        var body: Node = sample.nav_region.get_node_or_null(patch.id + "_Collision")
        var mesh: Node = sample.m1_visual.get_node_or_null("m1__" + patch.id)
        if body == null or not mesh is MeshInstance3D or not body is StaticBody3D:
            return {"ok": false, "error": "missing_baseline_floor: " + patch.id}
        var expected := Definition.vec3(patch.expected.center)
        var size := Definition.vec3(patch.expected.size)
        var collision: CollisionShape3D = body.get_child(0)
        if body.position.distance_to(expected) > .0001 or not collision.shape is BoxShape3D \
                or collision.shape.size.distance_to(size) > .0001 \
                or mesh.position.distance_to(expected) > .0001 or mesh.mesh.get_aabb().size.distance_to(size) > .0001:
            return {"ok": false, "error": "baseline_floor_drift: " + patch.id}
    var visuals := Node3D.new()
    visuals.name = "B1StructureBlockout"
    sample.visual.add_child(visuals)
    for patch in spec.replacements:
        sample.nav_region.get_node(patch.id + "_Collision").free()
        sample.m1_visual.get_node("m1__" + patch.id).free()
        for row in patch.rows:
            box(sample.nav_region, visuals, row, sample.materials.shared)
    for row in spec.geometry:
        box(sample.nav_region, visuals, row, sample.materials.shared)
    for row in spec.stairs:
        flight(sample.nav_region, visuals, row, sample.materials.shared)
    for row in spec.doors:
        var door: Variant = door_factory.call(sample.root, row)
        if not door is Node3D:
            return {"ok": false, "error": "b1_door_creation_failed: " + row.portal}
        sample.doors[row.portal] = door
        # Dynamic leaves are on layer 4 and intentionally absent from the base
        # static bake. Furniture can then route a capsule THROUGH a fully open
        # leaf. Add a navigation-only canonical-open source on layer 128: actors,
        # gun/vision rays and physical occupancy probes do not collide with it.
        # This is the default portal.start push pose, not all dynamic door states.
        var source := StaticBody3D.new()
        source.name="B1NavOpenLeaf_"+String(row.portal).replace(".","_")
        source.collision_layer=128
        source.collision_mask=0
        var basis := Basis(Vector3.UP,deg_to_rad(row.yaw_degrees+100.0*row.open_sign))
        source.transform=Transform3D(basis,Definition.vec3(row.hinge)+basis*Vector3(row.width*.5,row.panel_gap+row.panel_height*.5,0))
        var collision := CollisionShape3D.new()
        var panel := BoxShape3D.new()
        panel.size=Vector3(row.width,row.panel_height,.06)
        collision.shape=panel
        source.add_child(collision)
        sample.nav_region.add_child(source)
    sample.nav_region.navigation_mesh.geometry_collision_mask |= 128
    for row in spec.lighting:
        var light := OmniLight3D.new()
        light.name = row.id
        light.position = Definition.vec3(row.position)
        light.light_color = Color(row.color[0], row.color[1], row.color[2])
        light.light_energy = row.energy
        light.omni_range = row.range
        light.shadow_enabled = row.shadow
        light.set_meta("art_light_group", "practical")
        light.set_meta("base_shadow", row.shadow)
        sample.root.add_child(light)
        sample.lights.append(light)
    for row in spec.anchors:
        var marker := Marker3D.new()
        marker.name = String(row.id).replace(".", "_")
        marker.position = Definition.vec3(row.position)
        marker.set_meta("anchor_id", row.id)
        marker.set_meta("role", row.role)
        sample.root.add_child(marker)
    for row in spec.anchor_updates:
        var marker: Node3D = sample.root.get_node_or_null(String(row.id).replace(".", "_"))
        if marker != null:
            marker.position = Definition.vec3(row.position)
    sample["b1_visual"] = visuals
    return {"ok": true}
