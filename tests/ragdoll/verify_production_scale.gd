extends SceneTree
const Ragdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
var checks:=0
var failures:=0
func check(value:bool,label:String)->void:
    checks+=1
    if not value:
        failures+=1
        push_error("FAIL "+label)
func _initialize()->void:call_deferred("run")
func run()->void:
    var sk:=Skeleton3D.new()
    root.add_child(sk)
    sk.add_bone("pelvis")
    var config:={"schema_version":1,"expected_skeleton_bones":1,"total_mass":1.0,
        "segments":[{"part":"pelvis","bone":"pelvis","end_bone":"","tip":[0,.2,0],"mass":1.0,"radius":.05,"joint":"none"}]}
    check(Ragdoll.validate_profile(sk,config)=="","unit scale accepted")
    for sample:Vector3 in [Vector3(.99999,1,.99999),Vector3(.999972,1,.999972),Vector3(1.0005,1,.9995)]:
        sk.basis=Basis.from_scale(sample)
        check(Ragdoll.validate_profile(sk,config)=="","floating-point drift accepted: "+str(sample))
    for sample:Vector3 in [Vector3(1.002,1,1),Vector3(.998,1,1),Vector3(1,1.01,1),Vector3(.5,.5,.5),Vector3(2,2,2)]:
        sk.basis=Basis.from_scale(sample)
        check(Ragdoll.validate_profile(sk,config)=="scaled_skeleton","authored scale rejected: "+str(sample))
    sk.basis=Basis.IDENTITY
    check(Ragdoll.validate_profile(sk,config)=="","scale probes leave valid contract intact")
    sk.free()
    print("[PRODUCTION-SCALE] checks=%d failed=%d"%[checks,failures])
    quit(1 if failures else 0)
