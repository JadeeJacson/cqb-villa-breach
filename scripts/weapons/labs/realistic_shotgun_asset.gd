extends RefCounted
## Tube-fed shotgun art candidate. Reuses the shared optic installer and semantic
## node lookup, but deliberately does not pretend to satisfy the box-magazine
## contract used by AR/AK.

const SharedAsset := preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const BASE := "res://assets/models/weapons/realism_v1/shotgun/"
const REQUIRED_ANCHORS := [
    "WPN_Grip_R", "WPN_Support_L", "WPN_Muzzle", "WPN_EjectionPort",
    "WPN_OpticSocket", "WPN_StockContact", "WPN_SightRear", "WPN_SightFront",
    "WPN_ShellLoadPort", "WPN_ShellInsert", "WPN_ShellGrip_L",
    "WPN_Bolt", "WPN_Pump",
]


static func _vector3(row: Array) -> Vector3:
    return Vector3(float(row[0]), float(row[1]), float(row[2]))


static func _load_contract(base_path: String) -> Dictionary:
    var path := base_path.path_join("interface.json")
    if not FileAccess.file_exists(path):
        return {}
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
    return parsed if parsed is Dictionary else {}


static func _ensure_contract_anchors(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    for label in REQUIRED_ANCHORS:
        if SharedAsset.find_named(root, label) != null:
            continue
        var row: Dictionary = (contract.get("anchors", {}) as Dictionary).get(label, {})
        var parent := SharedAsset.find_named(root, String(row.get("parent", "")))
        var position: Array = row.get("position", [])
        if parent == null or position.size() != 3:
            errors.append("cannot create contract anchor " + label)
            continue
        var anchor := Node3D.new()
        anchor.name = label
        anchor.position = _vector3(position)
        parent.add_child(anchor)
    return errors


static func validate(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    var body := SharedAsset.find_named(root, "WPN_Body")
    if body == null:
        return ["missing WPN_Body"]
    if not root.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("root is not identity")
    if not body.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("body is not identity")
    if SharedAsset.find_named(root, "WPN_Magazine") != null:
        errors.append("tube-fed shotgun exposes false detachable magazine")
    var capability: String = String((contract.get("capabilities", {}) as Dictionary).get("detachable_magazine", ""))
    if not capability.begins_with("not_applicable"):
        errors.append("detachable magazine exception is not documented")
    for label in REQUIRED_ANCHORS:
        var anchor := SharedAsset.find_named(root, label)
        var row: Dictionary = (contract.get("anchors", {}) as Dictionary).get(label, {})
        if anchor == null or row.is_empty():
            errors.append("missing anchor " + label)
            continue
        var position: Array = row.get("position", [])
        if position.size() != 3 or not anchor.position.is_equal_approx(_vector3(position)):
            errors.append("anchor transform mismatch " + label)
        if not anchor.basis.is_equal_approx(Basis.IDENTITY):
            errors.append("anchor basis mismatch " + label)
        if anchor.get_parent() == null or anchor.get_parent().name != row.get("parent", ""):
            errors.append("anchor parent mismatch " + label)
    for target in ["ART_core", "ART_foreend", "ART_furniture", "ART_sights", "ART_shell"]:
        var node := SharedAsset.find_named(root, target)
        if node == null or node.get_child_count() == 0:
            errors.append("missing geometry module " + target.trim_prefix("ART_"))
    var sight_rear := SharedAsset.find_named(root, "WPN_SightRear")
    var sight_front := SharedAsset.find_named(root, "WPN_SightFront")
    if sight_rear != null and sight_front != null and sight_rear.position.distance_to(sight_front.position) < 0.1:
        errors.append("mechanical sight line is degenerate")
    return errors


static func instantiate_checked(base_path: String = BASE, options: Dictionary = {}) -> Dictionary:
    var contract := _load_contract(base_path)
    if contract.get("interface_version", "") != "realism-shotgun-v1":
        return {"root": null, "failures": ["invalid shotgun interface namespace"], "contract": {}, "optic": null}
    var core_path := base_path.path_join("core.gltf")
    if not ResourceLoader.exists(core_path):
        return {"root": null, "failures": ["missing core.gltf"], "contract": contract, "optic": null}
    var core = load(core_path)
    if not core is PackedScene:
        return {"root": null, "failures": ["core not PackedScene"], "contract": contract, "optic": null}
    var root: Node3D = core.instantiate()
    var errors: Array[String] = []
    for row in contract.get("modules", []):
        var file := String(row.get("file", ""))
        if file == "core.gltf":
            continue
        var target := SharedAsset.find_named(root, String(row.get("target", "")))
        var path := base_path.path_join(file)
        if target == null or not ResourceLoader.exists(path):
            errors.append("invalid module " + file)
            continue
        var resource = load(path)
        if not resource is PackedScene:
            errors.append("module not PackedScene " + file)
            continue
        target.add_child((resource as PackedScene).instantiate())
    errors.append_array(_ensure_contract_anchors(root, contract))
    errors.append_array(validate(root, contract))
    var optic_result := {"node": null, "failures": []}
    if errors.is_empty():
        optic_result = SharedAsset.set_optic(root, String(options.get("optic", "none")))
        errors.append_array(optic_result["failures"])
    if not errors.is_empty():
        root.free()
        return {"root": null, "failures": errors, "contract": contract, "optic": null}
    return {"root": root, "failures": [], "contract": contract, "optic": optic_result["node"]}