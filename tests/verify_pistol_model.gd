extends SceneTree
const Asset := preload("res://scripts/weapons/labs/pistol_weapon_asset.gd")
const Shared := preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const View := preload("res://scripts/fps/pistol/pistol_model_view.gd")
const Motion := preload("res://scripts/fps/pistol/pistol_component_motion.gd")
var checks := 0
var failed := 0
func check(ok: bool, text: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("FAIL ",text)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var r := Asset.load_checked()
    check(r["failures"].is_empty(),"asset load")
    if r["root"] == null:
        finish()
        return
    var gun: Node3D = r["root"]
    root.add_child(gun)
    check(Shared.find_named(gun,"WPN_StockContact") == null,"no fake stock")
    for id in ["none","sq01_frameless","sq02_thinframe"]:
        check(Asset.set_optic(gun,id)["failures"].is_empty(),"compatible "+id)
        var installed := Shared.find_named(gun,"WPN_OpticAttachment")
        check((installed == null) == (id == "none"),"optic presence "+id)
        if installed != null:
            check(installed.transform.is_equal_approx(Transform3D.IDENTITY),"identity optic")
            check(installed.get_parent().name == "WPN_OpticSocket","optic on slide socket")
    var old := Shared.find_named(gun,"WPN_OpticAttachment")
    for id in ["embedded","unknown"]:
        check(not Asset.set_optic(gun,id)["failures"].is_empty(),"reject "+id)
        check(Shared.find_named(gun,"WPN_OpticAttachment") == old,"rejected install preserves optic")
    var socket := Shared.find_named(gun,"WPN_OpticSocket")
    var parent := socket.get_parent()
    parent.remove_child(socket)
    check(not Asset.set_optic(gun,"sq01_frameless")["failures"].is_empty(),"missing socket rejects, no fallback")
    check(not Asset.validate(gun,r["contract"]).is_empty(),"missing anchor rejected")
    parent.add_child(socket)
    var muzzle := Shared.find_named(gun,"WPN_Muzzle")
    var local := muzzle.position
    gun.position = Vector3(1,2,3)
    gun.rotation = Vector3(0.2,0.4,0.1)
    check(muzzle.global_position.distance_to(muzzle.get_parent().to_global(local)) < 0.00001,"muzzle follows root")
    var corrupt: Dictionary = r["contract"].duplicate(true)
    corrupt["anchors"].erase("WPN_Muzzle")
    check(not Asset.validate(gun,corrupt).is_empty(),"missing contract anchor entry rejected")
    var bad_port := Shared.find_named(gun,"WPN_EjectionPort")
    bad_port.position.x += 0.01
    check(not Asset.validate(gun,r["contract"]).is_empty(),"wrong port transform rejected")
    gun.free()
    var v = View.new()
    root.add_child(v)
    check(v.failure == "","component view load")
    if v.failure != "":
        v.free()
        finish()
        return
    var initial: Transform3D = v.transform
    check(v.confirmed_shot(2),"normal shot accepted")
    v.advance(0.035)
    check(not v.motion.locked,"normal shot not locked")
    var slide := Shared.find_named(v.weapon,"WPN_Slide")
    var barrel := Shared.find_named(v.weapon,"WPN_Barrel")
    var port := Shared.find_named(v.weapon,"WPN_EjectionPort")
    var port0 := port.global_position
    check(absf(slide.position.z - 0.032)<0.00001,"slide rear peak")
    check(barrel.position.z>0 and barrel.position.y<0,"barrel visual motion")
    v.advance(0.2)
    check(slide.position.is_zero_approx(),"normal shot returns")
    check(port.global_position.distance_to(port0)>0.031,"port follows slide")
    check(v.confirmed_shot(0),"last shot accepted")
    v.advance(0.5)
    check(v.motion.locked and absf(slide.position.z-0.032)<0.00001,"last shot held rear")
    v.advance(100)
    check(v.motion.locked,"no timeout auto unlock")
    check(not v.confirmed_shot(0),"locked slide rejects shot")
    check(not v.release_after_commit(3,false),"uncommitted reload cannot release")
    check(not v.release_after_commit(0,true),"empty reload cannot release")
    v.sample_magazine(1)
    var magazine := Shared.find_named(v.weapon,"WPN_Magazine")
    check(magazine.position.y < -0.18,"magazine out")
    v.reset_from_weapon(0)
    check(v.motion.locked and magazine.position.is_equal_approx(Vector3(0,-.034,.003)),"empty cancel resets mag and preserves lock")
    check(v.release_after_commit(3,true),"committed explicit release")
    v.advance(0.2)
    check(not v.motion.locked and slide.position.is_zero_approx(),"release returns slide")
    v.reset_from_weapon(3)
    check(not v.motion.locked,"loaded switch/death reset")
    check(v.transform == initial,"no second body writer")
    for hz in [30,60,120,240]:
        var m := Motion.new()
        m.shot(1)
        for i in range(hz):m.advance(1.0/hz)
        check(m.sample()["slide"].is_zero_approx() and not m.locked,"cycle fps "+str(hz))
        m.shot(0)
        for i in range(hz):m.advance(1.0/hz)
        check(m.locked and absf(m.sample()["slide"].z-0.032)<0.00001,"lock fps "+str(hz))
    # Projection invariance only: does not prove hand fit or optical occlusion.
    var viewport := SubViewport.new()
    root.add_child(viewport)
    var camera := Camera3D.new()
    viewport.add_child(camera)
    camera.position = Vector3(0,0.057,0.31)
    camera.near = 0.005
    for size in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(1024,768)]:
        viewport.size = size
        for fov in [60.0,68.0,80.0]:
            camera.fov = fov
            var rear := camera.unproject_position(Vector3(0,0.057,0.027))
            var front := camera.unproject_position(Vector3(0,0.057,-0.128))
            check(rear.distance_to(Vector2(size)*0.5)<0.1 and front.distance_to(rear)<0.1,"iron line projection FOV/aspect")
    viewport.free()
    var invalid := Motion.new()
    check(not invalid.shot(-1),"invalid ammo rejected")
    invalid.advance(-1)
    invalid.advance(NAN)
    check(invalid.time == Motion.CYCLE,"invalid delta ignored")
    v.free()
    finish()
func finish() -> void:
    print("[PISTOL-MODEL] checks=%d failed=%d" % [checks,failed])
    quit(1 if failed else 0)
