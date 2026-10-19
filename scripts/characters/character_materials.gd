class_name CharacterMaterials
extends RefCounted
## Actor-only PBR response. Never changes Effects.mat or scene lighting.
## Original deterministic twill/cordura microstructure; no global RNG, no assets downloaded.
static var _textures: Dictionary = {}
static var _materials: Dictionary = {}

static func fabric(color: Color, carrier: bool = false) -> StandardMaterial3D:
    var key := color.to_html() + ("/cordura" if carrier else "/twill")
    if _materials.has(key):
        return _materials[key]
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    _apply_fabric(mat, carrier)
    _materials[key] = mat
    return mat

static func rigid(color: Color, leather: bool = false) -> StandardMaterial3D:
    var key := color.to_html() + ("/leather" if leather else "/polymer")
    if _materials.has(key):
        return _materials[key]
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.87 if leather else 0.78
    mat.metallic_specular = 0.25 if leather else 0.32
    _materials[key] = mat
    return mat

static func _apply_fabric(mat: StandardMaterial3D, carrier: bool) -> void:
    var maps := _weave(carrier)
    mat.metallic = 0.0
    mat.metallic_specular = 0.16 if carrier else 0.12
    mat.roughness = 0.96
    mat.clearcoat_enabled = false
    mat.normal_enabled = true
    mat.normal_scale = 0.24 if carrier else 0.17
    mat.normal_texture = maps["normal"]
    mat.roughness_texture = maps["roughness"]
    mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    # Preserve imported albedo/UVs and silhouette. Weave must fade, not sparkle, at distance.

static func _height_at(x: int, y: int, carrier: bool) -> float:
    var px := posmod(x, 4)
    var py := posmod(y, 4)
    var warp := sin(float(px) * TAU / 4.0)
    var weft := sin(float(py) * TAU / 4.0)
    var over := posmod(x / 4 + y / 4, 2) == 0 if carrier else posmod(x / 4 - y / 4, 4) < 2
    return (warp * 0.72 + weft * 0.28) if over else (weft * 0.72 + warp * 0.28)

static func _weave(carrier: bool) -> Dictionary:
    var key := "cordura" if carrier else "twill"
    if _textures.has(key):
        return _textures[key]
    var normal := Image.create(512, 512, false, Image.FORMAT_RGB8)
    var roughness := Image.create(512, 512, false, Image.FORMAT_RGB8)
    for y in 512:
        for x in 512:
            var dx := _height_at(x + 1, y, carrier) - _height_at(x - 1, y, carrier)
            var dy := _height_at(x, y + 1, carrier) - _height_at(x, y - 1, carrier)
            var n := Vector3(-dx * 0.45, -dy * 0.45, 1.0).normalized()
            normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
            var r := 0.96 + _height_at(x, y, carrier) * 0.035
            roughness.set_pixel(x, y, Color(r, r, r))
    normal.generate_mipmaps(true)
    roughness.generate_mipmaps()
    var maps := {"normal": ImageTexture.create_from_image(normal),
        "roughness": ImageTexture.create_from_image(roughness)}
    _textures[key] = maps
    return maps

static func apply_study_meshes(meshes: Array[MeshInstance3D]) -> int:
    # Explicit imported-name allowlist: skin, eyes, metal, rubber and rifle remain original.
    var changed := 0
    var copies: Dictionary = {}
    for mesh in meshes:
        if String(mesh.name).begins_with("TrainingRifle") or String(mesh.name).begins_with("Cuffs"):
            continue
        for surface in mesh.mesh.get_surface_count():
            var source := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
            if source == null or source.resource_name not in ["Uniform_Slate", "Pants_Charcoal", "Carrier_Charcoal"]:
                continue
            var key := source.get_instance_id()
            if not copies.has(key):
                var copy := source.duplicate() as StandardMaterial3D
                _apply_fabric(copy, source.resource_name == "Carrier_Charcoal")
                copies[key] = copy
            mesh.set_surface_override_material(surface, copies[key])
            changed += 1
    return changed
