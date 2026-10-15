extends RefCounted
## Isolated weapon-art contract. Never registers or replaces a production weapon.
const ASSET := "res://assets/models/weapons/carbine_v1/carbine_v1.gltf"
const CONTRACT := "res://assets/models/weapons/carbine_v1/interface.json"

static func find_named(root: Node, label: String) -> Node3D:
    if root.name == label:
        return root as Node3D
    for child in root.get_children():
        var found := find_named(child, label)
        if found != null:
            return found
    return null

static func vec(values: Array) -> Vector3:
    return Vector3(float(values[0]), float(values[1]), float(values[2]))

static func validate(root: Node3D, contract: Dictionary) -> Array[String]:
    var failures: Array[String] = []
    if contract.get("interface_version", "") != "carbine-v1.0":
        failures.append("unsupported interface version")
        return failures
    var body := find_named(root, "WPN_Body")
    var magazine := find_named(root, "WPN_Magazine")
    if body == null or magazine == null:
        failures.append("body/magazine missing")
        return failures
    if body.get_parent() != magazine.get_parent():
        failures.append("body and magazine must be sibling parts")
    if not body.transform.is_equal_approx(Transform3D.IDENTITY):
        failures.append("body frame changed")
    if magazine.position.distance_to(vec(contract["magazine_installed"]["position"])) > 0.00001:
        failures.append("magazine seating changed")
    if not magazine.basis.is_equal_approx(Basis.IDENTITY):
        failures.append("magazine basis changed")
    for label: String in contract["anchors"]:
        var reference: Dictionary = contract["anchors"][label]
        var marker := find_named(root, label)
        if marker == null:
            failures.append("anchor missing: " + label)
            continue
        if marker.get_parent().name != reference["parent"]:
            failures.append("anchor parent changed: " + label)
        if marker.position.distance_to(vec(reference["position"])) > 0.00001:
            failures.append("anchor position changed: " + label)
        if not marker.basis.is_equal_approx(Basis.IDENTITY):
            failures.append("anchor basis changed: " + label)
    var list: Array[MeshInstance3D] = []
    collect_meshes(root, list)
    if list.size() != int(contract["mesh_count"]):
        failures.append("mesh count changed")
    for mesh in list:
        if mesh.mesh == null or mesh.mesh.get_surface_count() < 1:
            failures.append("empty mesh: " + mesh.name)
            continue
        if not mesh.basis.is_equal_approx(Basis.IDENTITY):
            failures.append("non-identity mesh basis: " + mesh.name)
        for surface in mesh.mesh.get_surface_count():
            if mesh.mesh.surface_get_material(surface) == null:
                failures.append("material missing: " + mesh.name)
    return failures

static func collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        output.append(node)
    for child in node.get_children():
        collect_meshes(child, output)

static func instantiate_checked(path := ASSET) -> Dictionary:
    if not ResourceLoader.exists(path):
        return {"root": null, "failures": ["required model missing or not imported"]}
    var scene := load(path) as PackedScene
    if scene == null:
        return {"root": null, "failures": ["required model is not a scene"]}
    var root := scene.instantiate() as Node3D
    var contract: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTRACT))
    if not contract is Dictionary:
        root.free()
        return {"root": null, "failures": ["required interface invalid"]}
    var failures := validate(root, contract)
    if not failures.is_empty():
        root.free()
        return {"root": null, "failures": failures}
    return {"root": root, "failures": failures}
