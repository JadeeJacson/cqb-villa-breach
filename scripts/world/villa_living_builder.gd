extends RefCounted
const GardenCanopy := preload("res://scripts/world/garden_canopy_breeze.gd")
const CurtainBreeze := preload("res://scripts/world/curtain_breeze.gd")
## Furnished slice: imported reusable visuals, shared PBR resources and simplified
## static collision are distinct. Missing assets/materials fail, never box-fallback.
const Definition = preload("res://scripts/world/level_definition.gd")
const Gallery := preload("res://scripts/world/villa_gallery_finish.gd")
const TideVessel := preload("res://scripts/world/villa_tide_vessel.gd")
const Sample = preload("res://scripts/world/level_sample_builder.gd")
const SPEC := "res://data/levels/villa_living_wing.json"
const DIRECTORY := "res://assets/environment/villa_living/"
const MANIFEST := DIRECTORY + "manifest.json"
# Embedded source meshes are reused unchanged. Only these exact stone surfaces
# are cut from a single slab; floors, stairs and garden stone retain their grout.
const SLAB_SURFACES := [&"coffee_table__VL_Stone", &"side_table__VL_Stone", &"sideboard__VL_Stone"]
const SLAB_MATERIAL := "res://assets/environment/villa_honed_stone/honed_slab.tres"
const PLATE_GLAZE := "res://assets/environment/villa_tableware/shoreline_glaze.tres"
# Only the authored lanceolate leaf charts use the finish; dining stems and
# all other flat green surfaces retain their original materials.
const LEAF_SURFACES := [
    &"plant_large__VL_Leaf", &"plant_large__VL_LeafLight",
    &"garden_tree__VL_Leaf", &"garden_tree__VL_LeafLight",
    &"garden__VL_Leaf", &"garden__VL_LeafLight",
    &"dining_props__VL_LeafLight",
]
const LEAF_FINISH := "res://assets/environment/villa_leaf_finish/veined_leaf_template.tres"
const SPUN_BRASS := "res://assets/environment/villa_spun_brass/turned_brass.tres"
const BOOK_FINISH := "res://assets/environment/villa_books/bindings.tres"
# Only upright merged volumes have the four printed sleeve charts. Other
# paper surfaces and horizontal coffee-table books keep their old finishes.
const BOOK_PREFIXES := ["bookcase", "media_console", "sideboard"]
const BOOK_BINDINGS := ["VL_Paper", "VL_BookGreen", "VL_BookOchre", "VL_BookBlue"]
static func is_clothbound_book(node_name: String, binding: String) -> bool:
    if binding not in BOOK_BINDINGS:
        return false
    for family in BOOK_PREFIXES:
        if node_name==family+"__"+binding:
            return true
    return false

# Only the two original scatter pillows on the living-room sofa wear these
# covers. Armchairs and dining pads still share their old plain olive linen.
const SCATTER_COVERS := {
    &"sofa__VL_FabricOlive": ["VL_FabricOlive", "VL_FernLinen", "res://assets/environment/villa_cushions/olive_woven.jpg"],
    &"sofa__VL_FabricRust": ["VL_FabricRust", "VL_LozengeLinen", "res://assets/environment/villa_cushions/rust_woven.jpg"],
}

const BOUNDS_TOLERANCE := .002

static func _fail(message: String) -> Dictionary:
    return {"ok": false, "error": message}

static func _json(path: String) -> Dictionary:
    var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
    return result if result is Dictionary else {}

