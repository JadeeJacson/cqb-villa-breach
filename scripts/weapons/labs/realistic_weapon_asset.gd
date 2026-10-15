extends RefCounted
## Independent art candidates; never a production fallback or a bone writer.
const BASE := "res://assets/models/weapons/realism_v1/"
const ANCHORS := ["WPN_Grip_R","WPN_Support_L","WPN_Magwell","WPN_MagazineSeated","WPN_MagazineOut","WPN_Muzzle","WPN_StockContact","WPN_SightRear","WPN_SightFront","WPN_MagazineGrip"]

static func find_named(node: Node, label: String) -> Node3D:
    if node.name == label and node is Node3D:
        return node
    for child in node.get_children():
        var found := find_named(child,label)
        if found != null:
            return found
    return null

static func validate(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    var body := find_named(root,"WPN_Body")
    var magazine := find_named(root,"WPN_Magazine")
    if body == null or magazine == null:
        errors.append("missing independent body/magazine")
        return errors
    if body.get_parent() != magazine.get_parent():
        errors.append("magazine is not a sibling of body")
    if not root.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("root is not identity")
    if not body.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("body is not identity")
    var installed: Array = contract.get("magazine_installed",[])
    if installed.size() != 3 or not magazine.position.is_equal_approx(Vector3(installed[0],installed[1],installed[2])):
        errors.append("magazine installed transform changed")
    for label in ANCHORS:
        var anchor := find_named(root,label)
        if anchor == null or not contract.get("anchors",{}).has(label):
            errors.append("missing anchor " + label)
            continue
        var row: Dictionary = contract["anchors"][label]
        var p: Array = row["position"]
        if not anchor.position.is_equal_approx(Vector3(p[0],p[1],p[2])) or not anchor.basis.is_equal_approx(Basis.IDENTITY):
            errors.append("anchor transform mismatch " + label)
        if anchor.get_parent().name != row["parent"]:
            errors.append("anchor parent mismatch " + label)
    for part in ["foreend","furniture","magazine","optic"]:
        var group := find_named(root,"ART_"+part)
        if group == null or group.get_child_count() == 0:
            errors.append("missing geometry module " + part)
    return errors

static func instantiate_checked(family: String, base_path: String = BASE) -> Dictionary:
    var errors: Array[String] = []
    if family not in ["ar","ak"]:
        return {"root":null,"failures":["unknown family"],"contract":{}}
    var folder := base_path.path_join(family)
    var contract_path := folder.path_join("interface.json")
    if not FileAccess.file_exists(contract_path):
        return {"root":null,"failures":["missing interface"],"contract":{}}
    var data = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
    if not data is Dictionary or data.get("interface_version","") != "realism-"+family+"-v1":
        return {"root":null,"failures":["invalid interface namespace"],"contract":{}}
    for part in ["core","foreend","furniture","magazine","optic"]:
        if not ResourceLoader.exists(folder.path_join(part+".gltf")):
            errors.append("missing module " + part)
    if not errors.is_empty():
        return {"root":null,"failures":errors,"contract":data}
    var core = load(folder.path_join("core.gltf"))
    if not core is PackedScene:
        return {"root":null,"failures":["core not PackedScene"],"contract":data}
    var root: Node3D = core.instantiate()
    for part in ["foreend","furniture","magazine","optic"]:
        var parent := find_named(root,"ART_"+part)
        var resource = load(folder.path_join(part+".gltf"))
        if parent == null or not resource is PackedScene:
            errors.append("invalid module " + part)
            continue
        parent.add_child(resource.instantiate())
    errors.append_array(validate(root,data))
    if not errors.is_empty():
        root.free()
        return {"root":null,"failures":errors,"contract":data}
    return {"root":root,"failures":errors,"contract":data}
