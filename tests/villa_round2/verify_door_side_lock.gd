extends Node3D
var checks:=0
var failures:=0
func check(v: bool,label: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[SIDE-OK] " if v else "[SIDE-FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var d:=Door.create(self,Vector3.ZERO,1.4,0)
    for side in [-1.0,1.0]:
        d.close_door()
        for frame in 60:await get_tree().physics_frame
        d.swing_open(Vector3(0,1,side))
        for frame in 60:await get_tree().physics_frame
        var tip:=d.tip_world()
        var chosen:=d._dir
        d.push_door_by(.1,Vector3(0,1,-side))
        for frame in 2:await get_tree().physics_frame
        check(d._dir==chosen and d.tip_world().distance_to(tip)<.001,"fully-open body push cannot teleport leaf across doorway")
        d.swing_open(Vector3(0,1,-side))
        for frame in 2:await get_tree().physics_frame
        check(d._dir==chosen and d.tip_world().distance_to(tip)<.001,"repeated hold from opposite side cannot flip leaf")
        d.close_door()
        for frame in 60:await get_tree().physics_frame
        d.crack_open(Vector3(0,1,-side))
        for frame in 60:await get_tree().physics_frame
        check(d._dir==-chosen,"closed leaf can select the other side normally")
    d.free()
    print("[SIDE-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
