extends RefCounted
## Shared original procedural silhouette for held and live grenades, in metres.
static func build(parent: Node3D, kind: String) -> Node3D:
    var root := Node3D.new()
    parent.add_child(root)
    var shell := MeshInstance3D.new()
    if kind == "flash":
        var cylinder := CylinderMesh.new()
        cylinder.top_radius = 0.041
        cylinder.bottom_radius = 0.041
        cylinder.height = 0.125
        shell.mesh = cylinder
    else:
        var sphere := SphereMesh.new()
        sphere.radius = 0.057
        sphere.height = 0.12
        shell.mesh = sphere
    shell.material_override = Effects.mat(Color(0.55,0.58,0.6) if kind == "flash" else Color(0.17,0.23,0.12), Color.BLACK, 0.7, 0.35)
    root.add_child(shell)
    var cap := MeshInstance3D.new()
    var cap_mesh := CylinderMesh.new()
    cap_mesh.top_radius = 0.026
    cap_mesh.bottom_radius = 0.03
    cap_mesh.height = 0.02
    cap.mesh = cap_mesh
    cap.position.y = 0.071
    cap.material_override = Effects.mat(Color(0.16,0.17,0.16), Color.BLACK, 0.5, 0.65)
    root.add_child(cap)
    var lever := MeshInstance3D.new()
    var lever_mesh := BoxMesh.new()
    lever_mesh.size = Vector3(0.017, 0.11, 0.008)
    lever.mesh = lever_mesh
    lever.position = Vector3(0.045, 0.025, 0)
    lever.rotation.z = -0.22
    lever.material_override = cap.material_override
    root.add_child(lever)
    var band := MeshInstance3D.new()
    var ring := TorusMesh.new()
    ring.inner_radius = 0.041 if kind == "flash" else 0.05
    ring.outer_radius = ring.inner_radius + 0.004
    band.mesh = ring
    band.position.y = -0.022
    band.material_override = Effects.mat(Color(0.76,0.61,0.12), Color.BLACK, 0.8)
    root.add_child(band)
    return root
