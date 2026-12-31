extends RefCounted
## Pistol capability-specific loader; shared rifle validator is unchanged.
const BASE := "res://assets/models/weapons/realism_v1/pistol/"
const Shared := preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const Catalog := preload("res://scripts/weapons/weapon_attachment_catalog.gd")

static func load_checked(optic_id: String = "none") -> Dictionary:
    var data = JSON.parse_string(FileAccess.get_file_as_string(BASE + "interface.json"))
    if not data is Dictionary or data.get("interface_version", "") != "realism-pistol-v1":
        return {"root": null, "failures": ["invalid pistol interface"]}
    var resource = load(BASE + "core.gltf")
    if not resource is PackedScene:
        return {"root": null, "failures": ["missing pistol scene"]}
    var root := (resource as PackedScene).instantiate() as Node3D
    for stem in ["slide", "barrel", "magazine"]:
        var parent := Shared.find_named(root, "WPN_" + stem.capitalize())
        var part = load(BASE + stem + ".gltf")
        if parent == null or not part is PackedScene:
            root.free()
            return {"root": null, "failures": ["missing pistol module " + stem]}
        parent.add_child((part as PackedScene).instantiate())
    var errors := validate(root, data)
    if errors.is_empty():
        errors.append_array(set_optic(root, optic_id)["failures"])
    if not errors.is_empty():
        root.free()
        return {"root": null, "failures": errors}
    return {"root": root, "failures": errors, "contract": data}

static func validate(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    errors.append_array(validate_anchors(root, contract))
    if not root.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("pistol root not identity")
    for label in ["WPN_Body", "WPN_Slide", "WPN_Barrel", "WPN_Magazine", "WPN_Trigger", "WPN_SlideRelease"]:
        if Shared.find_named(root, label) == null:
            errors.append("missing module " + label)
    var body := Shared.find_named(root, "WPN_Body")
    if body != null and not body.transform.is_equal_approx(Transform3D.IDENTITY):
        errors.append("body not identity")
    return errors

# The baked view animates the body root, while all twelve local sockets stay invariant.
static func validate_anchors(root: Node3D, contract: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    var required := ["WPN_Grip_R", "WPN_Support_L", "WPN_Magwell", "WPN_MagazineSeated", "WPN_MagazineOut", "WPN_MagazineGrip", "WPN_Muzzle", "WPN_EjectionPort", "WPN_OpticSocket", "WPN_ChargeHandle", "WPN_SightRear", "WPN_SightFront"]
    for label in required:
        if not contract.get("anchors", {}).has(label):
            errors.append("missing contract entry " + label)
    for label in contract.get("anchors", {}).keys():
        var anchor := Shared.find_named(root, String(label))
        var row: Dictionary = contract["anchors"][label]
        if anchor == null:
            errors.append("missing authored anchor " + String(label))
            continue
        var p: Array = row["position"]
        if String(anchor.get_parent().name) != String(row["parent"]) or not anchor.position.is_equal_approx(Vector3(p[0],p[1],p[2])) or not anchor.basis.is_equal_approx(Basis.IDENTITY):
            errors.append("anchor mismatch " + String(label))
    return errors

static func set_optic(root: Node3D, id: String) -> Dictionary:
    # Validate first so rejected requests preserve the current attachment.
    if id not in ["none", "sq01_frameless", "sq02_thinframe"]:
        return {"failures": ["incompatible pistol optic " + id]}
    if id != "none" and Shared.find_named(root, Catalog.OPTIC_SLOT) == null:
        return {"failures": ["missing pistol optic socket"]}
    return Shared.set_optic(root, id)
