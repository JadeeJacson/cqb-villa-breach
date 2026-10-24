extends SceneTree
const Asset = preload("res://scripts/weapons/labs/cs01_candidate_asset.gd")
var checks := 0
var failures: Array[String] = []
func check(value: bool, label: String) -> void:
    checks += 1
    if not value: failures.append(label)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var result := Asset.instantiate_checked("cs01")
    check(result.failures.is_empty(), "default load: " + str(result.failures))
    if result.root == null:
        finish()
        return
    var gun: Node3D = result.root
    root.add_child(gun)
    var contract: Dictionary = result.contract
    check(Asset.validate(gun,contract).is_empty(), "strict validation")
    var labels: Dictionary = {}
    var queue: Array[Node] = [gun]
    while not queue.is_empty():
        var n: Node = queue.pop_back()
        if String(n.name).begins_with("WPN_"):
            check(not labels.has(n.name), "unique semantic node " + String(n.name))
            labels[n.name] = true
        queue.append_array(n.get_children())
    var body := Asset.find_named(gun,"WPN_Body")
    var mag := Asset.find_named(gun,"WPN_Magazine")
    var bolt := Asset.find_named(gun,"WPN_Bolt")
    var charge := Asset.find_named(gun,"WPN_ChargeHandle")
    var muzzle := Asset.find_named(gun,"WPN_Muzzle")
    var port := Asset.find_named(gun,"WPN_EjectionPort")
    check(bolt != null and charge != null, "visible action nodes")
    var saved := mag.transform
    var muzzle_saved := muzzle.global_transform
    var port_saved := port.global_transform
    mag.position.y -= float(contract.display_pull_distance)
    check(not mag.transform.is_equal_approx(saved), "independent magazine moves")
    check(muzzle.global_transform.is_equal_approx(muzzle_saved), "magazine does not move muzzle")
    check(port.global_transform.is_equal_approx(port_saved), "magazine does not move ejection port")
    check(Asset.find_named(gun,"WPN_MagazineGrip").get_parent() == mag, "magazine grip follows magazine")
    mag.transform = saved
    check(mag.transform.is_equal_approx(saved), "magazine cancel reset")
    for node in [bolt,charge]:
        var before: Transform3D = node.transform
        node.position.z += 0.025
        check(not node.transform.is_equal_approx(before), "cosmetic action moves " + String(node.name))
        check(muzzle.global_transform.is_equal_approx(muzzle_saved), "cosmetic action preserves muzzle " + String(node.name))
        node.transform = before
        check(node.transform.is_equal_approx(before), "cosmetic action reset " + String(node.name))
    var embedded := Asset.find_named(gun,"ReflexMount")
    check(embedded != null and not embedded.visible, "default no embedded optic")
    var optic_result := Asset.set_optic(gun,"sq01_frameless")
    check(optic_result.failures.is_empty() and optic_result.node != null, "actual shared sq01 loads")
    await process_frame
    var optic: Node3D = optic_result.node
    if optic != null:
        check(optic.transform.is_equal_approx(Transform3D.IDENTITY), "shared optic identity")
        check(optic.get_parent() == Asset.find_named(gun,"WPN_OpticSocket"), "shared optic socket parent")
        check(Asset.find_named(optic,"OPTIC_Aperture") != null, "shared optic aperture")
        check(optic.find_named(optic,"LensReticleSurface") != null, "actual optic lens")
    check(not embedded.visible, "shared optic hides preview geometry")
    check(not Asset.set_optic(gun,"not_registered").failures.is_empty(), "unknown optic rejected")
    check(Asset.find_named(gun,"WPN_OpticAttachment") == optic, "invalid selection preserves current attachment")
    var socket := Asset.find_named(gun,"WPN_OpticSocket")
    socket.name = "MissingSocket"
    check(not Asset.set_optic(gun,"sq01_frameless").failures.is_empty(), "missing socket rejected")
    socket.name = "WPN_OpticSocket"
    check(Asset.set_optic(gun,"none").failures.is_empty(), "none selection")
    check(Asset.find_named(gun,"WPN_OpticAttachment") == null, "attachment removed")
    check(not embedded.visible, "none hides embedded")
    check(muzzle.global_transform.is_equal_approx(muzzle_saved), "optic removal preserves muzzle")
    check(Asset.find_named(gun,"ReceiverRailSpine") != null, "optic removal preserves receiver rail")
    check(Asset.set_optic(gun,"embedded").failures.is_empty() and embedded.visible, "explicit legacy preview optic")
    Asset.set_optic(gun,"none")
    var rear := Asset.find_named(gun,"WPN_SightRear")
    var front := Asset.find_named(gun,"WPN_SightFront")
    check(rear.position.distance_to(front.position) > 0.3, "iron sight baseline")
    check(absf(rear.position.y-front.position.y) < 0.0001, "iron sights same optical height")
    check(Asset.instantiate_checked("smg").root == null, "existing smg deliberately not intercepted")
    var grip := Asset.find_named(gun,"WPN_Grip_R")
    var grip_parent := grip.get_parent()
    grip_parent.remove_child(grip)
    check(not Asset.validate(gun,contract).is_empty(), "missing mandatory anchor fails, no fallback")
    grip_parent.add_child(grip)
    check(Asset.validate(gun,contract).is_empty(), "restored strict contract")
    var glb_path := "res://assets/models/weapons/realism_v1/cs01/CS01-no-optic.glb"
    var single = load(glb_path) if ResourceLoader.exists(glb_path) else null
    check(single is PackedScene, "convenience GLB imports")
    if single is PackedScene:
        var standalone: Node3D = single.instantiate()
        check(standalone.transform.is_equal_approx(Transform3D.IDENTITY), "GLB identity root")
        check(Asset.find_named(standalone,"ReflexMount") == null, "GLB contains no duplicated optic")
        for label in contract.anchors.keys():
            check(Asset.find_named(standalone,String(label)) != null,"GLB anchor " + String(label))
        standalone.free()
    gun.free()
    finish()
func finish() -> void:
    var report := {"engine":Engine.get_version_info().string,"checks":checks,"failures":failures,"scope":"import/module/anchor/attachment and cosmetic transforms only; not full-game ammo, hands or animation acceptance"}
    var file := FileAccess.open("user://cs01-asset-checks.json",FileAccess.WRITE)
    if file == null:
        failures.append("cannot write isolated asset report")
    else:
        file.store_string(JSON.stringify(report,"  ")+"\n")
    print("CS01_GODOT_CHECKS ",JSON.stringify(report))
    quit(0 if failures.is_empty() else 1)
