extends RefCounted

const Shared = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const BASE := "res://assets/models/weapons/special_v1/"
const REQUIRED := ["WPN_Grip_R", "WPN_Support_L", "WPN_Muzzle", "WPN_EjectionPort", "WPN_OpticSocket", "WPN_StockContact", "WPN_SightRear", "WPN_SightFront"]

static func instantiate_checked(id: String) -> Dictionary:
    if id not in ["m490", "ir40"]:
        return {"root": null, "failures": ["unknown special weapon " + id], "contract": {}, "optic": null}
    var folder := BASE.path_join(id)
    var contract_path := folder.path_join("interface.json")
    if not FileAccess.file_exists(contract_path):
        return {"root": null, "failures": ["missing interface"], "contract": {}, "optic": null}
    var contract = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
    if not contract is Dictionary or contract.get("interface_version", "") != "special-" + id + "-v1":
        return {"root": null, "failures": ["invalid interface"], "contract": {}, "optic": null}
    var scene_path := folder.path_join(id + ".gltf")
    if not ResourceLoader.exists(scene_path):
        return {"root": null, "failures": ["missing scene"], "contract": contract, "optic": null}
    var packed = load(scene_path)
    if not packed is PackedScene:
        return {"root": null, "failures": ["scene is not PackedScene"], "contract": contract, "optic": null}
    var root := (packed as PackedScene).instantiate() as Node3D
    var errors := validate(root, contract)
    var optic_result := {"node": null, "failures": []}
    if errors.is_empty():
        optic_result = Shared.set_optic(root, "none")
        errors.append_array(optic_result["failures"])
    if not errors.is_empty():
        root.free()
        return {"root": null, "failures": errors, "contract": contract, "optic": null}
    return {"root": root, "failures": [], "contract": contract, "optic": optic_result["node"]}

static func validate(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    var body := Shared.find_named(root, "WPN_Body")
    if body == null:
        return ["missing WPN_Body"]
    if not root.transform.is_equal_approx(Transform3D.IDENTITY) or not body.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("root/body transform is not identity")
    for label in REQUIRED:
        _validate_node(root, contract.get("anchors", {}), label, errors)
    for label in contract.get("moving_nodes", {}):
        _validate_node(root, contract["moving_nodes"], String(label), errors)
    return errors

static func _validate_node(root: Node3D, rows: Dictionary, label: String, errors: Array[String]) -> void:
    var node := Shared.find_named(root, label)
    var row: Dictionary = rows.get(label, {})
    var p: Array = row.get("position", [])
    if node == null or p.size() != 3:
        errors.append("missing node " + label)
        return
    if node.get_parent() == null or node.get_parent().name != row.get("parent", ""):
        errors.append("parent mismatch " + label)
    if not node.position.is_equal_approx(Vector3(float(p[0]), float(p[1]), float(p[2]))) or not node.basis.is_equal_approx(Basis.IDENTITY):
        errors.append("transform mismatch " + label)
