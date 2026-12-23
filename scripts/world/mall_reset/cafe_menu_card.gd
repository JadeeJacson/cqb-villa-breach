extends RefCounted
## Small decorative paper insert for the existing 0.2625 m menu clip. No new collision or lighting.
const ATLAS := preload("res://assets/environment/mall_reset/cafe/seasonal_menu_atlas.png")
const CARD := Vector3(.125, 1.0/6.0, .00055)
const EDITIONS := {"b1":0, "1f":1, "2f":2, "3f":3}
static var _meshes: Dictionary = {}
static var _paper: StandardMaterial3D

static func attach(stand: Node3D, floor_id: String) -> void:
    if stand == null or not EDITIONS.has(floor_id) or stand.has_node("SeasonalMenuCard"):
        return
    var edition := int(EDITIONS[floor_id])
    if not _meshes.has(edition):
        _meshes[edition] = _build_sheet(edition)
    var insert := MeshInstance3D.new()
    insert.name = "SeasonalMenuCard"
    insert.mesh = _meshes[edition]
    # Face toward the customer's side of the counter, clear of the post but under the jaw.
    insert.position = Vector3(0, .17, .00538)
    insert.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    stand.add_child(insert)

static func _build_sheet(edition: int) -> ArrayMesh:
    if _paper == null:
        _paper = StandardMaterial3D.new()
        _paper.resource_name = "SeasonalMenuPaper"
        _paper.albedo_texture = ATLAS
        _paper.roughness = .91
        _paper.metallic_specular = .22
        _paper.texture_repeat = false
        _paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    # One opaque surface: the front samples the artwork, and all other faces sample the cream margin.
    var box := BoxMesh.new()
    box.size = CARD
    var arrays := box.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var start := Vector2((edition % 2)*.5, (edition >> 1)*.5)
    var bleed := Vector2(1.0/ATLAS.get_width(), 1.0/ATLAS.get_height())
    for i in vertices.size():
        if normals[i].z > .95:
            var pos := vertices[i]
            var page := Vector2(pos.x / CARD.x + .5, .5 - pos.y / CARD.y)
            uvs[i] = start + bleed + page * (Vector2(.5,.5) - 2.0*bleed)
        else:
            uvs[i] = start + 4.0*bleed
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    var sheet := ArrayMesh.new()
    sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    sheet.surface_set_material(0, _paper)
    return sheet