static func specification_error(spec: Dictionary) -> String:
    var base: String = Sample.geometry_error(spec)
    if not base.is_empty():
        return base
    if spec.get("asset_directory") != DIRECTORY or spec.get("visual_groups") != ["shell", "surfaces", "joinery", "staircase", "garden"]:
        return "unsupported_asset_directory_or_groups"
    if not spec.get("instances") is Array or spec.instances.is_empty() or not spec.get("material_bindings") is Dictionary:
        return "missing_furniture_or_material_bindings"
    var seen := {}
    for row in spec.instances:
        if not row is Dictionary or not Definition._id(row.get("id")) or seen.has(row.get("id")) \
                or not Definition._id(row.get("asset")) or not Definition._vec(row.get("position"), 3) \
                or not Definition._number(row.get("yaw_degrees")):
            return "invalid_or_duplicate_instance"
        seen[row.id] = true
    for name in spec.material_bindings:
        var row: Variant = spec.material_bindings[name]
        if not row is Dictionary or row.get("family") not in ["oak", "walnut", "linen", "stone", "plaster"] \
                or not Definition._vec(row.get("tint"), 3) or not Definition._number(row.get("normal_scale")) \
                or not Definition._number(row.get("roughness")) or row.normal_scale < 0 or row.roughness < 0 or row.roughness > 1:
            return "invalid_material_binding"
    var d: Dictionary = spec.dynamic_door
    if d.get("visual") != "door_leaf" or not Definition._number(d.get("panel_gap")) or not Definition._number(d.get("panel_height")) \
            or d.panel_gap < 0 or d.panel_height < spec.profile.height or d.panel_height + d.panel_gap > 2.2:
        return "invalid_door_profile"
    var guard: Variant = spec.get("stair_guard")
    if not guard is Dictionary:
        return "missing_stair_guard"
    for field in ["height", "thickness", "inset", "bottom_offset"]:
        if not Definition._number(guard.get(field)) or guard[field] <= 0:
            return "invalid_stair_guard"
    if guard.height < 1 or guard.thickness > .10 or guard.inset > .1:
        return "unsupported_stair_guard"
    var environment: Variant = spec.get("environment")
    if not environment is Dictionary or not Definition._vec(environment.get("ambient_color"), 3):
        return "missing_environment"
    for field in ["ambient_energy", "moon_ambient_energy", "exposure"]:
        if not Definition._number(environment.get(field)) or environment[field] < 0:
            return "invalid_environment"
    for row in spec.lighting:
        if row.get("group") not in ["practical", "moon"]:
            return "invalid_light_group"
    return ""

static func _resources(spec: Dictionary) -> Dictionary:
    var manifest: Dictionary = _json(MANIFEST)
    if manifest.get("version") != 1 or not manifest.get("assets") is Array or manifest.assets.is_empty():
        return _fail("missing_or_invalid_manifest")
    var scenes := {}
    var entries := {}
    for row in manifest.assets:
        if not row is Dictionary or not Definition._id(row.get("id")) or scenes.has(row.id) \
                or row.get("file") != row.id + ".gltf" or not row.get("sha256") is String:
            return _fail("invalid_asset_entry")
        var path: String = DIRECTORY + row.file
        if not ResourceLoader.exists(path) or (OS.has_feature("editor") and FileAccess.get_sha256(path) != row.sha256):
            return _fail("missing_or_changed_asset: " + row.id)
        var resource: Resource = load(path)
        if not resource is PackedScene:
            return _fail("asset_not_packed_scene: " + row.id)
        scenes[row.id] = resource
        entries[row.id] = row
    var required: Array = spec.visual_groups.duplicate()
    required.append(spec.dynamic_door.visual)
    for row in spec.instances:
        required.append(row.asset)
    for family in ["oak", "walnut", "linen", "stone", "plaster"]:
        required.append("material_" + family)
    for ident in required:
        if not scenes.has(ident):
            return _fail("missing_required_asset: " + String(ident))
    return {"ok": true, "scenes": scenes, "entries": entries}

static func _find_material(node: Node, name: String) -> StandardMaterial3D:
    if node is MeshInstance3D and node.mesh != null:
        for i in node.mesh.get_surface_count():
            var m: Material = node.mesh.surface_get_material(i)
            if m is StandardMaterial3D and m.resource_name == name:
                return m
    for child in node.get_children():
        var found: StandardMaterial3D = _find_material(child, name)
        if found != null:
            return found
    return null

