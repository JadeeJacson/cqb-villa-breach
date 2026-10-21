extends RefCounted
## Short, event-driven acknowledgements; no gameplay RNG, no independent writer.
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var clock:=10.0
var cooldown:=0.0
var kind:="none"
var point:=Vector3.ZERO
var gesture_allowed:=false
var ring_pose:Dictionary={}
var raised_basis:=Basis.IDENTITY
var last_hand:=Transform3D.IDENTITY
var last_fingers:Dictionary={}
var has_hand:=false
func build(sk:Skeleton3D,cache:Dictionary) -> void:
    var saved:=S.snapshot(sk);S.apply(sk,cache.kneel_hands_up)
    raised_basis=sk.get_bone_global_pose(sk.find_bone("wrist.L")).basis
    var wrist:=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
    var contact:=wrist*Vector3(.057,.111,.038)
    # Fit thumb/index tips on a detached authoring snapshot, then blend only
    # local rotations. Three remaining fingers stay extended and separated.
    for finger:int in [1,2]:
        for iteration in 40:
            for segment:int in [3,2,1]:
                var name:="finger%d-%d.L"%[finger,segment]
                var i:=sk.find_bone(name)
                var end:=sk.get_bone_global_pose(sk.find_bone("finger%d-3.L"%finger))*Vector3(0,.021,0)
                var from:=S.point(sk,name)
                if end.distance_to(contact)<.001:break
                var delta:=Quaternion((end-from).normalized(),(contact-from).normalized())
                delta=Quaternion.IDENTITY.slerp(delta,minf(1.0,.18/maxf(delta.get_angle(),.001)))
                S.set_global_basis(sk,i,Basis(delta)*sk.get_bone_global_pose(i).basis)
    for finger in range(1,6):
        for segment in range(1,4):
            var name:="finger%d-%d.L"%[finger,segment];var i:=sk.find_bone(name)
            ring_pose[name]=sk.get_bone_pose_rotation(i)
    S.apply(sk,saved)
func request(target:Vector3,with_gesture:bool) -> bool:
    if cooldown>0 or not target.is_finite():return false
    point=target;kind="ok" if with_gesture else "nod";clock=0.0;cooldown=3.0
    return true
func advance(delta:float,ack_safe:bool,gesture_safe:bool) -> void:
    cooldown=maxf(0,cooldown-delta)
    if (not ack_safe or (kind=="ok" and not gesture_safe)) and kind not in ["none","return"]:
        kind="return";clock=0.0
    gesture_allowed=gesture_safe
    clock+=delta
    if kind=="return":
        if clock>=.22:kind="none";has_hand=false
    elif clock>=1.35:kind="none";has_hand=false
func weight() -> float:
    if kind=="none":return 0.0
    var enter:=clampf(clock/.28,0,1);var leave:=clampf((1.35-clock)/.35,0,1)
    var x:=minf(enter,leave);return x*x*(3-2*x)
func nod_pitch() -> float:
    if kind in ["none","return"] or clock<.25 or clock>.95:return 0.0
    return deg_to_rad(10)*pow(sin(PI*(clock-.25)/.70),2.0)
func apply_arm(sk:Skeleton3D) -> void:
    if kind=="return" and has_hand:
        var mix:=clampf(clock/.22,0,1);mix=mix*mix*(3-2*mix)
        var current:=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
        S.arm(sk,"L",last_hand.interpolate_with(current,mix),S.point(sk,"upperarm01.L")+Vector3(.30,-.32,.05))
        for name:String in last_fingers:
            var i:=sk.find_bone(name);sk.set_bone_pose_rotation(i,last_fingers[name].slerp(sk.get_bone_pose_rotation(i),mix))
        sk.force_update_all_bone_transforms();return
    if kind!="ok" or not gesture_allowed:return
    var mix:=weight();var current:=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
    var shoulder:=S.point(sk,"upperarm01.L")
    var raised:=Transform3D(raised_basis,shoulder+Vector3(.16,.12,.15))
    S.arm(sk,"L",current.interpolate_with(raised,mix),shoulder+Vector3(.30,-.32,.05))
    for name:String in ring_pose:
        var i:=sk.find_bone(name);sk.set_bone_pose_rotation(i,sk.get_bone_pose_rotation(i).slerp(ring_pose[name],mix))
    sk.force_update_all_bone_transforms()
    last_hand=sk.get_bone_global_pose(sk.find_bone("wrist.L"));has_hand=true
    for name:String in ring_pose:last_fingers[name]=sk.get_bone_pose_rotation(sk.find_bone(name))
