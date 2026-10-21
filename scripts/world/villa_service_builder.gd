extends RefCounted
## Additive preview adapter. Production maps and character code remain untouched.
## A successful create means imported construction only; bake/movement are separate.
const LightPolicy = preload("res://scripts/world/villa_light_policy.gd")
const Base = preload("res://scripts/world/villa_living_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
const Sample = preload("res://scripts/world/level_sample_builder.gd")
const SOURCE := "res://data/levels/villa_service_wing.json"
const SPEC := "res://data/levels/villa_service_runtime.json"
const DIRECTORY := "res://assets/environment/villa_service/"
const ASSETS := ["service_shell", "service_floors", "service_joinery", "kitchen_cabinets", "kitchen_island", "kitchen_fridge", "utility_equipment", "garage_workbench", "garage_shelf", "service_luminaires"]

static func _fail(message: String) -> Dictionary:
    return {"ok": false, "error": message}

static func definition(source: Dictionary, runtime: Dictionary) -> Dictionary:
    var read: Dictionary = Definition.read(Base.SPEC)
    if not read.ok:
        return _fail("base_definition_invalid")
    if runtime.get("version") != 1 or source.get("version") != 1 \
            or runtime.get("authoring_sha256") != FileAccess.get_sha256(SOURCE) \
            or runtime.get("base_sha256") != FileAccess.get_sha256(Base.SPEC):
        return _fail("source_contract_changed_regenerate_runtime_spec")
    var data: Dictionary = read.definition.data.duplicate(true)
    data.map_key = "villa_service_preview"
    # This is NOT a production mission or an endorsement of whole-map completeness.
    data.status = "technical_sample"
    for key in ["rooms", "portals", "anchors", "routes", "lighting"]:
        if not runtime.get(key) is Array or runtime[key].is_empty():
            return _fail("missing_runtime_" + key)
        data[key].append_array(runtime[key].duplicate(true))
    var parsed: Dictionary = Definition.parse(data)
    if not parsed.ok:
        return _fail("invalid_merged_definition: " + str(parsed.errors))
    if not source.get("geometry") is Array or not source.get("fixtures") is Array \
            or source.get("remove_base_geometry") != ["DiningNorth", "EntrySouth"] \
            or source.get("remove_base_instances") != ["entry.front_leaf"]:
        return _fail("unsupported_removal_or_geometry_contract")
    var seen := {}
    for row in source.geometry + source.fixtures:
        if not row is Dictionary or not row.get("id") is String or seen.has(row.id) \
                or not Definition._vec(row.get("center"), 3) or not Definition._vec(row.get("size"), 3):
            return _fail("invalid_or_duplicate_service_box")
        seen[row.id] = true
        for size in row.size:
            if size <= 0:
                return _fail("nonpositive_service_box")
    if not runtime.get("doors") is Array or runtime.doors.size() != runtime.portals.size():
        return _fail("missing_service_doors")
    seen.clear()
    for row in runtime.doors:
        if not row is Dictionary or seen.has(row.get("portal")) or not parsed.definition.portals.has(row.get("portal")) \
                or not Definition._vec(row.get("hinge"), 3) or not Definition._number(row.get("width")) \
                or not Definition._number(row.get("yaw_degrees")) or not Definition._number(row.get("open_sign")) \
                or not Definition._number(row.get("panel_gap")) or not Definition._number(row.get("panel_height")):
            return _fail("invalid_service_door")
        if absf(absf(row.open_sign) - 1.0) > .000001 or absf(row.panel_gap - .018) > .000001 \
                or absf(row.panel_height - 2.162) > .000001:
            return _fail("invalid_service_door")
        var portal: Dictionary = parsed.definition.portals[row.portal]
        if absf(row.width - (portal.width - .04)) > .00001:
            return _fail("door_width_mismatch")
        seen[row.portal] = true
    return {"ok": true, "definition": parsed.definition}

static func _assets() -> Dictionary:
    var manifest: Dictionary = Base._json(DIRECTORY + "manifest.json")
    if manifest.get("version") != 1 or not manifest.get("assets") is Array or manifest.assets.size() != ASSETS.size():
        return _fail("invalid_service_manifest")
    var scenes := {}
    for row in manifest.assets:
        if not row is Dictionary or row.get("id") not in ASSETS or scenes.has(row.id) or row.get("file") != row.id + ".gltf":
            return _fail("invalid_service_asset_entry")
        var path: String = DIRECTORY + row.file
        if FileAccess.get_sha256(path) != row.get("sha256") or not ResourceLoader.exists(path):
            return _fail("missing_or_changed_service_asset: " + row.id)
        var scene: Resource = load(path)
        if not scene is PackedScene:
            return _fail("service_asset_not_packed_scene: " + row.id)
        scenes[row.id] = scene
    return {"ok": true, "scenes": scenes}

static func _abort(sample: Dictionary, previous: Node3D, error: String) -> Dictionary:
    sample.root.free()
    Effects.level_root = previous if is_instance_valid(previous) else null
    return _fail(error)

static func _architecture(visual: Node3D, source: Dictionary) -> Dictionary:
    var nodes := {}
    var meshes: Array = []
    Sample._gather(visual, Transform3D.IDENTITY, nodes, meshes)
    var matched := 0
    for row in source.geometry:
        var stem: String = ("service_floors__" if row.kind == "floor" else "service_shell__") + row.id
        var candidates: Array = []
        for name in nodes:
            # Blender exports .001; Godot sanitizes it to _001. Require one numeric-suffixed identity.
            var suffix: String = String(name).trim_prefix(stem + "_")
            if name == stem or (String(name).begins_with(stem + "_") and suffix.is_valid_int()):
                candidates.append(nodes[name])
        if candidates.size() != 1 or not candidates[0].node is MeshInstance3D:
            return _fail("missing_or_ambiguous_service_architecture: " + stem)
        var actual: AABB = candidates[0].transform * candidates[0].node.mesh.get_aabb()
        var size: Vector3 = Definition.vec3(row.size)
        var expected := AABB(Definition.vec3(row.center) - size * .5, size)
        if actual.position.distance_to(expected.position) > Base.BOUNDS_TOLERANCE or actual.size.distance_to(expected.size) > Base.BOUNDS_TOLERANCE:
            return _fail("wrong_service_imported_scale_or_axis: " + stem)
        matched += 1
    return {"ok": true, "matched": matched}

static func create(parent: Node3D) -> Dictionary:
    var source: Dictionary = Base._json(SOURCE)
    var runtime: Dictionary = Base._json(SPEC)
    var parsed: Dictionary = definition(source, runtime)
    if not parsed.ok:
        return parsed
    var assets: Dictionary = _assets()
    if not assets.ok:
        return assets
    var previous: Node3D = Effects.level_root if is_instance_valid(Effects.level_root) else null
    var sample: Dictionary = Base.create(parent)
    if not sample.ok:
        return sample
    var root: Node3D = sample.root
    root.name = "VillaServicePreview"
    var old: Dictionary = sample.definition.data
    # Remove all THREE old representations. Match occluders by audited source bounds
    # because the published Base does not attach source_id to occluders.
    for ident in source.remove_base_geometry:
        var row: Dictionary = {}
        for candidate in old.geometry:
            if candidate.id == ident:
                row = candidate
        if row.is_empty():
            return _abort(sample, previous, "base_geometry_identity_missing: " + ident)
        var visual: Node = sample.visual.find_child("shell__" + ident, true, false)
        var body: Node = sample.nav_region.get_node_or_null(String(ident) + "_Collision")
        var occluders: Array = []
        for child in root.get_children():
            if child is OccluderInstance3D and child.occluder is BoxOccluder3D \
                    and child.position.distance_to(Definition.vec3(row.center)) < .001 \
                    and child.occluder.size.distance_to(Definition.vec3(row.size)) < .001:
                occluders.append(child)
        if row.is_empty() or visual == null or body == null or occluders.size() != 1:
            return _abort(sample, previous, "base_removal_contract_changed: " + ident)
        visual.free()
        body.free()
        occluders[0].free()
    for ident in source.remove_base_instances:
        var instance: Node = sample.visual.get_node_or_null(String(ident).replace(".", "_"))
        if instance == null or instance.get_meta("instance_id", "") != ident:
            return _abort(sample, previous, "base_instance_removal_contract_changed")
        instance.free()
    var service := Node3D.new()
    service.name = "ServiceVisuals"
    sample.visual.add_child(service)
    var counter: StandardMaterial3D = sample.materials.catalogs.stone.duplicate()
    counter.resource_name = "VS_Counter"
    counter.albedo_color = Color(.68, .72, .71)
    counter.normal_scale = .2
    counter.ao_enabled = true
    counter.ao_texture = counter.roughness_texture
    counter.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
    sample.materials.shared["VS_Counter"] = counter
    for ident in ASSETS:
        var instance: Node = assets.scenes[ident].instantiate()
        service.add_child(instance)
        Base._apply_materials(instance, sample.materials.shared, sample.binding_counts)
    var architecture: Dictionary = _architecture(service, source)
    if not architecture.ok:
        return _abort(sample, previous, architecture.error)
    if int(sample.binding_counts.get("VS_Counter", 0)) <= 0 or counter.albedo_texture == null or counter.normal_texture == null:
        return _abort(sample, previous, "service_counter_pbr_missing")
    var collider_count := 0
    var occluder_count := 0
    for row in source.geometry + source.fixtures:
        if row.get("collision", true) == false:
            continue
        var box: Dictionary = row.duplicate(true)
        box.surf = "stone" if row.get("kind") == "floor" else "wood" if row.material == "VL_Walnut" else "metal" if row.material == "VL_BlackMetal" else "concrete"
        Base._physical_box(sample.nav_region, box)
        collider_count += 1
        if row.get("kind") in ["wall", "ceiling"]:
            var occ := OccluderInstance3D.new()
            var shape := BoxOccluder3D.new()
            shape.size = Definition.vec3(row.size)
            occ.occluder = shape
            occ.position = Definition.vec3(row.center)
            occ.set_meta("source_id", row.id)
            root.add_child(occ)
            occluder_count += 1
    var doors: Dictionary = {"p.entry": sample.door}
    var leaf_scene: PackedScene = load(Base.DIRECTORY + "door_leaf.gltf")
    for row in runtime.doors:
        var door: Door = Door.create(root, root.to_global(Definition.vec3(row.hinge)), row.width,
            deg_to_rad(row.yaw_degrees), row.open_sign, false, row.panel_gap, row.panel_height)
        door.name = String(row.portal).replace(".", "_")
        door.set_meta("portal_id", row.portal)
        for child in door._body.get_children():
            if child is MeshInstance3D:
                child.visible = false
        var leaf: Node3D = leaf_scene.instantiate()
        leaf.scale.x = row.width / old.dynamic_door.width
        door._body.add_child(leaf)
        Base._apply_materials(leaf, sample.materials.shared, sample.binding_counts)
        doors[row.portal] = door
    for row in runtime.anchors:
        var marker := Marker3D.new()
        marker.name = String(row.id).replace(".", "_")
        marker.position = Definition.vec3(row.position)
        marker.set_meta("anchor_id", row.id)
        marker.set_meta("role", row.role)
        root.add_child(marker)
    for row in runtime.lighting:
        var light := OmniLight3D.new()
        light.name = row.id
        light.position = Definition.vec3(row.position)
        light.light_color = Color(row.color[0], row.color[1], row.color[2])
        light.light_energy = row.energy
        light.omni_range = row.range
        light.omni_attenuation = 1.4
        light.shadow_enabled = row.shadow
        light.set_meta("art_light_group", row.group)
        light.set_meta("base_shadow", row.shadow)
        root.add_child(light)
        sample.lights.append(light)
    sample.definition = parsed.definition
    root.set_meta("level_definition", parsed.definition)
    sample["doors"] = doors
    sample["service_visual"] = service
    sample["service_source"] = source
    sample["runtime_spec"] = runtime
    sample["service_stats"] = Base.geometry_statistics(service)
    sample.service_stats["matched_architecture"] = architecture.matched
    sample.service_stats["added_colliders"] = collider_count
    sample.service_stats["added_occluders"] = occluder_count
    sample["stats"] = Base.geometry_statistics(sample.visual)
    for door in doors.values():
        # Old production door primitives stay hidden for gameplay identity.
        # Count imported visible leaves only; ArrayMesh-only Base statistics must
        # never be called on the retained PrimitiveMesh panels/colliders.
        for child in door._body.get_children():
            if child is Node3D and not child is MeshInstance3D:
                var extra: Dictionary = Base.geometry_statistics(child)
                for key in extra:
                    sample.stats[key] += extra[key]
    var lighting: Dictionary = apply_quality(sample.environment, sample.lights, false)
    sample["lighting_policy"] = lighting
    sample.stats["world_lights"] = lighting.world_lights
    sample.stats["shadow_world_lights"] = lighting.shadow_world_lights
    return sample

static func apply_quality(environment: Environment, lights: Array[OmniLight3D], low: bool) -> Dictionary:
    return LightPolicy.apply_quality(environment, lights, low)

static func bake(root: Node3D, budget_ms: int = 10000) -> Dictionary:
    return await Base.bake(root, budget_ms)