static func _materials(scenes: Dictionary, bindings: Dictionary) -> Dictionary:
    var catalogs := {}
    for family in ["oak", "walnut", "linen", "stone", "plaster"]:
        var instance: Node = scenes["material_" + family].instantiate()
        var m: StandardMaterial3D = _find_material(instance, "VL_Catalog_" + family)
        if m == null or m.albedo_texture == null or m.normal_texture == null or m.roughness_texture == null:
            instance.free()
            return _fail("incomplete_pbr_library: " + family)
        catalogs[family] = m
        instance.free()
    var shared := {}
    for name in bindings:
        var row: Dictionary = bindings[name]
        var m: StandardMaterial3D = catalogs[row.family].duplicate()
        m.resource_name = name
        m.albedo_color = Color(row.tint[0], row.tint[1], row.tint[2])
        m.normal_scale = row.normal_scale
        m.roughness = row.roughness
        m.ao_enabled = true
        m.ao_texture = m.roughness_texture
        m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
        m.ao_light_affect = .35
        if name == "VL_Rug" and not _rug_finish(m):
            return _fail("incomplete_rug_finish")
        shared[name] = m
    var slab := load(SLAB_MATERIAL) as StandardMaterial3D
    if slab == null or slab.albedo_texture == null or slab.roughness_texture == null:
        return _fail("incomplete_furniture_stone_finish")
    shared[slab.resource_name] = slab
    var glaze := load(PLATE_GLAZE) as StandardMaterial3D
    if glaze == null or glaze.albedo_texture == null or glaze.roughness_texture == null:
        return _fail("incomplete_dining_glaze")
    shared[glaze.resource_name] = glaze
    var leaf := load(LEAF_FINISH) as StandardMaterial3D
    if leaf == null or leaf.albedo_texture == null or leaf.roughness_texture == null or leaf.normal_texture == null:
        return _fail("incomplete_leaf_finish")
    shared[leaf.resource_name] = leaf
    var books := load(BOOK_FINISH) as StandardMaterial3D
    if books == null or books.albedo_texture == null or books.metallic_texture == null or books.roughness_texture != books.metallic_texture:
        return _fail("incomplete_bound_book_finish")
    shared[books.resource_name] = books
    var brass := load(SPUN_BRASS) as StandardMaterial3D
    if brass == null or brass.roughness_texture == null or brass.normal_texture == null:
        return _fail("incomplete_spun_brass")
    shared[brass.resource_name] = brass
    for row:Array in SCATTER_COVERS.values():
        var weave:=load(row[2]) as Texture2D
        if weave==null or not shared.has(row[0]):return _fail("incomplete_sofa_cover")
        var cloth:StandardMaterial3D=shared[row[0]].duplicate()
        cloth.resource_name=row[1]
        # The authored dye already includes the original olive/rust tint.
        cloth.albedo_color=Color.WHITE
        cloth.albedo_texture=weave
        cloth.metallic=0.0
        shared[row[1]]=cloth
    return {"ok": true, "shared": shared, "catalogs": catalogs}

## The authored 3.65 x 3.90 m rug used metre-projected linen UVs (0.65m/tile).
## Reuse its existing mesh and material registry, but fit a continuous woven
## border across the whole face. This is specific to the rug, not upholstered
## furniture or curtains using the same catalog. Source tint remains editable.
static func _rug_finish(m: StandardMaterial3D) -> bool:
    const ROOT := "res://assets/environment/villa_textile_finish/"
    var color := load(ROOT + "living_rug_albedo.jpg") as Texture2D
    var normal := load(ROOT + "living_rug_normal.jpg") as Texture2D
    var orm := load(ROOT + "living_rug_orm.jpg") as Texture2D
    if color == null or normal == null or orm == null:
        return false
    m.albedo_texture = color
    m.normal_texture = normal
    m.normal_enabled = true
    m.roughness_texture = orm
    m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
    m.ao_texture = orm
    m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
    m.metallic = 0.0
    m.metallic_texture = null
    m.texture_repeat = false
    m.uv1_scale = Vector3(.65 / 3.65, .65 / 3.90, 1.0)
    # Imported plane UV is (x / .65, 1 + z / .65). Centre the complete design.
    m.uv1_offset = Vector3(.5, .5 - .65 / 3.90, 0.0)
    return true

