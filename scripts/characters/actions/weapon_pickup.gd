extends RefCounted
## Physical, cancellable pickup. This owns no combat state and never moves a body.
## The real discarded prop remains the sole visible weapon until full completion.
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const U=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
const DURATIONS={"observe":.32,"rise":1.30,"approach":8.0,"settle":.24,"kneel":.95,"reach":.72,"grasp":.18,"lift":.85,"support":.32,"stand":1.25,"ready":.28}
var phase:="none"
var clock:=0.0
var elapsed:=0.0
var prop:RigidBody3D
var owner_id:=0
var held:=false
var reason:=""
var contact_error:=INF
var entry:Array[Transform3D]=[]
var reach_start:=Transform3D.IDENTITY
var lift_start:=Transform3D.IDENTITY
var prop_in_hand:=Transform3D.IDENTITY
var attachment_start:=Transform3D.IDENTITY
var grip_floor_y:=-INF
var support_separation:=INF
var entry_right:=Transform3D.IDENTITY
var entry_left:=Transform3D.IDENTITY
var entry_gaze:=Vector3.FORWARD
var support_start:=Transform3D.IDENTITY
var target_origin:=Vector3.ZERO
var target_goal:=Vector3.ZERO
var path_target_distance:=1.2
var path_distance:=.7
var old_mask:=0
var last_position:=Vector3.ZERO
var stuck_time:=0.0
var gaze:=Vector3.FORWARD
var frame_delta:=1.0/60.0
func active() -> bool:return phase!="none"
func enter(next:String) -> void:phase=next;clock=0.0
func amount() -> float:
    var t:=clampf(clock/float(DURATIONS.get(phase,1.0)),0,1)
    return t*t*t*(t*(t*6-15)+10)
func begin(body:CharacterBody3D,item:RigidBody3D,rig) -> bool:
    if active() or not is_instance_valid(item) or item.is_queued_for_deletion():return false
    if not item.has_meta("pickup_grip") or item.has_meta("pickup_owner"):return false
    if body.global_position.distance_to(item.global_position)>5.0:return false
    if item.linear_velocity.length()>.35 or item.angular_velocity.length()>1.0:return false
    var collider:CollisionShape3D
    for child:Node in item.get_children():
        if child is CollisionShape3D and child.shape is BoxShape3D and not child.disabled:
            collider=child;break
    if collider==null:reason="unsupported_shape";return false
    # Drop mesh origins are authored wrist/barrel frames, NOT rigid-body centers.
    # Test the real oriented collider's support distance to the real ground plane.
    var frame:=item.global_transform*collider.transform
    var ground_ray:=PhysicsRayQueryParameters3D.create(frame.origin+Vector3.UP*.45,frame.origin-Vector3.UP*.75,1|4,[body.get_rid(),item.get_rid()])
    var ground:=body.get_world_3d().direct_space_state.intersect_ray(ground_ray)
    if ground.is_empty() or ground.normal.y<cos(deg_to_rad(35.0)):
        reason="unsupported";return false
    var half:Vector3=(collider.shape as BoxShape3D).size*.5
    var normal:Vector3=ground.normal
    var extent:float=absf(normal.dot(frame.basis.x))*half.x+absf(normal.dot(frame.basis.y))*half.y+absf(normal.dot(frame.basis.z))*half.z
    var center_height:float=normal.dot(frame.origin-ground.position)
    var separation:float=center_height-extent
    support_separation=separation
    # Native PhysicsServer contact skin can overlap a thin nominal box (real
    # toss measured -5.47cm) while its collider CENTER remains above support.
    # Reject buried centers, not a valid physical resting contact's padded AABB.
    if center_height<.005 or separation>.18:
        reason="unsupported_height";return false
    grip_floor_y=float(ground.position.y)
    owner_id=body.get_instance_id();prop=item;prop.set_meta("pickup_owner",owner_id)
    target_origin=prop.global_position;last_position=body.global_position;stuck_time=0.0
    path_target_distance=body._nav.target_desired_distance;path_distance=body._nav.path_desired_distance
    old_mask=body.collision_mask;elapsed=0.0;held=false;reason="";contact_error=INF
    entry=S.snapshot(rig.actor.skeleton)
    entry_right=rig.actor.skeleton.get_bone_global_pose(rig.actor.skeleton.find_bone("wrist.R"))
    entry_left=rig.actor.skeleton.get_bone_global_pose(rig.actor.skeleton.find_bone("wrist.L"))
    entry_gaze=rig.gaze_forward();gaze=entry_gaze;frame_delta=1.0/60.0
    enter("observe")
    return true
