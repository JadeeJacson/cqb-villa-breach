extends RefCounted
## Art-only placement overrides. The dining room keeps the 3D relief; the
## other four frames display original paper editions without allocating meshes.
const TEMPLATE := "res://assets/environment/villa_gallery/print_paper.tres"
const EDITIONS := {
    "entry.wall_art": [0,"Tidal Lines"],
    "gallery.wall_art": [1,"Courtyard Fern"],
    "upper.wall_art": [2,"After Rain"],
    "upper_gallery.wall_art": [3,"Warm Arc"],
}
const RELIEF := ["relief_art__VL_Clay","relief_art__VL_Ink","relief_art__VL_Brass"]
const WIDTH := 1.65
const HEIGHT := .97

static func bind(item: Node3D, id: String, cache: Dictionary) -> bool:
    # No new binding for the existing relief or other objects with paper.
    if not EDITIONS.has(id): return true
    var panel := item.find_child("relief_art__VL_Paper",true,false) as MeshInstance3D
    var relief: Array[MeshInstance3D] = []
    for label: String in RELIEF:
        var part := item.find_child(label,true,false) as MeshInstance3D
        if part == null: return false
        relief.append(part)
    if panel == null or panel.mesh == null or panel.mesh.get_surface_count() != 1: return false
    var cell: int = EDITIONS[id][0]
    var title: String = EDITIONS[id][1]
    var key := "VL_FieldEdition_" + str(cell+1)
    if not cache.has(key):
        var template := load(TEMPLATE) as StandardMaterial3D
        if template == null or template.albedo_texture == null: return false
        var material := template.duplicate() as StandardMaterial3D
        material.resource_name = key
        # Authored metre UVs: U = X, V = 1-Y. Viewer faces local -Z, so
        # local -X is screen right. Half an atlas cell per complete sheet.
        var u := .5 / WIDTH
        var v := .5 / HEIGHT
        material.uv1_scale = Vector3(-u,v,1)
        material.uv1_offset = Vector3((cell%2)*.5+.25, floori(cell/2.0)*.5+.25-v, 0)
        cache[key] = material
    panel.set_surface_override_material(0,cache[key])
    for part in relief: part.visible = false
    item.set_meta("gallery_edition",title)
    return true
