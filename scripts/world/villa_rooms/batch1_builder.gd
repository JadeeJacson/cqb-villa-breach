extends Node3D
## Owned room only. No calls to public villa builders, LightBudget or quality policy.
const ASSETS := "res://assets/environment/villa_rooms/batch1/"
const SPEC := "res://data/levels/villa_rooms/batch1.json"
var spec: Dictionary
var models: Node3D
var region: NavigationRegion3D
var door: Door
var lights: Array[OmniLight3D] = []
var environment: Environment
var quality := "Balanced"
var lamps_on := true
var materials: Dictionary = {}
var ready_for_actors := false
var navigation_map: RID
var shell_meshes: Dictionary = {}

static func vec(a: Array) -> Vector3:
    return Vector3(float(a[0]), float(a[1]), float(a[2]))

func _ready() -> void:
    spec = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "manifest.json"))
    for asset in manifest.assets:
        var path := ASSETS + String(asset.file)
        assert(FileAccess.get_sha256(path) == String(asset.sha256), "Room asset hash mismatch: " + path)
    _materials()
    models = Node3D.new()
    models.name = "RoomModels"
    add_child(models)
    for asset in manifest.assets:
        if asset.type != "geometry" or asset.id == "bedroom_door_leaf":
            continue
        var instance := (load(ASSETS + String(asset.file)) as PackedScene).instantiate() as Node3D
        instance.name = String(asset.id)
        models.add_child(instance)
        _bind(instance)
        if asset.id == "bedroom_shell":
            for mesh in instance.find_children("*", "MeshInstance3D", true, false):
                shell_meshes[String(mesh.name)] = mesh
    region = NavigationRegion3D.new()
    region.name = "RoomNavigation"
    add_child(region)
    for row in spec.collisions:
        _collider(region, row)
    # Preview staging is deliberately NOT exported as bedroom architecture.
    var staging := {"id":"PreviewLanding_ONLY", "center":[5.2,3.28,-3.9], "size":[2.0,0.24,2.2], "surf":"wood"}
    var body := _collider(region, staging)
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = vec(staging.size)
    mesh.mesh = box
    mesh.material_override = materials.VL_FloorOak
    body.add_child(mesh)
    body.set_meta("preview_only", true)
    var d: Dictionary = spec.door
    door = Door.create(self, vec(d.hinge), float(d.width), 0.0, 1.0, false, float(d.gap), float(d.height))
    door.name = "NorthBedroomDoor"
    # Preserve latch anchor and production collision; hide only old primitive visuals.
    for child in door.find_children("*", "MeshInstance3D", true, false):
        if child is MeshInstance3D:
            child.visible = false
    var leaf := (load(ASSETS + "bedroom_door_leaf.gltf") as PackedScene).instantiate()
    door.add_child(leaf)
    _bind(leaf)
    for row in spec.lighting:
        var lamp := OmniLight3D.new()
        lamp.name = String(row.id)
        lamp.position = vec(row.position)
        lamp.light_color = Color(row.color[0], row.color[1], row.color[2])
        lamp.light_energy = float(row.energy)
        lamp.omni_range = float(row.range)
        lamp.shadow_enabled = bool(row.shadow)
        lamp.shadow_bias = 0.025
        lamp.shadow_normal_bias = 0.15
        lamp.light_size = 0.0  # Point shadow avoids stochastic PCSS grain; room-owned only.
        add_child(lamp)
        lights.append(lamp)
    var world := WorldEnvironment.new()
    environment = Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color(0.045,0.065,0.09)
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.47,0.56,0.69)
    environment.ambient_light_energy = 0.22
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = environment
    add_child(world)
    set_quality("Balanced")
    var nav := NavigationMesh.new()
    nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    nav.geometry_collision_mask = 1
    nav.agent_radius = 0.40
    nav.agent_height = 1.8
    nav.agent_max_climb = 0.10
    nav.cell_size = 0.05
    nav.cell_height = 0.05
    # This builder is standalone-only: its viewport owns the navigation world.
    # Future public integration must supply its own region/map after coordination.
    navigation_map = get_world_3d().navigation_map
    NavigationServer3D.map_set_cell_size(navigation_map, 0.05)
    NavigationServer3D.map_set_cell_height(navigation_map, 0.05)
    for i in 2:
        await get_tree().physics_frame
    region.navigation_mesh = nav
    region.bake_navigation_mesh(false)
    for i in 8:
        await get_tree().physics_frame
    ready_for_actors = nav.get_polygon_count() > 0
    print("ROOM_READY polygons=",nav.get_polygon_count()," box_colliders=",spec.collisions.size()+1)

func _collider(parent: Node, row: Dictionary) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = String(row.id)
    body.position = vec(row.center)
    body.collision_layer = 1
    body.collision_mask = 0
    body.set_meta("surf", String(row.get("surf", "wood")))
    if row.has("pen_mat"):
        body.set_meta("pen_mat", row.pen_mat)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = vec(row.size)
    shape.shape = box
    body.add_child(shape)
    parent.add_child(body)
    return body

func _materials() -> void:
    var catalogs: Dictionary = {}
    for family in ["oak","walnut","linen","stone","plaster"]:
        var inst := (load(ASSETS + "material_" + family + ".gltf") as PackedScene).instantiate()
        var meshes := inst.find_children("*", "MeshInstance3D", true, false)
        assert(not meshes.is_empty())
        var base := (meshes[0] as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
        assert(base.albedo_texture != null and base.normal_texture != null and base.roughness_texture != null)
        catalogs[family] = base.duplicate()
        inst.free()
    for key in spec.material_bindings:
        var row: Dictionary = spec.material_bindings[key]
        var mat := catalogs[row.family].duplicate() as StandardMaterial3D
        mat.resource_name = key
        mat.albedo_color = Color(row.tint[0],row.tint[1],row.tint[2])
        mat.normal_enabled = true
        mat.normal_scale = float(row.normal_scale)
        mat.roughness = float(row.roughness)
        materials[key] = mat

func _bind(node: Node) -> void:
    if node is MeshInstance3D:
        var mesh := node as MeshInstance3D
        for i in mesh.mesh.get_surface_count():
            var mat := mesh.mesh.surface_get_material(i) as StandardMaterial3D
            if mat == null:
                continue
            var key := mat.resource_name
            if materials.has(key):
                mesh.set_surface_override_material(i, materials[key])
            elif key == "VL_Practical":
                var own := mat.duplicate() as StandardMaterial3D
                own.emission_enabled = true
                own.emission = Color(1.0,0.78,0.48)
                own.emission_energy_multiplier = 1.8
                mesh.set_surface_override_material(i, own)
                mesh.set_meta("practical", true)
                mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            elif key == "VL_Glass":
                mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for child in node.get_children():
        _bind(child)

func set_quality(value: String) -> void:
    assert(value in ["Balanced", "Low"])
    quality = value
    environment.ssao_enabled = value == "Balanced"
    environment.glow_enabled = value == "Balanced"
    # Room-owned shadows remain identical in both modes; no global policy edits.

func set_lamps(on: bool) -> void:
    lamps_on = on
    for lamp in lights:
        lamp.visible = on
    for mesh in models.find_children("*", "MeshInstance3D", true, false):
        if mesh.get_meta("practical", false):
            for i in mesh.mesh.get_surface_count():
                var mat := mesh.get_active_material(i) as StandardMaterial3D
                if mat != null and mat.emission_enabled:
                    mat.emission_energy_multiplier = 1.8 if on else 0.0