func valid() -> bool:
    return is_instance_valid(prop) and not prop.is_queued_for_deletion() and int(prop.get_meta("pickup_owner",0))==owner_id
func grip_world() -> Transform3D:
    var goal:Transform3D=prop.global_transform*(prop.get_meta("pickup_grip") as Transform3D)
    # The authored wrist pivot can lie below the floor when the rifle rolls onto
    # its grip. Reach the accessible upper side instead, never through terrain.
    goal.origin.y=maxf(goal.origin.y,grip_floor_y+.055)
    return goal
func advance(delta:float) -> void:
    frame_delta=maxf(delta,0.0);clock+=frame_delta;elapsed+=frame_delta
func look_at_prop(rig,weight:float=1.0) -> void:
    var desired:Vector3=(prop.global_position-rig.gaze_origin()).normalized()
    desired=rig.gaze_forward().slerp(desired,weight).normalized()
    var angle:=gaze.angle_to(desired)
    gaze=gaze.slerp(desired,minf(1.0,frame_delta*2.8/maxf(angle,.0001))).normalized()
    U.orient_head(rig.actor.skeleton,gaze)
func expired() -> bool:return clock>=float(DURATIONS.get(phase,1.0))
func abort(why:String) -> void:
    reason=why
    if is_instance_valid(prop):
        if int(prop.get_meta("pickup_owner",0))==owner_id:prop.remove_meta("pickup_owner")
        if held:
            prop.freeze=false;prop.sleeping=false;prop.linear_velocity=Vector3.ZERO;prop.angular_velocity=Vector3.ZERO
    phase="none";held=false
func restore_nav(body:CharacterBody3D) -> void:
    body._nav.target_desired_distance=path_target_distance;body._nav.path_desired_distance=path_distance
    body._nav_active=false;body.velocity=Vector3.ZERO
func grab(sk:Skeleton3D) -> bool:
    if not valid() or contact_error>.035:return false
    var hand:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    # Preserve the prop's exact contact transform; no attachment-frame snap.
    prop_in_hand=hand.affine_inverse()*prop.global_transform
    attachment_start=prop_in_hand
    prop.freeze=true;prop.linear_velocity=Vector3.ZERO;prop.angular_velocity=Vector3.ZERO
    held=true;lift_start=sk.get_bone_global_pose(sk.find_bone("wrist.R"));enter("grasp")
    return true
func fit_support_foot(rig,foot:Transform3D) -> Transform3D:
    var sk:Skeleton3D=rig.actor.skeleton
    var body:=rig.get_parent() as CharacterBody3D
    var world:=sk.global_transform*foot
    var excluded:Array[RID]=[body.get_rid()]
    if is_instance_valid(prop):excluded.append(prop.get_rid())
    var ray:=PhysicsRayQueryParameters3D.create(world.origin+Vector3.UP*.35,world.origin-Vector3.UP*.65,1|4,excluded)
    var hit:=body.get_world_3d().direct_space_state.intersect_ray(ray)
    if hit.is_empty() or hit.normal.y<cos(deg_to_rad(35.0)):return foot
    var offset:float=hit.position.y-body.global_position.y
    if absf(offset)>.30:return foot
    world.origin.y+=offset
    # Rotate native boot/toe pitch onto the actual support plane, preserving
    # its kneeling contact shape, not forcing every boot flat to world UP.
    world.basis=Basis(Quaternion(Vector3.UP,hit.normal))*world.basis
    return sk.global_transform.affine_inverse()*world
