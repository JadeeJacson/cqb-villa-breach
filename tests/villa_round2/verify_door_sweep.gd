extends Node3D
var checks:=0
var failures:=0
func check(v: bool,label: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[SWEEP-OK] " if v else "[SWEEP-FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var d:=Door.create(self,Vector3.ZERO,1.4,0)
    d.set_meta("ai_open_from",Vector3(0,0,1))
    d.swing_open(Vector3(0,0,1))
    for frame in 60:await get_tree().physics_frame
    var p:=Player.new();p.position=Vector3(.7,0,-.7);add_child(p)
    p.set_physics_process(false);p.set_process(false)
    for frame in 3:await get_tree().physics_frame
    d.close_door()
    var penetrated:=false
    for frame in 60:
        await get_tree().physics_frame
        penetrated=penetrated or d._panel_pose_occupied(d._a,p)
    check(not penetrated,"real rotating panel never enters stationary Player capsule")
    check(d.is_busy and not d.is_closed(),"blocked swing remains pending, not falsely complete")
    check(p.position==Vector3(.7,0,-.7),"no position or capsule edits")
    p.free()
    for frame in 60:await get_tree().physics_frame
    check(d.is_closed() and not d.is_busy,"normal close resumes when physical obstacle clears")
    d.free()
    print("[SWEEP-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
