extends RefCounted
## Ordered native-pose authoring. Pelvis is the only translated bone; limbs retain
## their measured lengths. Feet follow explicit support paths, not pose lerp drift.
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const U=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
var poses:Dictionary={}
var feet:Dictionary={}
var hands:Dictionary={}
func build(sk:Skeleton3D,cache:Dictionary) -> void:
    var saved:=S.snapshot(sk)
    for key:String in ["stand","one","both"]:
        S.apply(sk,cache.ready_idle if key!="both" else cache.kneel_hands_up)
        var hip:=sk.find_bone("pelvis")
        if key=="one":
            var p:=sk.get_bone_pose_position(hip);p.y-=.305;p.z-=.045
            sk.set_bone_pose_position(hip,p);sk.force_update_all_bone_transforms()
            for side:String in ["R","L"]:
                var f:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
                var kneel:bool=side=="R"
                f.origin=Vector3(-.19 if side=="R" else .20,.18 if kneel else .07377,-.40 if kneel else .23)
                if kneel:
                    S.apply(sk,cache.kneel_hands_up)
                    f.basis=sk.get_bone_global_pose(sk.find_bone("foot.R")).basis
                    S.apply(sk,cache.ready_idle);sk.set_bone_pose_position(hip,p);sk.force_update_all_bone_transforms()
                S.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,f,Vector3(f.origin.x,.08,.85))
        poses[key]=S.snapshot(sk);feet[key]={}
        for side:String in ["L","R"]:feet[key][side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
    for key:String in ["up","behind"]:
        S.apply(sk,cache.kneel_hands_up if key=="up" else cache.cuffed_idle)
        hands[key]={};var pelvis:=S.point(sk,"pelvis")
        for side:String in ["L","R"]:
            var h:=sk.get_bone_global_pose(sk.find_bone("wrist."+side));h.origin-=pelvis;hands[key][side]=h
    S.apply(sk,saved)
func lower_weapon(sk:Skeleton3D,support:Transform3D,butt:Vector3,entry:Array[Transform3D],amount:float) -> void:
    S.apply(sk,entry)
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    var actual:=hand.basis.y.normalized();var flat:=Vector3(actual.x,0,actual.z).normalized()
    var desired:=flat*cos(deg_to_rad(-58))+Vector3.UP*sin(deg_to_rad(-58))
    var turn:=Basis(Quaternion.IDENTITY.slerp(Quaternion(actual,desired),amount))
    var anchor:=hand*butt;hand=Transform3D(turn*hand.basis,anchor+turn*(hand.origin-anchor))
    for side:String in ["R","L"]:S.arm(sk,side,hand if side=="R" else hand*support,S.point(sk,"upperarm01."+side)+Vector3(-.12 if side=="R" else .12,-.45,.15))
func apply(sk:Skeleton3D,sample:Dictionary,entry:Array[Transform3D],entry_feet:Dictionary,entry_hands:Dictionary) -> void:
    var mode:String=sample.mode
    var a:String="stand";var b:String="stand";var mix:=0.0
    if mode=="surrender":
        if sample.both_knees>0:a="one";b="both";mix=sample.both_knees
        else:b="one";mix=sample.one_knee
    elif mode in ["tied","cuffed"]:a="both";b="both"
    elif mode=="cuff":a="entry";b="both";mix=sample.cuff_body
    elif mode in ["rise","standing_bound"]:a="both";b="stand";mix=sample.stand_up
    var pa:Array=entry if a=="entry" else poses[a]
    var pb:Array=poses[b]
    for i in sk.get_bone_count():
        sk.set_bone_pose_rotation(i,pa[i].basis.get_rotation_quaternion().slerp(pb[i].basis.get_rotation_quaternion(),mix))
        sk.set_bone_pose_position(i,pa[i].origin.lerp(pb[i].origin,mix))
    sk.force_update_all_bone_transforms()
    for side:String in ["L","R"]:
        var fa:Transform3D=entry_feet[side] if a=="entry" else feet[a][side]
        var fb:Transform3D=feet[b][side]
        var goal:=fa.interpolate_with(fb,mix)
        # The lifting foot clears the ground before moving; support foot stays
        # planted. Endpoint changes are explicit and no bone is stretched.
        if fa.origin.distance_to(fb.origin)>.06:goal.origin.y+=sin(PI*mix)*.055
        S.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,goal,Vector3(goal.origin.x,.08,.85))
    var hip:=S.point(sk,"pelvis")
    for side:String in ["L","R"]:
        var up:Transform3D=hands.up[side];up.origin+=hip
        var behind:Transform3D=hands.behind[side];behind.origin+=hip
        var down:=behind;down.origin=hip+Vector3(.30 if side=="L" else -.30,.06,.12)
        var hand:Transform3D=up
        if mode=="surrender":
            if sample.raise<1:hand=entry_hands[side].interpolate_with(up,sample.raise)
        elif mode=="cuff":
            hand=entry_hands[side].interpolate_with(down,sample.hands_down)
            if sample.hands_behind>0:hand=down.interpolate_with(behind,sample.hands_behind)
        else:hand=behind
        S.arm(sk,side,hand,hip+Vector3(.42 if side=="L" else -.42,.30,-.12 if mode!="surrender" else .15))
    if mode=="surrender":
        var chest:=sk.find_bone("spine02")
        S.set_global_basis(sk,chest,Basis(Vector3.BACK,sample.tremble_roll)*sk.get_bone_global_pose(chest).basis)
        var facing:=sk.global_basis*Basis(Vector3.UP,sample.glance_yaw)*Vector3.BACK
        U.orient_head(sk,facing)

func bind_hands(sk:Skeleton3D) -> void:
    var hip:=S.point(sk,"pelvis")
    for side:String in ["L","R"]:
        var hand:Transform3D=hands.behind[side];hand.origin+=hip
        S.arm(sk,side,hand,hip+Vector3(.42 if side=="L" else -.42,.30,-.12))