func apply(rig) -> void:
    if not active() or not valid():return
    var sk:Skeleton3D=rig.actor.skeleton
    if phase=="approach":
        # Preserve native locomotion legs/contacts; only lower the empty hands.
        for side:String in ["L","R"]:
            var wrist:=sk.get_bone_global_pose(sk.find_bone("wrist."+side))
            wrist.origin=S.point(sk,"pelvis")+Vector3(.27 if side=="L" else -.27,.18,.20)
            S.arm(sk,side,wrist,S.point(sk,"pelvis")+Vector3(.42 if side=="L" else -.42,.1,.2))
        look_at_prop(rig,.65)
        return
    var pose=rig.restraint_pose
    var t:=amount()
    var a:Array=pose.poses.stand;var b:Array=pose.poses.stand;var mix:=0.0
    if phase=="observe":a=entry;b=entry
    elif phase=="rise":
        if t<.45:a=entry;b=pose.poses.one;mix=t/.45
        else:a=pose.poses.one;b=pose.poses.stand;mix=(t-.45)/.55
    elif phase in ["kneel","reach","grasp","lift","support","stand"]:
        b=pose.poses.one;mix=t if phase=="kneel" else 1.0
        if phase=="stand":mix=1.0-t
    for i in sk.get_bone_count():
        sk.set_bone_pose_position(i,a[i].origin.lerp(b[i].origin,mix))
        sk.set_bone_pose_rotation(i,a[i].basis.get_rotation_quaternion().slerp(b[i].basis.get_rotation_quaternion(),mix))
    sk.force_update_all_bone_transforms()
    if phase=="rise":
        # Reuse the production supported, unbound-hand rise body path.
        pose.apply(sk,{"mode":"rise","stand_up":t},entry,{}, {})
    # Lower a little over the planted forward foot and round through the back.
    var bend_weight:=mix if phase in ["kneel","reach","grasp","lift","support","stand"] else 0.0
    if bend_weight>0:
        var hip:=sk.find_bone("pelvis");var p:=sk.get_bone_pose_position(hip);p.y-=.21*bend_weight
        sk.set_bone_pose_position(hip,p);sk.force_update_all_bone_transforms()
        for bone:String in ["spine05","spine04","spine03","spine02","spine01"]:
            var i:=sk.find_bone(bone)
            S.set_global_basis(sk,i,Basis(Vector3.RIGHT,deg_to_rad({"spine05":38.0,"spine04":14.0,"spine03":12.0,"spine02":10.0,"spine01":8.0}[bone])*bend_weight)*sk.get_bone_global_pose(i).basis)
        for side:String in ["L","R"]:
            var foot:Transform3D=pose.feet.stand[side].interpolate_with(pose.feet.one[side],mix)
            if phase=="kneel":
                var step:=smoothstep(0,.35,t) if side=="L" else smoothstep(.35,1.0,t)
                foot=pose.feet.stand[side].interpolate_with(pose.feet.one[side],step)
                foot.origin.y+=sin(PI*step)*.045
            elif phase=="stand":
                var step:=smoothstep(.75,1.0,t) if side=="L" else smoothstep(0,.75,t)
                foot=pose.feet.one[side].interpolate_with(pose.feet.stand[side],step)
                if side=="L":foot.origin.y+=sin(PI*step)*.045
            foot=fit_support_foot(rig,foot)
            S.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,Vector3(foot.origin.x,.08,.85))
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    if phase=="observe":
        # Gaze, rather than whole-root snap, signals intent before rising.
        look_at_prop(rig,t)
        return
    if phase in ["rise","approach","settle","kneel"]:
        # Empty hands lower from surrender, then remain near chest while moving.
        var original:Transform3D=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        var down:=original;down.origin=S.point(sk,"pelvis")+Vector3(-.27,.18,.20)
        if phase=="rise":hand=entry_right.interpolate_with(down,t)
        else:hand=down
        S.arm(sk,"R",hand,S.point(sk,"pelvis")+Vector3(-.42,.1,.2))
        reach_start=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    elif phase=="reach":
        hand=reach_start.interpolate_with(sk.global_transform.affine_inverse()*grip_world(),t)
        S.arm(sk,"R",hand,S.point(sk,"pelvis")+Vector3(-.45,.15,.28))
        contact_error=sk.to_global(S.point(sk,"wrist.R")).distance_to(grip_world().origin)
    elif held:
        var ready:Transform3D=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        if phase=="grasp":hand=lift_start
        elif phase=="lift":
            hand=lift_start.interpolate_with(ready,t)
            # Small, continuous regrip once airborne restores the exact native
            # held offset before final mesh handoff; no pop at completion.
            prop_in_hand=attachment_start.interpolate_with((prop.get_meta("pickup_grip") as Transform3D).affine_inverse(),t)
        else:hand=ready
        S.arm(sk,"R",hand,S.point(sk,"pelvis")+Vector3(-.42,.2,.3))
        var actual:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        prop.global_transform=actual*prop_in_hand
    if phase in ["support","stand","ready"]:
        var primary:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        var support:Transform3D=primary*rig.actor.support_grip
        var left:=support_start if phase=="support" else sk.get_bone_global_pose(sk.find_bone("wrist.L"))
        S.arm(sk,"L",left.interpolate_with(support,t if phase=="support" else 1.0),S.point(sk,"pelvis")+Vector3(.42,.2,.3))
    else:
        var left:=sk.get_bone_global_pose(sk.find_bone("wrist.L"));left.origin=S.point(sk,"pelvis")+Vector3(.25,.23,.22)
        if phase=="rise":left=entry_left.interpolate_with(left,t)
        S.arm(sk,"L",left,S.point(sk,"pelvis")+Vector3(.42,.15,.2))
        support_start=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
    look_at_prop(rig,1.0-t if phase=="stand" else (0.0 if phase=="ready" else 1.0))
