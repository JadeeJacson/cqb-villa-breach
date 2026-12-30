extends RefCounted
## Independent art candidates; never a production fallback or a bone writer.
## Optional accessories attach through semantic sockets shared by every gun family.
const BASE := "res://assets/models/weapons/realism_v1/"
const AttachmentCatalog = preload("res://scripts/weapons/weapon_attachment_catalog.gd")
const REQUIRED_ANCHORS := ["WPN_Grip_R","WPN_Support_L","WPN_Magwell","WPN_MagazineSeated","WPN_MagazineOut","WPN_Muzzle","WPN_StockContact","WPN_SightRear","WPN_SightFront","WPN_MagazineGrip"]
const EMBEDDED_OPTIC_PREFIXES := ["Reflex", "OpticFoot", "OpticHousing", "OpticFrontRim", "OpticRearRim", "OpticTurret", "OpticTopDial", "CoatedOpticLens"]
const ATTACHED_OPTIC_NAME := "WPN_OpticAttachment"

static func find_named(node: Node, label: String) -> Node3D:
    if node.name == label and node is Node3D:
        return node
    for child in node.get_children():
        var found := find_named(child,label)
        if found != null:
            return found
    return null

static func _vector3(row: Array) -> Vector3:
    return Vector3(float(row[0]),float(row[1]),float(row[2]))

static func _ensure_contract_anchors(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    for key in (contract.get("anchors",{}) as Dictionary).keys():
        var label := String(key)
        if find_named(root,label) != null: continue
        var row: Dictionary = contract["anchors"][label]
        var parent := find_named(root,String(row.get("parent","")))
        var position: Array = row.get("position",[])
        if parent == null or position.size() != 3:
            errors.append("cannot create contract anchor " + label)
            continue
        var anchor := Node3D.new()
        anchor.name = label
        anchor.position = _vector3(position)
        parent.add_child(anchor)
    return errors

static func _set_embedded_optic_visible(node: Node, value: bool) -> void:
    var label := String(node.name)
    for prefix in EMBEDDED_OPTIC_PREFIXES:
        if label.begins_with(prefix) and node is Node3D:
            (node as Node3D).visible = value
            break
    for child in node.get_children():
        _set_embedded_optic_visible(child,value)

static func _set_mechanical_sights_visible(node: Node, value: bool) -> void:
    var label := String(node.name)
    for prefix in ["RearSight", "FrontSight", "RearAperture", "FrontPost", "IronSight", "SightRear", "SightFront"]:
        if label.contains(prefix):
            if node is GeometryInstance3D:
                (node as GeometryInstance3D).visible = value
            break
    for child in node.get_children():
        _set_mechanical_sights_visible(child, value)


static func set_optic(root: Node3D, optic_id: String) -> Dictionary:
    var definition := AttachmentCatalog.optic_definition(optic_id)
    if definition.is_empty():
        return {"node":null,"failures":["unknown optic " + optic_id]}
    # Stage and validate the replacement before touching the currently usable sight.
    # Failed selection must leave both geometry and ownership unchanged.
    var socket: Node3D = null
    var optic: Node3D = null
    if optic_id not in ["none", "embedded"]:
        socket = find_named(root,AttachmentCatalog.OPTIC_SLOT)
        if socket == null:
            return {"node":null,"failures":["missing optic socket"]}
        var scene_path := String(definition.get("scene", ""))
        if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
            return {"node":null,"failures":["missing optic scene " + optic_id]}
        optic = AttachmentCatalog.instantiate_optic(optic_id)
        if optic == null:
            return {"node":null,"failures":["failed to instantiate optic " + optic_id]}
    var previous := find_named(root,ATTACHED_OPTIC_NAME)
    if previous != null:
        previous.get_parent().remove_child(previous)
        previous.free()
    _set_embedded_optic_visible(root,optic_id == "embedded")
    _set_mechanical_sights_visible(root,optic_id in ["none", "embedded"])
    if optic == null:
        return {"node":null,"failures":[]}
    optic.name = ATTACHED_OPTIC_NAME
    socket.add_child(optic)
    optic.transform = Transform3D.IDENTITY
    return {"node":optic,"failures":[]}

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
    if installed.size() != 3 or not magazine.position.is_equal_approx(_vector3(installed)):
        errors.append("magazine installed transform changed")
    var labels: Array[String] = []
    for required in REQUIRED_ANCHORS:
        labels.append(String(required))
    for key in (contract.get("anchors",{}) as Dictionary).keys():
        var label := String(key)
        if not labels.has(label): labels.append(label)
    for label in labels:
        var anchor := find_named(root,label)
        if anchor == null or not contract.get("anchors",{}).has(label):
            errors.append("missing anchor " + label)
            continue
        var row: Dictionary = contract["anchors"][label]
        var position: Array = row.get("position",[])
        if position.size() != 3 or not anchor.position.is_equal_approx(_vector3(position)) or not anchor.basis.is_equal_approx(Basis.IDENTITY):
            errors.append("anchor transform mismatch " + label)
        if anchor.get_parent().name != row["parent"]:
            errors.append("anchor parent mismatch " + label)
    for part in ["foreend","furniture","magazine","optic"]:
        var group := find_named(root,"ART_"+part)
        if group == null or group.get_child_count() == 0:
            errors.append("missing geometry module " + part)
    return errors

static func instantiate_checked(family: String, base_path: String = BASE, options: Dictionary = {}) -> Dictionary:
    var errors: Array[String] = []
    if family not in ["ar","ak","smg","br01","qbz"]:
        return {"root":null,"failures":["unknown family"],"contract":{},"optic":null}
    var folder := base_path.path_join(family)
    var contract_path := folder.path_join("interface.json")
    if not FileAccess.file_exists(contract_path):
        return {"root":null,"failures":["missing interface"],"contract":{},"optic":null}
    var data = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
    if not data is Dictionary or data.get("interface_version","") != "realism-"+family+"-v1":
        return {"root":null,"failures":["invalid interface namespace"],"contract":{},"optic":null}
    for part in ["core","foreend","furniture","magazine","optic"]:
        if not ResourceLoader.exists(folder.path_join(part+".gltf")):
            errors.append("missing module " + part)
    if not errors.is_empty():
        return {"root":null,"failures":errors,"contract":data,"optic":null}
    var core = load(folder.path_join("core.gltf"))
    if not core is PackedScene:
        return {"root":null,"failures":["core not PackedScene"],"contract":data,"optic":null}
    var root: Node3D = core.instantiate()
    for part in ["foreend","furniture","magazine","optic"]:
        var parent := find_named(root,"ART_"+part)
        var resource = load(folder.path_join(part+".gltf"))
        if parent == null or not resource is PackedScene:
            errors.append("invalid module " + part)
            continue
        parent.add_child(resource.instantiate())
    errors.append_array(_ensure_contract_anchors(root,data))
    errors.append_array(validate(root,data))
    var optic_result := {"node":null,"failures":[]}
    if errors.is_empty():
        var optic_default := String((data.get("attachment_slots",{}).get("optic",{}) as Dictionary).get("default","embedded"))
        optic_result = set_optic(root,String(options.get("optic",optic_default)))
        errors.append_array(optic_result["failures"])
    if not errors.is_empty():
        root.free()
        return {"root":null,"failures":errors,"contract":data,"optic":null}
    return {"root":root,"failures":errors,"contract":data,"optic":optic_result["node"]}
