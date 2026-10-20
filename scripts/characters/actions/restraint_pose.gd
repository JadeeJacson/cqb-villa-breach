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
        if key=="stand":U.natural_stand(sk,1.0)
        var hip:=sk.find_bone("pelvis")
        if key=="one":
            var p:=sk.get_bone_pose_position(hip);p.y-=.425;p.z-=.045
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
    # Native skeleton +Z forward/-X right: modest right-forward release sweep.
    hand.origin+=Vector3(-.10,0,.06)*smoothstep(.35,1.0,amount)
    for side:String in ["R","L"]:S.arm(sk,side,hand if side=="R" else hand*support,S.point(sk,"upperarm01."+side)+Vector3(-.12 if side=="R" else .12,-.45,.15))
func apply(sk:Skeleton3D,sample:Dictionary,entry:Array[Transform3D],entry_feet:Dictionary,entry_hands:Dictionary) -> void:
    var mode:String=sample.mode
    var a:String="stand";var b:String="stand";var mix:=0.0
    if mode=="surrender":
        if sample.both_knees>0:a="one";b="both";mix=sample.both_knees
        else:b="one";mix=sample.one_knee
        if sample.one_knee==0.0:a="entry";b="stand";mix=sample.raise
    elif mode in ["tied","cuffed"]:a="both";b="both"
    elif mode=="cuff":a="entry";b="both";mix=sample.cuff_body
    elif mode in ["rise","standing_bound"]:
        var rise:float=sample.stand_up
        if rise<.40:a="both";b="one";mix=smoothstep(0,.40,rise)
        elif rise<.85:a="one";b="stand";mix=smoothstep(.40,.85,rise)
        else:a="stand";b="stand";mix=smoothstep(.85,1.0,rise)
    var pa:Array=entry if a=="entry" else poses[a]
    var pb:Array=poses[b]
    for i in sk.get_bone_count():
        sk.set_bone_pose_rotation(i,pa[i].basis.get_rotation_quaternion().slerp(pb[i].basis.get_rotation_quaternion(),mix))
        sk.set_bone_pose_position(i,pa[i].origin.lerp(pb[i].origin,mix))
    sk.force_update_all_bone_transforms()
    var goals:Dictionary={}
    for side:String in ["L","R"]:
        var fa:Transform3D=entry_feet[side] if a=="entry" else feet[a][side]
        var fb:Transform3D=feet[b][side]
        # Supported rise: first plant the forward foot while the other knee
        # stays down, rise over that foot, then bring it back only AFTER the
        # rear foot has landed. Never levitate both boots together.
        if mode in ["rise","standing_bound"] and sample.stand_up>=.40:
            if sample.stand_up<.85 and side=="L":fa=feet.one.L;fb=fa
            elif sample.stand_up>=.85 and side=="L":fa=feet.one.L;fb=feet.stand.L
        var goal:=fa.interpolate_with(fb,mix)
        if fa.origin.distance_to(fb.origin)>.06:goal.origin.y+=sin(PI*mix)*.055
        goals[side]=goal
    var lower:=0.0
    for side:String in ["L","R"]:
        var goal:Transform3D=goals[side]
        var upper:=S.point(sk,"upperleg01."+side);var knee:=S.point(sk,"lowerleg01."+side);var ankle:=S.point(sk,"foot."+side)
        var reach:=upper.distance_to(knee)+knee.distance_to(ankle)-.003
        var flat:=Vector2(upper.x-goal.origin.x,upper.z-goal.origin.z).length_squared()
        lower=maxf(lower,upper.y-goal.origin.y-sqrt(maxf(.001,reach*reach-flat)))
    if lower>0:
        var i:=sk.find_bone("pelvis");var p:=sk.get_bone_pose_position(i);p.y-=minf(.08,lower)
        sk.set_bone_pose_position(i,p);sk.force_update_all_bone_transforms()
    for side:String in ["L","R"]:
        var goal:Transform3D=goals[side]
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

static func toss_released_weapon(prop:RigidBody3D,actor_basis:Basis,rng:RandomNumberGenerator=null) -> void:
    if prop==null:return
    # Private presentation randomness, never advance the combat/global stream.
    if rng==null:
        rng=RandomNumberGenerator.new()
        rng.seed=prop.get_instance_id()
    # A casual outward toss, always right-forward, with a different arc/spin.
    # Keep the existing ground damping/settle policy: no ground pinwheel jitter.
    var angle:=deg_to_rad(rng.randf_range(28.0,58.0))
    var speed:=rng.randf_range(2.8,3.5)
    var local_velocity:=Vector3(sin(angle)*speed,rng.randf_range(.50,1.05),-cos(angle)*speed)
    var spin:=Vector3(rng.randf_range(-.85,.85),rng.randf_range(-1.25,1.25),rng.randf_range(-1.0,1.0))
    if spin.length()<.65:spin=Vector3(.55,-.45,.40)
    prop.linear_velocity=actor_basis.orthonormalized()*local_velocity
    prop.angular_velocity=actor_basis.orthonormalized()*spin
    prop.sleeping=false
