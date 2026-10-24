extends SceneTree
const Candidate=preload("res://scripts/characters/hold/pose_solver.gd")
const Reference=preload("res://tests/fixtures/character_pose_solver_reference.gd")
var checks:=0
var failures:=0
func check(value:bool,label:String) -> void:
    checks+=1
    if not value:failures+=1;print("FAIL ",label)
func skeleton(phase:float,scaled:bool=false) -> Skeleton3D:
    var sk:=Skeleton3D.new()
    # Roll/twist joints BETWEEN solved joints must retain their original pose.
    for name:String in ["root","upper","twist_a","lower","twist_b","end","finger"]:sk.add_bone(name)
    for i in range(1,7):sk.set_bone_parent(i,i-1)
    for i in 7:
        var pos:=Vector3(.02*sin(phase+i),.21 if i>0 else 0.0,.015*cos(phase-i))
        sk.set_bone_rest(i,Transform3D(Basis.IDENTITY,pos))
        sk.set_bone_pose_position(i,pos)
        sk.set_bone_pose_rotation(i,Quaternion.from_euler(Vector3(.12*sin(phase+i),.17*cos(phase-i),.1*sin(phase*.3+i))))
    if scaled:sk.set_bone_pose_scale(2,Vector3(1.12,.94,1.03))
    sk.force_update_all_bone_transforms()
    return sk
func _initialize() -> void:
    var fast_flushes:=0
    var reference_flushes:=0
    for sample in 80:
        var phase:=float(sample)*.173
        var a:=skeleton(phase);var b:=skeleton(phase)
        var shoulder:=a.get_bone_global_pose(1).origin
        var goal:=Transform3D(Basis.from_euler(Vector3(.2*sin(phase),.3,.1)),shoulder+Vector3(.16*cos(phase),.32+.08*sin(phase),.17*sin(phase)))
        var pole:=shoulder+Vector3(-.4,.1,.5)
        Candidate._qa_flushes=0;Reference._qa_flushes=0
        var ea:float=Candidate.limb(a,"upper","lower","end",goal,pole)
        var eb:float=Reference.limb(b,"upper","lower","end",goal,pole)
        fast_flushes+=Candidate._qa_flushes;reference_flushes+=Reference._qa_flushes
        check(absf(ea-eb)<.00002,"end residual equivalence "+str(sample))
        for i in 7:
            var x:=a.get_bone_global_pose(i);var y:=b.get_bone_global_pose(i)
            check(x.origin.distance_to(y.origin)<.00002,"position "+str(sample)+"/"+str(i))
            check(x.basis.is_equal_approx(y.basis),"basis "+str(sample)+"/"+str(i))
        check(Candidate._qa_flushes<=1,"one explicit full refresh per conformal limb "+str(sample))
        a.free();b.free()
    check(fast_flushes<reference_flushes,"strict barrier reduction, not just geometric equivalence")
    for sample in 8:
        var a:=skeleton(sample*.2,true);var b:=skeleton(sample*.2,true)
        var goal:=Transform3D(Basis.IDENTITY,Vector3(.15,.6,.2));var pole:=Vector3(-.4,.5,.3)
        Candidate.limb(a,"upper","lower","end",goal,pole);Reference.limb(b,"upper","lower","end",goal,pole)
        for i in 7:
            check(a.get_bone_global_pose(i).is_equal_approx(b.get_bone_global_pose(i)),"nonuniform scale equivalence "+str(sample)+"/"+str(i))
        a.free();b.free()
    print("barriers candidate=",fast_flushes," reference=",reference_flushes," samples=80")
    print("CHARACTER_SOLVER_CHECKS_DONE checks=",checks," failures=",failures)
    quit(1 if failures else 0)
