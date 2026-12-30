extends RefCounted
## M1 full-villa structure. Composes the published living + service preview,
## integrates the batch1 north bedroom into the public shell, and adds the
## remaining rooms as collision-true grey-box architecture generated from
## data/levels/villa_full_m1.json (source: tools/villa_m1/build_full_villa_spec.py).
## Lighting and art detail are NOT final; grey-box boxes are meant to be replaced
## room by room with imported assets later while keeping the same spec ids.
const Base = preload("res://scripts/world/villa_living_builder.gd")
const ServiceBuilder = preload("res://scripts/world/villa_service_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
const SPEC := "res://data/levels/villa_full_m1.json"
const BEDROOM_SPEC := "res://data/levels/villa_rooms/batch1.json"
const BEDROOM_ASSETS := "res://assets/environment/villa_rooms/batch1/"
const BASE_FILES := {
    "living": "res://data/levels/villa_living_wing.json",
    "service_source": "res://data/levels/villa_service_wing.json",
    "service_runtime": "res://data/levels/villa_service_runtime.json",
    "bedroom": BEDROOM_SPEC,
}

static func _fail(message: String) -> Dictionary:
    return {"ok": false, "error": message}

## Pure data merge (no scene). Used by tests for negative cases too.
static func definition(spec: Dictionary) -> Dictionary:
    if spec.get("version") != 1 or spec.get("stage") != "m1_full_structure":
        return _fail("unsupported_full_spec")
    var hashes: Variant = spec.get("base_sha256")
    if not hashes is Dictionary:
        return _fail("missing_base_hashes")
    for key in BASE_FILES:
        if hashes.get(key) != FileAccess.get_sha256(BASE_FILES[key]):
            return _fail("base_changed_regenerate_full_spec: " + key)
    var service: Dictionary = ServiceBuilder.definition(Base._json(ServiceBuilder.SOURCE), Base._json(ServiceBuilder.SPEC))
    if not service.ok:
        return service
    var data: Dictionary = service.definition.data.duplicate(true)
    data.map_key = "villa_full_m1"
    data.status = "technical_sample"
    for key in ["rooms", "portals", "anchors", "routes"]:
        if not spec.get(key) is Array or spec[key].is_empty():
            return _fail("missing_full_" + key)
        data[key].append_array(spec[key].duplicate(true))
    var parsed: Dictionary = Definition.parse(data)
    if not parsed.ok:
        return _fail("invalid_full_definition: " + str(parsed.errors))
    var def: RefCounted = parsed.definition
    var seen := {}
    for row in spec.get("geometry", []):
        if not row is Dictionary or not row.get("id") is String or seen.has(row.id) \
                or not Definition._vec(row.get("center"), 3) or not Definition._vec(row.get("size"), 3):
            return _fail("invalid_or_duplicate_full_box")
        for size in row.size:
            if size <= 0:
                return _fail("nonpositive_full_box: " + row.id)
        seen[row.id] = true
    var doors: Array = spec.get("doors", []).duplicate()
    doors.append(spec.get("bedroom_door", {}))
    seen.clear()
    for row in doors:
        if not row is Dictionary or seen.has(row.get("portal")) or not def.portals.has(row.get("portal")) \
                or not Definition._vec(row.get("hinge"), 3) or not Definition._number(row.get("width")):
            return _fail("invalid_full_door")
        var portal: Dictionary = def.portals[row.portal]
        if portal.kind != "door" or row.width > portal.width + .00001 or row.width < portal.width - .05:
            return _fail("door_width_mismatch: " + row.portal)
        seen[row.portal] = true
    for ident in def.portals:
        if String(ident).begins_with("m1.") and def.portals[ident].kind == "door" and not seen.has(ident):
            return _fail("door_portal_without_leaf: " + ident)
    return {"ok": true, "definition": def}

static func _triplanar(shared: Dictionary, name: String, cache: Dictionary) -> StandardMaterial3D:
    if cache.has(name):
        return cache[name]
    var source: StandardMaterial3D = shared.get(name)
    if source == null:
        return null
    var m: StandardMaterial3D = source.duplicate()
    m.resource_name = name + "_M1Grey"
    m.uv1_triplanar = true
    m.uv1_world_triplanar = true
    m.uv1_scale = Vector3.ONE * (.5 if name == "VL_FloorOak" else .35)
    m.uv1_triplanar_sharpness = 4.0
    cache[name] = m
    return m

static func _remove_geometry(sample: Dictionary, ident: String) -> String:
    var row: Dictionary = {}
    for candidate in sample.definition.data.geometry:
        if candidate.get("id") == ident:
            row = candidate
    if row.is_empty():
        return "base_geometry_identity_missing: " + ident
    var body: Node = sample.nav_region.get_node_or_null(ident + "_Collision")
    if body == null:
        return "base_collision_missing: " + ident
    body.free()
    if row.group in ["shell", "surfaces"]:
        var visual: Node = sample.visual.find_child(row.group + "__" + ident, true, false)
        if visual == null:
            return "base_visual_missing: " + ident
        visual.free()
    if row.group == "shell":
        var found := 0
        for child in sample.root.get_children():
            if child is OccluderInstance3D and child.occluder is BoxOccluder3D \
                    and child.position.distance_to(Definition.vec3(row.center)) < .001 \
                    and child.occluder.size.distance_to(Definition.vec3(row.size)) < .001:
                child.free()
                found += 1
        if found != 1:
            return "base_occluder_contract_changed: " + ident
    return ""

static func _bedroom(sample: Dictionary, counts: Dictionary) -> Dictionary:
    var spec: Dictionary = Base._json(BEDROOM_SPEC)
    var manifest: Dictionary = Base._json(BEDROOM_ASSETS + "manifest.json")
    if spec.is_empty() or not manifest.get("assets") is Array:
        return _fail("bedroom_spec_missing")
    # Bedroom keeps its own approved tints; shared catalogs give the same PBR textures.
    var mats := {}
    for key in spec.material_bindings:
        var row: Dictionary = spec.material_bindings[key]
        var m: StandardMaterial3D = sample.materials.catalogs[row.family].duplicate()
        m.resource_name = key
        m.albedo_color = Color(row.tint[0], row.tint[1], row.tint[2])
        m.normal_scale = float(row.normal_scale)
        m.roughness = float(row.roughness)
        m.ao_enabled = true
        m.ao_texture = m.roughness_texture
        m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
        mats[key] = m
    var group := Node3D.new()
    group.name = "NorthBedroomVisuals"
    sample.visual.add_child(group)
    for asset in manifest.assets:
        var path: String = BEDROOM_ASSETS + String(asset.file)
        if FileAccess.get_sha256(path) != String(asset.sha256):
            return _fail("bedroom_asset_changed: " + String(asset.id))
        if asset.type != "geometry" or asset.id == "bedroom_door_leaf":
            continue
        var scene: Resource = load(path)
        if not scene is PackedScene:
            return _fail("bedroom_asset_not_scene: " + String(asset.id))
        var instance: Node = scene.instantiate()
        instance.name = String(asset.id)
        group.add_child(instance)
        Base._apply_materials(instance, mats, counts)
    var colliders := 0
    for row in spec.collisions:
        var box: Dictionary = row.duplicate(true)
        var body: StaticBody3D = Base._physical_box(sample.nav_region, box)
        if row.has("pen_mat"):
            body.set_meta("pen_mat", row.pen_mat)
        colliders += 1
        if String(row.id).begins_with("Room") and not String(row.id).begins_with("RoomFloor"):
            var occ := OccluderInstance3D.new()
            var shape := BoxOccluder3D.new()
            shape.size = Definition.vec3(row.size)
            occ.occluder = shape
            occ.position = Definition.vec3(row.center)
            occ.set_meta("source_id", "bedroom." + String(row.id))
            sample.root.add_child(occ)
    for row in spec.lighting:
        var light := OmniLight3D.new()
        light.name = "Bedroom_" + String(row.id)
        light.position = Definition.vec3(row.position)
        light.light_color = Color(row.color[0], row.color[1], row.color[2])
        light.light_energy = float(row.energy)
        light.omni_range = float(row.range)
        light.omni_attenuation = 1.4
        light.shadow_enabled = false
        light.set_meta("art_light_group", "practical")
        light.set_meta("base_shadow", false)  # M1: shadows re-audited in lighting pass
        sample.root.add_child(light)
        sample.lights.append(light)
    return {"ok": true, "visual": group, "colliders": colliders, "materials": mats}

static func create(parent: Node3D) -> Dictionary:
    var spec: Dictionary = Base._json(SPEC)
    var parsed: Dictionary = definition(spec)
    if not parsed.ok:
        return parsed
    var previous: Node3D = Effects.level_root if is_instance_valid(Effects.level_root) else null
    var sample: Dictionary = ServiceBuilder.create(parent)
    if not sample.ok:
        return sample
    var root: Node3D = sample.root
    root.name = "VillaFullM1"
    for ident in spec.remove_base_geometry:
        var error: String = _remove_geometry(sample, ident)
        if not error.is_empty():
            sample.root.free()
            Effects.level_root = previous if is_instance_valid(previous) else null
            return _fail(error)
    for row in spec.move_base_instances:
        var instance: Node3D = sample.visual.get_node_or_null(String(row.id).replace(".", "_"))
        if instance == null or instance.get_meta("instance_id", "") != row.id:
            sample.root.free()
            return _fail("base_instance_move_contract_changed: " + row.id)
        instance.position = Definition.vec3(row.position)
        instance.rotation.y = deg_to_rad(row.yaw_degrees)
        Base._physical_box(sample.nav_region, row.collision)
    var counts: Dictionary = sample.binding_counts
    var bedroom: Dictionary = _bedroom(sample, counts)
    if not bedroom.ok:
        sample.root.free()
        return bedroom
    var grey := Node3D.new()
    grey.name = "M1Structure"
    sample.visual.add_child(grey)
    var cache := {}
    var boxes := 0
    var occluders := 0
    for row in spec.geometry:
        var mat: StandardMaterial3D = _triplanar(sample.materials.shared, row.material, cache)
        if mat == null:
            sample.root.free()
            return _fail("unknown_full_material: " + String(row.material))
        var mesh := MeshInstance3D.new()
        mesh.name = "m1__" + row.id
        var shape := BoxMesh.new()
        shape.size = Definition.vec3(row.size)
        mesh.mesh = shape
        mesh.position = Definition.vec3(row.center)
        mesh.material_override = mat
        mesh.set_meta("source_id", row.id)
        grey.add_child(mesh)
        Base._physical_box(sample.nav_region, row)
        boxes += 1
        if row.kind in ["wall", "ceiling"] and row.size[1] > 1.5 or row.kind == "ceiling":
            var occ := OccluderInstance3D.new()
            var box := BoxOccluder3D.new()
            box.size = Definition.vec3(row.size)
            occ.occluder = box
            occ.position = Definition.vec3(row.center)
            occ.set_meta("source_id", row.id)
            root.add_child(occ)
            occluders += 1
    var doors: Dictionary = sample.doors
    var leaf_scene: PackedScene = load(Base.DIRECTORY + "door_leaf.gltf")
    var bedroom_leaf: PackedScene = load(BEDROOM_ASSETS + "bedroom_door_leaf.gltf")
    var rows: Array = spec.doors.duplicate()
    rows.append(spec.bedroom_door)
    for row in rows:
        var door: Door = Door.create(root, root.to_global(Definition.vec3(row.hinge)), row.width,
            deg_to_rad(row.yaw_degrees), row.open_sign, false, row.panel_gap, row.panel_height)
        door.name = String(row.portal).replace(".", "_")
        door.set_meta("portal_id", row.portal)
        for child in door._body.get_children():
            if child is MeshInstance3D:
                child.visible = false
        var leaf: Node3D
        if row == spec.bedroom_door:
            leaf = bedroom_leaf.instantiate()
            Base._apply_materials(leaf, bedroom.materials, counts)
        else:
            leaf = leaf_scene.instantiate()
            leaf.scale.x = row.width / sample.definition.data.dynamic_door.width
            Base._apply_materials(leaf, sample.materials.shared, counts)
        # batch1 leaf is authored in the Door frame (as in batch1_builder); public leaf in body frame.
        (door if row == spec.bedroom_door else door._body).add_child(leaf)
        doors[row.portal] = door
    for row in spec.anchors:
        var marker := Marker3D.new()
        marker.name = String(row.id).replace(".", "_")
        marker.position = Definition.vec3(row.position)
        marker.set_meta("anchor_id", row.id)
        marker.set_meta("role", row.role)
        root.add_child(marker)
    for row in spec.lighting:
        var light := OmniLight3D.new()
        light.name = row.id
        light.position = Definition.vec3(row.position)
        light.light_color = Color(row.color[0], row.color[1], row.color[2])
        light.light_energy = row.energy
        light.omni_range = row.range
        light.omni_attenuation = 1.4
        light.shadow_enabled = false
        light.set_meta("art_light_group", row.group)
        light.set_meta("base_shadow", row.shadow)
        root.add_child(light)
        sample.lights.append(light)
    sample.definition = parsed.definition
    root.set_meta("level_definition", parsed.definition)
    sample["doors"] = doors
    sample["full_spec"] = spec
    sample["bedroom_visual"] = bedroom.visual
    sample["m1_visual"] = grey
    sample["m1_stats"] = {"grey_boxes": boxes, "occluders": occluders, "bedroom_colliders": bedroom.colliders,
        "doors": doors.size(), "rooms": parsed.definition.rooms.size(), "portals": parsed.definition.portals.size()}
    var lighting: Dictionary = ServiceBuilder.apply_quality(sample.environment, sample.lights, false)
    sample["lighting_policy"] = lighting
    return sample

static func bake(root: Node3D, budget_ms: int = 30000) -> Dictionary:
    return await Base.bake(root, budget_ms)
