extends RefCounted
## Presentation-only planted step turns. Gameplay owns root yaw/position. One
## support foot stays in world space while the other takes purposeful steps, capped at 90 degrees standing / 75 crouched.
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var initialized:=false
var anchors:Dictionary={}
var neutral:Dictionary={}
var foot_yaw:Dictionary={}
var swing:=""
var next_side:="R"
var swing_time:=0.0
var swing_from:=Transform3D.IDENTITY
var swing_to:=Transform3D.IDENTITY
var target_yaw:=0.0
var hip_yaw:=0.0
var upper_yaw:=0.0
var root_position:=Vector3.ZERO
var completed_steps:=0
var active:=false
var last_root_yaw:=0.0
var root_rate:=0.0
var settled_time:=0.0
const STAND_STEP_ANGLE:=90.0
const CROUCH_STEP_ANGLE:=75.0
const STAND_STEP_TIME:=.24
const CROUCH_STEP_TIME:=.27
var swing_duration:=STAND_STEP_TIME
func reset() -> void:
    initialized=false;active=false;swing="";root_rate=0.0;settled_time=0.0
static func yaw_of(basis:Basis) -> float:return atan2(basis.z.x,basis.z.z)
func apply(sk:Skeleton3D,root:Transform3D,delta:float,speed:float,crouched:bool) -> void:
    var root_yaw:=yaw_of(root.basis)
    if speed>.12:
        reset();return
    if initialized and root.origin.distance_to(root_position)>.15:reset()
    if not initialized:
        for side:String in ["L","R"]:
            var f:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("foot."+side))
            anchors[side]=f;neutral[side]=root.affine_inverse()*f;foot_yaw[side]=root_yaw
        root_position=root.origin;hip_yaw=root_yaw;upper_yaw=root_yaw;last_root_yaw=root_yaw;initialized=true
    root_rate=angle_difference(last_root_yaw,root_yaw)/maxf(delta,.001)
    last_root_yaw=root_yaw
    settled_time=settled_time+delta if absf(root_rate)<deg_to_rad(3) else 0.0
    # Accumulate a useful stride instead of chasing every 8-degree root change.
    # A final alignment step is allowed once the command has stopped.
    var threshold:=deg_to_rad(4 if settled_time>.12 else (22 if crouched else 24))
    var stride_limit:=deg_to_rad(CROUCH_STEP_ANGLE if crouched else STAND_STEP_ANGLE)
    if swing=="":
        var error:float=angle_difference(foot_yaw[next_side],root_yaw)
        var other:="L" if next_side=="R" else "R"
        if absf(error)<threshold and absf(angle_difference(foot_yaw[other],root_yaw))>threshold:next_side=other;error=angle_difference(foot_yaw[next_side],root_yaw)
        if absf(error)>threshold:
            swing=next_side;swing_time=0.0;swing_from=anchors[swing]
            var lead:=clampf(root_rate*.16,-deg_to_rad(12),deg_to_rad(12))
            if signf(lead)!=signf(error):lead=0.0
            target_yaw=foot_yaw[swing]+clampf(error+lead,-stride_limit,stride_limit)
            swing_duration=CROUCH_STEP_TIME if crouched else STAND_STEP_TIME
            var n:Transform3D=neutral[swing]
            swing_to=Transform3D(Basis(Vector3.UP,target_yaw)*n.basis,root.origin+Basis(Vector3.UP,target_yaw)*n.origin)
    active=swing!="" or absf(angle_difference(hip_yaw,root_yaw))>deg_to_rad(1)
    if not active:
        # Do not lock ordinary idle/breathing when no turn was ever requested.
        return
    if swing!="":
        var duration:=swing_duration
        swing_time=minf(swing_time+delta,duration)
        var fraction:=swing_time/duration;var ease:=fraction*fraction*(3.0-2.0*fraction)
        var f:=swing_from.interpolate_with(swing_to,ease)
        f.origin.y+=pow(sin(PI*fraction),2.0)*(.055 if crouched else .070) # zero vertical speed at takeoff/landing
        anchors[swing]=f
        if swing_time>=duration:
            anchors[swing]=swing_to;foot_yaw[swing]=target_yaw
            next_side="L" if swing=="R" else "R";swing="";completed_steps+=1
    var stance:float=foot_yaw.L+angle_difference(foot_yaw.L,foot_yaw.R)*.5
    var hip_target:=stance+clampf(angle_difference(stance,root_yaw),-deg_to_rad(16),deg_to_rad(16))
    # A circular mean can switch branches while the feet straddle180deg.
    # A pelvis cannot follow that instantaneous target faster than the authored
    # bounded stepping cadence. Bound presentation yaw only; gameplay yaw stays
    # authoritative and feet retain their exact world anchors.
    var smooth_target:=lerp_angle(hip_yaw,hip_target,1.0-exp(-delta*10.0))
    hip_yaw=rotate_toward(hip_yaw,smooth_target,stride_limit/swing_duration*delta)
    var pelvis:=sk.find_bone("pelvis")
    var relative:=angle_difference(root_yaw,hip_yaw)
    # Animation pelvis has a horizontal stance offset (especially crouched).
    # Feet and pelvis yaw follow the stepped presentation heading, so the
    # pelvis position must use the SAME heading, not the authoritative root's
    # instant180 command. Otherwise the body teleports across planted feet.
    var world_pelvis:Vector3=sk.to_global(sk.get_bone_global_pose(pelvis).origin)
    var followed:Vector3=root.origin+Basis(Vector3.UP,relative)*(world_pelvis-root.origin)
    var parent:=sk.get_bone_parent(pelvis)
    var parent_pose:Transform3D=sk.get_bone_global_pose(parent) if parent>=0 else Transform3D.IDENTITY
    sk.set_bone_pose_position(pelvis,parent_pose.affine_inverse()*sk.to_local(followed))
    sk.force_update_all_bone_transforms()
    S.set_global_basis(sk,pelvis,Basis(Vector3.UP,relative)*sk.get_bone_global_pose(pelvis).basis)
    # Weight is supported over the planted leg, not a rigid rotating mannequin.
    if swing!="":
        var p:=sk.get_bone_pose_position(pelvis)
        var offset:=Vector3((.018 if swing=="R" else -.018)*sin(PI*swing_time/swing_duration),0,0)
        # Weight transfer belongs to the same stepped pelvis heading too.
        # Root-space x flips by180 before planted feet/pelvis can follow.
        var parent_basis:Basis=sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
        p+=parent_basis.inverse()*Basis(Vector3.UP,relative)*offset
        sk.set_bone_pose_position(pelvis,p);sk.force_update_all_bone_transforms()
    var chest_lead:=clampf(angle_difference(hip_yaw,root_yaw),-deg_to_rad(10),deg_to_rad(10))
    var chest:=sk.find_bone("spine02")
    S.set_global_basis(sk,chest,Basis(Vector3.UP,chest_lead)*sk.get_bone_global_pose(chest).basis)
    upper_yaw=hip_yaw+chest_lead
    # Keep a small bend reserve. A straight idle knee cannot reach a planted
    # ankle after hip yaw/weight transfer without skating several millimetres.
    var lower:=0.0
    for side:String in ["L","R"]:
        var ankle:Vector3=sk.to_local(anchors[side].origin)
        var hip:=S.point(sk,"upperleg01."+side)
        var knee:=S.point(sk,"lowerleg01."+side)
        var foot:=S.point(sk,"foot."+side)
        var reach:=hip.distance_to(knee)+knee.distance_to(foot)-.012
        var horizontal:=Vector2(hip.x-ankle.x,hip.z-ankle.z).length_squared()
        var allowed:=sqrt(maxf(.001,reach*reach-horizontal))
        lower=maxf(lower,hip.y-ankle.y-allowed)
    if lower>0:
        var p:=sk.get_bone_pose_position(pelvis);p.y-=minf(lower,.08)
        sk.set_bone_pose_position(pelvis,p);sk.force_update_all_bone_transforms()
    for side:String in ["L","R"]:
        var goal:Transform3D=sk.global_transform.affine_inverse()*anchors[side]
        var pole:=S.point(sk,"upperleg01."+side)+Basis(Vector3.UP,relative)*Vector3(0,-.15,.70)
        S.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,goal,pole)