static func _apply_materials(node: Node, shared: Dictionary, counts: Dictionary) -> void:
    if node is MeshInstance3D and node.mesh != null:
        node.layers = 1
        var emissive_only := true
        for i in node.mesh.get_surface_count():
            var old: Material = node.mesh.surface_get_material(i)
            if old == null:
                emissive_only = false
                continue
            if old.resource_name != "VL_Practical":
                emissive_only = false
            if old is StandardMaterial3D and old.resource_name.begins_with("VL_") and not shared.has(old.resource_name):
                # Reuse plain bronze/glass/ceramic/emissive resources across assets,
                # but don't mutate the imported PackedScene's cached materials.
                shared[old.resource_name] = old.duplicate()
            var binding := old.resource_name
            if binding == "VL_Stone" and node.name in SLAB_SURFACES and shared.has("VL_HonedSlab"):
                binding = "VL_HonedSlab"
            # This authored import joins six plates into one surface. Other cream
            # ceramic objects (cups and vases) keep their distinct original finish.
            elif binding == "VL_Ceramic" and node.name == &"dining_props__VL_Ceramic" and shared.has("VL_ShorelineGlaze"):
                binding = "VL_ShorelineGlaze"
            elif binding == "VL_Brass" and node.name == &"pendant_round__VL_Brass" and shared.has("VL_SpunBrassTemplate"):
                if not shared.has("VL_SpunBrass"):
                    var brass := shared["VL_SpunBrassTemplate"].duplicate() as StandardMaterial3D
                    brass.resource_name = "VL_SpunBrass"
                    # Preserve the actual imported metal tint. Its highlight
                    # comes from existing scene lights and the local finish.
                    brass.albedo_color = (old as StandardMaterial3D).albedo_color
                    shared[brass.resource_name] = brass
                binding = "VL_SpunBrass"
            elif is_clothbound_book(node.name, binding) and shared.has("VL_ClothboundEditions"):
                binding = "VL_ClothboundEditions"
            elif SCATTER_COVERS.has(node.name) and binding==SCATTER_COVERS[node.name][0]:
                binding=SCATTER_COVERS[node.name][1]
            elif node.name in LEAF_SURFACES and binding in ["VL_Leaf", "VL_LeafLight"] and shared.has("VL_LeafFinishTemplate"):
                var finish_name := "VL_Veined" + binding.trim_prefix("VL_")
                if not shared.has(finish_name):
                    var leaf: StandardMaterial3D = shared["VL_LeafFinishTemplate"].duplicate()
                    # Preserve the two imported tints rather than replacing the
                    # curated greenery palette. They share the same three maps.
                    leaf.albedo_color = (old as StandardMaterial3D).albedo_color
                    leaf.resource_name = finish_name
                    shared[finish_name] = leaf
                binding = finish_name
            if shared.has(binding):
                node.set_surface_override_material(i, shared[binding])
                counts[binding] = int(counts.get(binding, 0)) + 1
                if SCATTER_COVERS.has(node.name) and binding==SCATTER_COVERS[node.name][1]:
                    # The finished pillow is the only use of the rust source.
                    # Catalog coverage counts its live linen base/normal/ORM;
                    # the finish key separately identifies the dyed draw.
                    counts[old.resource_name]=int(counts.get(old.resource_name,0))+1
        if emissive_only:
            # Diffusers/opal globes must not enclose the physical source in an
            # opaque shadow. The metal housing still casts its real shadow.
            node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for child in node.get_children():
        _apply_materials(child, shared, counts)

static func geometry_statistics(node: Node) -> Dictionary:
    var result := {"mesh_instances": 0, "surfaces": 0, "triangles": 0}
    if node is MeshInstance3D and node.mesh != null:
        result.mesh_instances += 1
        for i in node.mesh.get_surface_count():
            result.surfaces += 1
            var indices: int = node.mesh.surface_get_array_index_len(i)
            var vertices: int = node.mesh.surface_get_array_len(i)
            result.triangles += (indices if indices > 0 else vertices) / 3
    for child in node.get_children():
        var other: Dictionary = geometry_statistics(child)
        for key in result:
            result[key] += other[key]
    return result

