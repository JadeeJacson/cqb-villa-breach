extends Node3D
var checks:=0
var failures:=0
func check(v: bool,label: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[VM-OK] " if v else "[VM-FAIL] ",label)
func _ready() -> void:
    var p:=Player.new();add_child(p);p.set_process(false);p.set_physics_process(false)
    var vm: ViewModelRig=p.weapon_mgr.vm
    vm.set_process(false)
    p.look_delta=Vector2(80,40)
    vm._process(1.0)
    check(vm.position.is_finite() and vm.position.length()<.2,"long draw does not throw gun across screen")
    for frame in 12:
        p.look_delta=Vector2(-80 if frame%2==0 else 80,40)
        vm._process(.5)
    check(vm.position.is_finite() and vm.position.length()<.2,"repeated slow draws keep cosmetic spring bounded")
    check(vm.vm_cam.global_transform.is_equal_approx(p.cam.global_transform),"overlay camera still exactly follows real camera")
    check(p.position==Vector3.ZERO,"cosmetic timing does not move Player")
    print("[VM-DONE] checks=%d failures=%d"%[checks,failures])
    p.free();AudioManager.request_quit(0 if failures==0 else 1)
