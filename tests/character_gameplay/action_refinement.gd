extends Node3D
const F=preload("res://tests/character_gameplay/refinement_fixture.gd")
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const U=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
const T=preload("res://scripts/characters/actions/turn_in_place.gd")
const R=preload("res://scripts/characters/actions/restraint_timeline.gd")
const P=preload("res://scripts/characters/actions/restraint_pose.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("REFINEMENT_CHECK ",label,": ",value)
func bend(sk:Skeleton3D,side:String) -> float:
    var a:=S.point(sk,"upperleg01."+side);var b:=S.point(sk,"lowerleg01."+side);var c:=S.point(sk,"foot."+side)
    return rad_to_deg((b-a).angle_to(c-b))
func _ready() -> void:run.call_deferred()
func run() -> void:
    var f:=F.make(self);var sk:Skeleton3D=f.sk;var contract:=F.contract()
    var old_knee:=bend(sk,"L");var old_feet:Dictionary={}
    for side:String in ["L","R"]:old_feet[side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
    U.natural_stand(sk,1)
    print("POSTURE_PRE_GAZE ",S.point(sk,"head")," spine01 ",S.point(sk,"spine01")," neck ",S.point(sk,"neck01"))
    U.orient_head(sk,sk.global_basis*Vector3.BACK)
    print("POSTURE_AFTER head=",S.point(sk,"head")," knee=",bend(sk,"L")," old_knee=",old_knee)
    var lumbar:=S.point(sk,"spine01")-S.point(sk,"spine05")
    var upper:=S.point(sk,"neck01")-S.point(sk,"spine01")
    ok(rad_to_deg(atan2(lumbar.z,lumbar.y))>1 and rad_to_deg(atan2(lumbar.z,lumbar.y))<6 and rad_to_deg(atan2(upper.z,upper.y))>10 and rad_to_deg(atan2(upper.z,upper.y))<18,"soft forward waist and rounded upper back, not reverse arch")
    for side:String in ["L","R"]:
        ok(bend(sk,side)>12 and bend(sk,side)<28,"natural standing knee has mild flex "+side)
        ok(S.point(sk,"foot."+side).distance_to(old_feet[side].origin)<.001,"neutral stance preserves planted boot "+side)
    var neutral:=S.snapshot(sk)
    U.natural_stand(sk,0)
    var zero_unchanged:=true
    var zero_pose:=S.snapshot(sk)
    for i in neutral.size():zero_unchanged=zero_unchanged and zero_pose[i].is_equal_approx(neutral[i])
    ok(zero_unchanged,"zero weight leaves moving/crouched poses unchanged")
    for crouched:bool in [false,true]:
        for hz:int in [30,60,120]:
            for sign_turn:float in [-1,1]:
                f.body.rotation.y=0;S.apply(sk,f.cache.crouch_ready if crouched else neutral)
                var turn:=T.new();turn.apply(sk,f.body.global_transform,1.0/hz,0,crouched)
                var drift:=0.0;var lift:=0.0;var stride:=0.0;var last:Dictionary={};var last_swing:="";var settle:=-1.0
                var start_origin:Vector3=f.body.global_position
                for i in hz*3:
                    S.apply(sk,f.cache.crouch_ready if crouched else neutral)
                    f.body.rotation.y=sign_turn*PI
                    turn.apply(sk,f.body.global_transform,1.0/hz,0,crouched)
                    var swing:String=turn.swing
                    if swing!="":stride=maxf(stride,turn.swing_from.origin.distance_to(turn.swing_to.origin))
                    for side:String in ["L","R"]:
                        var foot:Transform3D=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("foot."+side))
                        if last.has(side) and swing!="" and swing==last_swing and side!=swing:drift=maxf(drift,foot.origin.distance_to(last[side].origin))
                        lift=maxf(lift,foot.origin.y-.07377);last[side]=foot
                    last_swing=swing
                    if settle<0 and absf(angle_difference(turn.foot_yaw.L,f.body.rotation.y))<deg_to_rad(5) and absf(angle_difference(turn.foot_yaw.R,f.body.rotation.y))<deg_to_rad(5) and absf(angle_difference(turn.hip_yaw,f.body.rotation.y))<deg_to_rad(4):settle=float(i+1)/hz
                print("TURN_REFINEMENT crouch=",crouched," hz=",hz," sign=",sign_turn," steps=",turn.completed_steps," settle_s=",settle," stride_m=",stride," planted_drift_m=",drift," lift_m=",lift)
                ok(turn.completed_steps<=6 and turn.completed_steps>=4,"180 degree turn uses 4-6 purposeful steps")
                ok(settle>0 and settle<2.35,"both feet and hips finish 180 within 2.35 seconds")
                ok(stride>.16,"large turn makes substantial spatial stride")
                ok(drift<.003,"larger stride retains <=3mm support-foot drift")
                ok(lift>.04 and lift<.09,"larger stride has bounded visible clearance")
                ok(f.body.global_position==start_origin,"presentation never translates gameplay root")
    f.body.rotation.y=0
    S.apply(sk,neutral)
    var pose:=P.new();pose.build(sk,f.cache)
    var entry:=S.snapshot(sk);var feet:Dictionary={};var hands:Dictionary={}
    for side:String in ["L","R"]:feet[side]=sk.get_bone_global_pose(sk.find_bone("foot."+side));hands[side]=sk.get_bone_global_pose(sk.find_bone("wrist."+side))
    var timeline:=R.new();timeline.begin_surrender(true)
    var max_joint_jump:=0.0;var previous:Dictionary={};var max_tremble_rate:=0.0;var last_tremble:=0.0
    var grip_error:=0.0
    for i in 600:
        timeline.advance(1.0/60)
        var v:=timeline.sample()
        if timeline.clock<=R.RELEASE_TIME:
            pose.lower_weapon(sk,contract.support,contract.butt,entry,v.lower)
            var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
            grip_error=maxf(grip_error,(hand*contract.support).origin.distance_to(S.point(sk,"wrist.L")))
            for side:String in ["L","R"]:hands[side]=sk.get_bone_global_pose(sk.find_bone("wrist."+side))
            if timeline.release_pending:timeline.acknowledge_weapon_release()
        else:pose.apply(sk,v,entry,feet,hands)
        for name:String in ["pelvis","head","lowerleg01.L","lowerleg01.R","wrist.L","wrist.R"]:
            var point:=S.point(sk,name)
            if previous.has(name):
                var jump:float=point.distance_to(previous[name])
                if jump>max_joint_jump:
                    max_joint_jump=jump
                    if jump>.06:print("JUMP_DEBUG i=",i," phase=",v.phase," bone=",name," jump=",jump)
            previous[name]=point
        max_tremble_rate=maxf(max_tremble_rate,absf(v.tremble_roll-last_tremble)*60);last_tremble=v.tremble_roll
    print("RESTRAINT_REFINEMENT max_joint_step_m=",max_joint_jump," tremble_rate_deg_s=",rad_to_deg(max_tremble_rate)," release_grip_m=",grip_error)
    ok(max_joint_jump<.065,"lower-kneel-shiver joints remain continuous at 60Hz")
    ok(grip_error<.03,"right-forward sweep preserves two-hand rifle contact")
    ok(rad_to_deg(max_tremble_rate)<6,"shiver angular rate is soft and bounded")
    for side:String in ["L","R"]:ok(S.point(sk,"lowerleg01."+side).y>.04 and S.point(sk,"lowerleg01."+side).y<.17,"both knees remain supported at floor "+side)
    for yaw:float in [0,PI/2,PI,-PI/2]:
        var prop:=RigidBody3D.new();add_child(prop);P.toss_released_weapon(prop,Basis(Vector3.UP,yaw))
        var velocity:=Basis(Vector3.UP,yaw).inverse()*prop.linear_velocity
        ok(velocity.x>1 and velocity.z<-1 and velocity.y>0,"physical toss is actor-relative right-forward "+str(yaw))
        prop.free()
    f.body.free()
    print("[ACTION-REFINEMENT] checks=%d failed=%d"%[checks,failed]);get_tree().quit(failed)