static func _physical_box(parent: Node3D, row: Dictionary) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = row.id + "_Collision"
    body.collision_layer = 1
    body.collision_mask = 0
    body.position = Definition.vec3(row.center)
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Definition.vec3(row.size)
    collider.shape = shape
    body.add_child(collider)
    _surface(body, String(row.get("surf", "concrete")))
    body.set_meta("source_id", row.id)
    parent.add_child(body)
    return body

static func _surface(body: StaticBody3D, surface: String) -> void:
    body.set_meta("surf", surface)
    # Existing ballistics approximation: upholstery has a wooden support frame,
    # not an invulnerable concrete blocker. Fine per-part ballistics is not claimed.
    if surface in ["wood", "fabric"]:
        body.set_meta("pen_mat", "wood")
    elif surface == "glass":
        body.set_meta("pen_mat", "glass")

static func _flight(parent: Node3D, row: Dictionary, guard: Dictionary) -> void:
    var low: float = row.start[1] - .10
    var x0: float = row.start[0] - row.width * .5
    var x1: float = row.start[0] + row.width * .5
    var z0: float = row.end[2]
    var z1: float = row.start[2]
    var y1: float = row.start[1]
    var y0: float = row.end[1]
    var points := PackedVector3Array([
        Vector3(x0,low,z0),Vector3(x1,low,z0),Vector3(x0,low,z1),Vector3(x1,low,z1),
        Vector3(x0,y0,z0),Vector3(x1,y0,z0),Vector3(x0,y1,z1),Vector3(x1,y1,z1)])
    _convex(parent, row.id + "_Ramp", points, "stone")
    for side in [-1, 1]:
        var x: float = row.start[0] + side * (row.width * .5 - guard.inset)
        var half: float = guard.thickness * .5
        var lo: float = guard.bottom_offset
        var top: float = guard.height
        var panel := PackedVector3Array()
        for xx in [x - half, x + half]:
            panel.append(Vector3(xx,y1+lo,z1))
            panel.append(Vector3(xx,y1+lo+top,z1))
            panel.append(Vector3(xx,y0+lo+top,z0))
            panel.append(Vector3(xx,y0+lo,z0))
        _convex(parent, "StairGlassGuard_" + str(side), panel, "glass")

static func _convex(parent: Node3D, name: String, points: PackedVector3Array, surface: String) -> void:
    var body := StaticBody3D.new()
    body.name = name
    body.collision_layer = 1
    body.collision_mask = 0
    var collider := CollisionShape3D.new()
    var shape := ConvexPolygonShape3D.new()
    shape.points = points
    collider.shape = shape
    body.add_child(collider)
    _surface(body, surface)
    parent.add_child(body)

static func create(parent: Node3D, spec_path: String = SPEC) -> Dictionary:
    return _assemble(parent, spec_path, false)


## 共用材质和家具装配。菜单没有物理世界、任务标记或全局 Effects 所有权。
static func create_backdrop(parent: Node3D) -> Dictionary:
    return _assemble(parent, SPEC, true)


