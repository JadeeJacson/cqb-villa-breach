class_name CharacterMaterials
extends RefCounted
## Actor-only PBR response. Never changes Effects.mat or scene lighting.
## Original deterministic twill/cordura microstructure; no global RNG, no assets downloaded.
const WEAVE_TILE := 16
const WEAVE_SIZE := 512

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
    # Sample derivatives across a wrapping tile; integer division truncates -1 / 4 to zero.
    x = posmod(x, WEAVE_TILE)
    y = posmod(y, WEAVE_TILE)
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
    # Both authored weave patterns repeat inside 16 texels. Evaluate that cell
    # once, then copy bytes unchanged; the resulting texture still has its
    # original 512px resolution, UV frequency, and full filtered mip chain.
    var normal := Image.create(WEAVE_TILE, WEAVE_TILE, false, Image.FORMAT_RGB8)
    var roughness := Image.create(WEAVE_TILE, WEAVE_TILE, false, Image.FORMAT_RGB8)
    for y in WEAVE_TILE:
        for x in WEAVE_TILE:
            var dx := _height_at(x + 1, y, carrier) - _height_at(x - 1, y, carrier)
            var dy := _height_at(x, y + 1, carrier) - _height_at(x, y - 1, carrier)
            var n := Vector3(-dx * 0.45, -dy * 0.45, 1.0).normalized()
            normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
            var r := 0.96 + _height_at(x, y, carrier) * 0.035
            roughness.set_pixel(x, y, Color(r, r, r))
    var maps := {"normal": _tile_texture(normal, true), "roughness": _tile_texture(roughness, false)}
    _textures[key] = maps
    return maps

static func _tile_texture(tile: Image, normal_map: bool) -> ImageTexture:
    var im := Image.create(WEAVE_SIZE, WEAVE_SIZE, false, Image.FORMAT_RGB8)
    var rect := Rect2i(0, 0, WEAVE_TILE, WEAVE_TILE)
    for y in range(0, WEAVE_SIZE, WEAVE_TILE):
        for x in range(0, WEAVE_SIZE, WEAVE_TILE):
            im.blit_rect(tile, rect, Vector2i(x, y))
    im.generate_mipmaps(normal_map)
    return ImageTexture.create_from_image(im)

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
