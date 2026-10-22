extends SceneTree
const Catalog=preload("res://scripts/weapons/weapon_attachment_catalog.gd")
var checks := 0
var failures: Array[String] = []
func check(value: bool, text: String) -> void:
    checks += 1
    if not value: failures.append(text)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    for model in ["sq01_frameless", "sq02_thinframe"]:
        var scene = load("res://assets/models/optics/square_reflex_v1/%s.tscn" % model)
        check(scene is PackedScene,model+" scene")
        if not scene is PackedScene: continue
        var node = scene.instantiate()
        root.add_child(node)
        check(node.lens!=null,model+" actual lens")
        check(node.find_named(node,"OPTIC_Mount")!=null,model+" mount anchor")
        check(node.find_named(node,"OPTIC_Aperture")!=null,model+" aperture anchor")
        check(node.find_named(node,"ThinSquareProtectionFrame")!=null if model=="sq02_thinframe" else node.find_named(node,"ThinSquareProtectionFrame")==null,model+" frame difference")
        var eye := Vector3(0,0.028,0.11844)
        check(node.optical_hit(eye).visible,model+" aligned near")
        check(absf(float(node.optical_hit(eye).distance_m)-0.127)<0.000001,model+" near distance")
        for point in [Vector3(0.02,0.028,0.11844),Vector3(0,0.043,0.11844),Vector3(0.015,0.041,0.11844),Vector3(0,0.028,-0.02)]:
            check(not node.optical_hit(point).visible,model+" off aperture or forward")
        # Rounded square corner is outside but a diagonally inside point is visible.
        check(node.optical_hit(Vector3(0.010,0.035,0.11844)).visible,model+" square corner interior")
        for yaw in [-0.6,0.0,0.7]:
            node.transform = Transform3D(Basis(Vector3.UP,yaw),Vector3(0.1,0.05,-0.3))
            var hit: Dictionary = node.optical_hit(node.to_global(eye))
            check(hit.visible,model+" rotated axis")
            check((hit.point as Vector3).distance_to(node.to_global(Vector3(0,0.028,-0.00856)))<0.000001,model+" projection")
        node.queue_free()
    for id in ["sq01_frameless","sq02_thinframe"]:
        check(not Catalog.optic_definition(id).is_empty(),id+" registry")
        var optic:=Catalog.instantiate_optic(id)
        check(optic!=null,id+" registry instantiate")
        if optic!=null: optic.free()
    print("SQUARE_REFLEX_TEST_DONE ",JSON.stringify({"checks":checks,"failed":failures.size(),"failures":failures,"engine":Engine.get_version_info().string,"scope":"isolated imported meshes, named interfaces and CPU optical points"}))
    quit(0 if failures.is_empty() else 1)