static func _assemble(parent: Node3D, spec_path: String, backdrop: bool) -> Dictionary:
    if parent == null or not parent.is_inside_tree():
        return _fail("parent_not_in_world")
    var basis: Basis = parent.global_basis
    if basis.get_scale().distance_to(Vector3.ONE) > .0001 or basis.y.dot(Vector3.UP) < .9999 or basis.determinant() < .9999:
        return _fail("parent_metre_Y_up_frame_required")
    var read: Dictionary = Definition.read(spec_path)
    if not read.ok:
        return _fail("invalid_definition: " + str(read.errors))
    var definition: RefCounted = read.definition
    var spec: Dictionary = definition.data
    var bad: String = specification_error(spec)
    if not bad.is_empty():
        return _fail(bad)
    var assets: Dictionary = _resources(spec)
    if not assets.ok:
        return assets
    var materials: Dictionary = _materials(assets.scenes, spec.material_bindings)
    if not materials.ok:
        return materials
    var root := Node3D.new()
    root.name = "FurnishedVillaWing"
    var visual := Node3D.new()
    visual.name = "ImportedVisuals"
    root.add_child(visual)
    var counts := {}
    for group in spec.visual_groups:
        var node: Node = assets.scenes[group].instantiate()
        visual.add_child(node)
        _apply_materials(node, materials.shared, counts)
    var nodes := {}
    var meshes: Array = []
    Sample._gather(visual, Transform3D.IDENTITY, nodes, meshes)
    var matched := 0
    for row in spec.geometry:
        if row.group not in ["shell", "surfaces"]:
            continue
        var name: String = row.group + "__" + row.id
        if not nodes.has(name) or not nodes[name].node is MeshInstance3D:
            root.free()
            return _fail("missing_architecture_mesh: " + name)
        var actual: AABB = nodes[name].transform * nodes[name].node.mesh.get_aabb()
        var size: Vector3 = Definition.vec3(row.size)
        var expected := AABB(Definition.vec3(row.center) - size * .5, size)
        if actual.position.distance_to(expected.position) > BOUNDS_TOLERANCE or actual.size.distance_to(expected.size) > BOUNDS_TOLERANCE:
            root.free()
            return _fail("wrong_imported_scale_or_axis: " + name)
        matched += 1
    var gallery_cache := {}
    for row in spec.instances:
        var instance: Node3D = assets.scenes[row.asset].instantiate()
        instance.name = row.id.replace(".", "_")
        instance.position = Definition.vec3(row.position)
        instance.rotation.y = deg_to_rad(row.yaw_degrees)
        instance.set_meta("instance_id", row.id)
        instance.set_meta("asset_id", row.asset)
        visual.add_child(instance)
        _apply_materials(instance, materials.shared, counts)
        if row.asset == "relief_art" and not Gallery.bind(instance, row.id, materials.shared):
            root.free()
            return _fail("invalid_gallery_print: " + row.id)
        if row.asset == "sideboard" and not TideVessel.bind(instance, row.id, gallery_cache):
            root.free()
            return _fail("invalid_gallery_vessel: " + row.id)
        if row.asset == "curtain":
            CurtainBreeze.attach(instance, backdrop)
        elif row.asset == "garden_tree":
            GardenCanopy.attach(instance, backdrop)
    for name in spec.material_bindings:
        if int(counts.get(name, 0)) == 0:
            root.free()
            return _fail("unbound_shared_material: " + name)
    parent.add_child(root)
    if backdrop:
        var light_setup := _lighting(root, spec)
        return {"ok": true, "root": root, "environment": light_setup.environment}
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
    Sample.configure_navigation_region(nav)
    nav.navigation_mesh = mesh
    root.add_child(nav)
    root.set_meta("nav_region", nav)
    root.set_meta("level_definition", definition)
    var map: RID = root.get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(map, mesh.cell_size)
    NavigationServer3D.map_set_cell_height(map, mesh.cell_height)
    var physical := 0
    var occluders := 0
    for row in spec.geometry:
        if row.collision == "none":
            continue
        if row.type == "box":
            _physical_box(nav, row)
            physical += 1
            if row.group == "shell":
                var occ := OccluderInstance3D.new()
                var box := BoxOccluder3D.new()
                box.size = Definition.vec3(row.size)
                occ.occluder = box
                occ.position = Definition.vec3(row.center)
                root.add_child(occ)
                occluders += 1
        else:
            _flight(nav, row, spec.stair_guard)
            physical += 3
    var d: Dictionary = spec.dynamic_door
    var door: Door = Door.create(root, root.to_global(Definition.vec3(d.hinge)), d.width,
        deg_to_rad(d.yaw_degrees), d.open_sign, false, d.panel_gap, d.panel_height)
    door.set_meta("portal_id", d.portal)
    var leaf: Node3D = assets.scenes[d.visual].instantiate()
    # Preserve the production body's collider, interaction metadata, latch and traps.
    # Hide only its old visible primitive meshes; don't delete gameplay nodes.
    for child in door._body.get_children():
        if child is MeshInstance3D:
            child.visible = false
    door._body.add_child(leaf)
    _apply_materials(leaf, materials.shared, counts)
    for ident in definition.anchors:
        var row: Dictionary = definition.anchors[ident]
        var marker := Marker3D.new()
        marker.name = ident.replace(".", "_")
        marker.position = Definition.vec3(row.position)
        marker.set_meta("anchor_id", ident)
        marker.set_meta("role", row.role)
        root.add_child(marker)
    var lighting: Dictionary = _lighting(root, spec)
    var stats: Dictionary = geometry_statistics(visual)
    var leaf_stats: Dictionary = geometry_statistics(leaf)
    for key in stats:
        stats[key] += leaf_stats[key]
    stats["collider_bodies"] = physical + 1
    stats["native_box_occluders"] = occluders
    stats["world_lights"] = spec.lighting.size()
    stats["shadow_world_lights"] = lighting.shadow_count
    stats["furniture_instances"] = spec.instances.size()
    stats["matched_architecture"] = matched
    return {"ok": true, "root": root, "visual": visual, "door": door, "nav_region": nav,
        "definition": definition, "materials": materials, "binding_counts": counts,
        "environment": lighting.environment, "lights": lighting.lights, "stats": stats,
        "manifest_entries": assets.entries}

