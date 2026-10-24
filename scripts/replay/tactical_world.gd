extends RefCounted
## One-time static geometry batching. No texture/image/skin/animation serialization.
## Source triangle geometry is retained; flat face colors distinguish floors/walls.
var vertices := PackedVector3Array()
var colors := PackedColorArray()
var last_error := ""
const MAX_VERTICES := 1800000
func build(root: Node3D, excluded: Dictionary) -> Node3D:
    vertices.clear(); colors.clear(); last_error = ""
    _walk(root,excluded)
    if not last_error.is_empty(): return null
    var out := Node3D.new(); out.name = "Static"
    if not vertices.is_empty():
        var mesh := ArrayMesh.new(); var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_COLOR] = colors
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        var mi := MeshInstance3D.new(); mi.name = "FlatWorld"; mi.mesh = mesh
        var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.vertex_color_use_as_albedo = true; mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        out.add_child(mi)
    return out
func _walk(node: Node, excluded: Dictionary) -> void:
    if excluded.has(node.get_instance_id()) or node is Player or node is Enemy or node is Buddy or node is Hostage or node is Door or node is Throwable: return
    if node is Node3D and not node.visible: return
    if node is MeshInstance3D and node.mesh != null:
        for s in node.mesh.get_surface_count():
            if node.mesh is ArrayMesh and node.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES: continue
            var material: Material = node.get_active_material(s)
            # Omit screen-space glow/optics/objective markers, not solid map geometry.
            if material is StandardMaterial3D and (material.no_depth_test or material.emission_enabled): continue
            var a: Array = node.mesh.surface_get_arrays(s)
            if not a[Mesh.ARRAY_VERTEX] is PackedVector3Array: continue
            var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
            var indices: Variant = a[Mesh.ARRAY_INDEX]
            var count: int = indices.size() if indices != null and not indices.is_empty() else points.size()
            if count % 3 != 0: continue
            if vertices.size()+count > MAX_VERTICES: last_error = "tactical world triangle budget"; return
            for i in range(0,count,3):
                var tri: Array[Vector3] = []
                for j in 3: tri.append(node.global_transform * points[indices[i+j] if indices != null and not indices.is_empty() else i+j])
                var normal := (tri[1]-tri[0]).cross(tri[2]-tri[0]).normalized()
                var shade := .44 + .23 * absf(normal.y) + .08 * absf(normal.x)
                var color := Color(shade,shade*.98,shade*.9)
                for point in tri: vertices.append(point); colors.append(color)
    for child in node.get_children():
        if child is Camera3D or child is Light3D or child is GPUParticles3D or child is CPUParticles3D: continue
        _walk(child,excluded)
