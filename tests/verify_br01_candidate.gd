extends SceneTree
## Run after import: godot --headless --path . --script tests/verify_br01_candidate.gd
## This is a real runtime test, not a green result stub. Execution status is recorded separately.
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
var failures: Array[String] = []
var checks := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok: failures.append(label)
func _initialize() -> void:
    call_deferred("run_checks")
func run_checks() -> void:
    var result := Asset.instantiate_checked("br01")
    check(result["root"] != null,"BR01 assembled candidate")
    if result["root"] == null:
        failures.append_array(result["failures"])
        finish()
        return
    var model: Node3D = result["root"]
    root.add_child(model)
    check(Asset.validate(model,result["contract"]).is_empty(),"contract validates")
    for label in ["WPN_Bolt","WPN_ChargeHandle","WPN_Selector","WPN_DustCover","WPN_OpticSocket","WPN_EjectionPort"]:
        check(Asset.find_named(model,label) != null,"semantic node "+label)
    var rails: Array[Node3D] = []
    for label in ["ReceiverRailSpine","HandguardTopRailSpine","RearSightBase","FrontSightBase"]:
        var node := Asset.find_named(model,label)
        check(node != null,"permanent geometry "+label)
        if node != null: rails.append(node)
    for optic_id in ["none","embedded","sq01_frameless","sq02_thinframe"]:
        var selected := Asset.set_optic(model,optic_id)
        check(selected["failures"].is_empty(),"optic selection "+optic_id)
        for rail in rails: check(rail.is_visible_in_tree(),"permanent rail/sight survives "+optic_id)
        var attachment := Asset.find_named(model,"WPN_OpticAttachment")
        if optic_id.begins_with("sq"):
            check(attachment != null,"shared scene attached "+optic_id)
            if attachment != null: check(attachment.transform.is_equal_approx(Transform3D.IDENTITY),"identity shared mount")
        else: check(attachment == null,"no shared scene for "+optic_id)
    check(not Asset.set_optic(model,"unknown_br01_optic")["failures"].is_empty(),"unknown optic rejected")
    var mag := Asset.find_named(model,"WPN_Magazine")
    var body := Asset.find_named(model,"WPN_Body")
    var magazine_grip := Asset.find_named(model,"WPN_MagazineGrip")
    var before := magazine_grip.global_position
    var mag_transform := mag.transform
    var body_transform := body.global_transform
    mag.position += Vector3.DOWN * .26
    check(magazine_grip.global_position.is_equal_approx(before+Vector3.DOWN*.26),"magazine anchor follows movement")
    check(body.global_transform.is_equal_approx(body_transform),"body stays fixed")
    mag.transform = mag_transform
    check(Asset.validate(model,result["contract"]).is_empty(),"magazine reseated")
    var socket := Asset.find_named(model,"WPN_OpticSocket")
    socket.name = "MissingOpticSocket"
    check(not Asset.set_optic(model,"sq02_thinframe")["failures"].is_empty(),"missing socket rejected")
    socket.name = "WPN_OpticSocket"
    model.free()
    finish()
func finish() -> void:
    print(JSON.stringify({"checks":checks,"failures":failures,"scope":"BR01 candidate import and attachment tests, not FPS acceptance"}))
    quit(0 if failures.is_empty() else 1)