static func _lighting(root: Node3D, spec: Dictionary) -> Dictionary:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(.012, .023, .045)
    sky_material.sky_horizon_color = Color(.075, .12, .21)
    sky_material.ground_bottom_color = Color(.015, .018, .022)
    sky_material.ground_horizon_color = Color(.035, .045, .06)
    sky.sky_material = sky_material
    env.sky = sky
    env.background_mode = Environment.BG_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    var color: Array = spec.environment.ambient_color
    env.ambient_light_color = Color(color[0], color[1], color[2])
    env.ambient_light_energy = spec.environment.ambient_energy
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.tonemap_exposure = spec.environment.exposure
    world.environment = env
    root.add_child(world)
    var lights: Array[OmniLight3D] = []
    var shadows := 0
    for row in spec.lighting:
        var light := OmniLight3D.new()
        light.name = row.id
        light.position = Definition.vec3(row.position)
        light.light_color = Color(row.color[0], row.color[1], row.color[2])
        light.light_energy = row.energy
        light.omni_range = row.range
        light.omni_attenuation = 1.4
        light.shadow_enabled = row.shadow
        light.shadow_blur = 1.5
        light.set_meta("art_light_group", row.group)
        light.set_meta("base_shadow", row.shadow)
        root.add_child(light)
        lights.append(light)
        if row.shadow:
            shadows += 1
    apply_quality(env, lights, false)
    return {"environment": env, "lights": lights, "shadow_count": shadows}

static func apply_quality(environment: Environment, lights: Array[OmniLight3D], low: bool) -> void:
    environment.ssao_enabled = not low
    environment.ssao_radius = .55
    environment.ssao_intensity = 1.35
    environment.ssao_light_affect = .18
    environment.glow_enabled = not low
    environment.glow_intensity = .32
    environment.glow_bloom = .035
    # No SSR/SSIL/SDFGI has been silently enabled; these require a hardware budget.
    for light in lights:
        light.shadow_enabled = bool(light.get_meta("base_shadow")) and (not low or light.name == "MoonWindow")

static func set_practicals(sample: Dictionary, enabled: bool) -> void:
    var emitter: StandardMaterial3D = sample.materials.shared.get("VL_Practical")
    if emitter != null:
        emitter.emission_enabled = enabled
    for light in sample.lights:
        if light.get_meta("art_light_group") == "practical":
            light.visible = enabled
    var spec: Dictionary = sample.definition.data
    sample.environment.ambient_light_energy = spec.environment.ambient_energy if enabled else spec.environment.moon_ambient_energy

static func bake(root: Node3D, budget_ms: int = 10000) -> Dictionary:
    return await Sample.bake(root, budget_ms)
