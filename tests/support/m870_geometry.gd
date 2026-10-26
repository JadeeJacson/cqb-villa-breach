extends RefCounted
## Real triangle/optical witnesses replacing primitive-only assertions.
static func registered_mesh(adapter: Node3D, mesh: MeshInstance3D) -> bool:
    if adapter.scope_mount == mesh:
        return mesh.name == "WPN_LegacyScopeMount" and mesh.mesh is BoxMesh
    if adapter.source.is_ancestor_of(mesh):
        if adapter.contract.has("mesh_parts"):
            return adapter.contract["mesh_parts"].has(String(mesh.name))
        return mesh.mesh != null
    if adapter.optic != null and adapter.optic.is_ancestor_of(mesh):
        return adapter.optic.scene_file_path == "res://assets/models/optics/square_reflex_v1/sq02_thinframe.tscn" and mesh.mesh != null
    return false

static func optical_window_clear(adapter: Node3D) -> bool:
    if adapter.optic == null or adapter.optic.lens == null:
        return false
    var optic: Node3D = adapter.optic
    var c: Vector3 = optic.lens_center
    var inside: Dictionary = optic.optical_hit(optic.to_global(c + Vector3.BACK * 0.25))
    var outside: Dictionary = optic.optical_hit(optic.to_global(c + Vector3(optic.aperture_half_size.x * 2.0, 0, 0.25)))
    return bool(inside["visible"]) and not bool(outside["visible"])

static func source_blocks_optical_axis(adapter: Node3D, origin: Vector3) -> bool:
    var axis: Vector3 = adapter.global_basis.z
    var begin := origin + axis * 0.5
    var end := origin - axis * 2.0
    for mesh in adapter.source.find_children("*", "MeshInstance3D", true, false):
        if not mesh.visible: continue
        var faces: PackedVector3Array = mesh.mesh.get_faces()
        for i in range(0, faces.size(), 3):
            var hit = Geometry3D.segment_intersects_triangle(begin, end,
                mesh.to_global(faces[i]), mesh.to_global(faces[i + 1]), mesh.to_global(faces[i + 2]))
            if hit != null: return true
    return false

static func muzzle_gap(adapter: Node3D, muzzle: Node3D) -> float:
    var barrel := adapter.source.find_child("M870_BAR_Barrel", true, false) as MeshInstance3D
    var bounds := barrel.get_aabb()
    var end := barrel.to_global(Vector3(bounds.end.x, 0, 0))
    return end.distance_to(muzzle.global_position)
