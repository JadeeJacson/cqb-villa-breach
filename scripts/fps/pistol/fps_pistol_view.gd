extends "res://scripts/fps/pistol/pistol_presentation.gd"
## V4 presentation retained for comparisons and explicit rollback.
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const Hands=preload("res://scripts/fps/ak/fps_hand_pose.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
const ArmMaterials=preload("res://scripts/fps/arms/fps_arm_materials.gd")
const ArmShape=preload("res://scripts/fps/arms/fps_arm_shape.gd")
var magazine_grip=Vector3.ZERO
var skeleton:Skeleton3D
var grip_profile={}
var references={}
var palms={}
var shapes={}
var twist_report:Dictionary={"L":{},"R":{}}
var arm_shape_report={}
var nail_report={}
var solver_failures:Array[String]=[]
var baseline_positions:Array[Vector3]=[]
var baseline_scales:Array[Vector3]=[]
var _cancel_mag=Transform3D.IDENTITY
var _cancel_goals={}
var _last_goals={}

func _ready() -> void:
    arms=load("res://assets/fps/ak/hands_v4/arms_ads.gltf").instantiate()
    Frame.widen_arm_culling(arms)
    arms.position=Vector3(0,-1.65,-0.01)
    add_child(arms)
    skeleton=_find(arms,"Skeleton3D")
    animation=_find(arms,"AnimationPlayer")
    if skeleton==null or animation==null or not animation.has_animation("fps_ads"):
        failure="missing V4 rig/reference animation";return
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads");animation.pause();animation.seek(0.4,true)
    skeleton.force_update_all_bone_transforms()
    ArmMaterials.apply(arms);Refiner.refine_with_sample(arms,skeleton)
    var sleeves=arms.find_child("FPS_Sleeves",true,false) as MeshInstance3D
    arm_shape_report=ArmShape.thicken(sleeves)
    nail_report=ArmMaterials.mark_nails(arms.find_child("FPS_Gloves",true,false) as MeshInstance3D)
    grip_profile=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/pistol/grip_profile.json"))
    shapes=Hands.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json").get("shapes",{})
    var result=Asset.load_checked(optic_id)
    if result.root==null:failure=str(result.failures);return
    weapon=result.root;add_child(weapon)
    magazine=Shared.find_named(weapon,"WPN_Magazine")
    slide=Shared.find_named(weapon,"WPN_Slide");barrel=Shared.find_named(weapon,"WPN_Barrel")
    seated_transform=weapon.global_transform.affine_inverse()*Shared.find_named(weapon,"WPN_MagazineSeated").global_transform
    out_transform=weapon.global_transform.affine_inverse()*Shared.find_named(weapon,"WPN_MagazineOut").global_transform
    magazine_grip=Shared.find_named(weapon,"WPN_MagazineGrip").position+Vector3(-0.01,0.007,-0.003)
    spare=magazine.duplicate();spare.name="FPS_PistolSpare";add_child(spare);spare.visible=false
    for side in ["R","L"]:
        var wrist=IK.world(skeleton,skeleton.find_bone("wrist."+side))
        var palm=Vector3.ZERO
        for f in [1,2,3,4]:
            palm+=wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("metacarpal%d.%s"%[f,side])).origin
        palm/=4.0
        palms[side]=palm
        # Derive hand frame from actual rig axes, not AK's support-hand wrist target.
        var forward=(wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger3-1."+side)).origin-palm).normalized()
        var across=(wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger5-1."+side)).origin-wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger2-1."+side)).origin).normalized()
        var normal=forward.cross(across).normalized()
        if side=="L":normal=-normal
        var local_frame=Basis(normal,forward,normal.cross(forward)).orthonormalized()
        var target_forward=Vector3(0,0.20,-0.98).normalized()
        var target_normal=Vector3(-1,0,0) if side=="R" else Vector3(1,0,0)
        references[side]=Basis(target_normal,target_forward,target_normal.cross(target_forward)).orthonormalized()*local_frame.inverse()
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b));baseline_scales.append(skeleton.get_bone_pose_scale(b))
    _layers(self)
    set_optic(optic_id)
    sample(0)

func _find(n:Node,kind:String):
    if n.is_class(kind):return n
    for c in n.get_children():
        var f=_find(c,kind)
        if f!=null:return f
    return null
func cancel_action(_was_committed:bool) -> void:
    super.cancel_action(_was_committed)
    _cancel_goals=_last_goals.duplicate()
    if magazine!=null:
        _cancel_mag=weapon.global_transform.affine_inverse()*(spare.global_transform if spare.visible else magazine.global_transform)
    if magazine!=null:magazine.transform=seated_transform;magazine.visible=true
    if spare!=null:spare.visible=false
func sample(value:float) -> void:
    if not failure.is_empty() or skeleton==null:return
    amount=clampf(value,0,1)
    animation.seek(0.4,true);skeleton.force_update_all_bone_transforms()
    Hands.apply_shapes(skeleton,shapes,{"grip_R":1.0})
    Hands.apply_shapes(skeleton,{"pistol_thumb":grip_profile.thumb_delta_xyzw},{"pistol_thumb":1.0})
    var pull=maxf(trigger_pull,1.0-smoothstep(0.035,0.105,_trigger_t))
    # Two-hand pistol wrap, left fingers curl around the firing hand (not a fore-end).
    for side in ["L"]:
        Hands.open_hand(skeleton,side,1.0)
        for f in [2,3,4,5]:Hands.curl(skeleton,["finger%d-1.L"%f,"finger%d-2.L"%f,"finger%d-3.L"%f],[58,65,32],1.0)
        Hands.curl(skeleton,["finger1-1.L","finger1-2.L","finger1-3.L"],[25,35,15],1.0)
    Hands.apply_shapes(skeleton,{"pistol_support_thumb":grip_profile.support_thumb_delta_xyzw},{"pistol_support_thumb":1.0})
    Hands.curl(skeleton,["finger2-1.R","finger2-2.R","finger2-3.R"],[35+12*pull,45+18*pull,15+12*pull],1.0)
    var sight=Shared.find_named(weapon,"WPN_SightRear").position
    var lens=Vector3(0,sight.y,0.027)
    if optic!=null:
        var socket=Shared.find_named(weapon,"WPN_OpticSocket")
        lens=socket.position+optic.lens_center
    var hip=Transform3D(Basis.from_euler(Vector3(-0.07,-0.06,0)),Profile.HIP_POSITION)
    var ads=Transform3D(Basis.IDENTITY,Vector3(-lens.x,-lens.y,-Profile.EYE_RELIEF_M-lens.z))
    weapon.transform=hip.interpolate_with(ads,smoothstep(0,1,amount))
    var a=int(snapshot.get("action",0));var t=float(snapshot.get("action_t",0));var p=float(snapshot.get("action_p",0))
    var reload=a in [4,5]
    if reload:
        var w=smoothstep(0,0.22,t)*(1-smoothstep(1.76,2.14 if a==5 else 1.82,t))
        weapon.transform*=Transform3D(Basis.from_euler(Vector3(0.15,0.28,-0.22)*w),Vector3(-0.08,0.12,0.015)*w)
    var m=components.sample();slide.position=m.slide;barrel.position=m.barrel
    var trigger=Shared.find_named(weapon,"WPN_Trigger")
    trigger.rotation.x=-0.12*pull
    magazine.transform=seated_transform;spare.visible=false
    var goals={}
    for side in ["R","L"]:
        var anchor=Shared.find_named(weapon,"WPN_Grip_R" if side=="R" else "WPN_Support_L")
        # Dedicated pistol contact: right palm wraps the rear strap; left wraps the firing hand.
        var rp:Array=grip_profile.palm_offset_from_grip_R_m
        var lp:Array=grip_profile.support_offset_from_anchor_m
        var target=anchor.global_position+weapon.global_basis*(Vector3(rp[0],rp[1],rp[2]) if side=="R" else Vector3(lp[0],lp[1],lp[2]))
        var basis=weapon.global_basis*(references[side] as Basis)
        goals[side]=Transform3D(basis,target-basis*(palms[side] as Vector3))
    if reload:_reload_pose(goals,t,a==5)
    elif _cancel_t<0.12:
        magazine.transform=_cancel_mag.interpolate_with(seated_transform,smoothstep(0,0.12,_cancel_t))
    if recovery_t>=0:
        var g=goals.L as Transform3D
        var target=Shared.find_named(weapon,"WPN_ChargeHandle").global_position+weapon.global_basis*Vector3(-0.035,0.01,0)
        var release_basis=weapon.global_basis*Basis.from_euler(Vector3(0,0,-PI*0.5))*references.L
        var h=Transform3D(release_basis,target-release_basis*palms.L)
        var w=smoothstep(0,0.12,recovery_t)*(1-smoothstep(0.25,0.4,recovery_t))
        goals.L=g.interpolate_with(h,w)
    # Pistol retains the firing hand; support hand performs throw and interaction.
    var ha=Actions.sample({"a":a,"p":p})
    if not reload:
        for side in ["R","L"]:
            var key="R" if a==7 and side=="L" else side
            if a==7 and side=="R":continue
            if ha.has(key):
                var pose:Dictionary=ha[key].duplicate()
                if a==7 and side=="L":
                    pose.pos.x=-pose.pos.x;pose.rot.y=-pose.rot.y;pose.rot.z=-pose.rot.z
                goals[side]=Actions.apply_goal(self,goals[side],pose);Hands.open_hand(skeleton,side,float(pose.open))
    for side in ["R","L"]:
        var goal:Transform3D=goals[side]
        if _cancel_t<0.12 and _cancel_goals.has(side):goal=(_cancel_goals[side] as Transform3D).interpolate_with(goal,smoothstep(0,0.12,_cancel_t))
        # Lower/outside elbow plane. Keep the wrist contact, bone origins and lengths fixed.
        var pole:=Frame.POLE_R if side=="R" else Frame.POLE_L
        var r=IK.solve(skeleton,side,goal,to_global(pole))
        if not r.ok:
            var label=side+":"+str(r)
            if not solver_failures.has(label):solver_failures.append(label)
        contact_error[side]=IK.world(skeleton,skeleton.find_bone("wrist."+side)).origin.distance_to(goal.origin)
        twist_report[side]=Hands.distribute_twist(skeleton,side,goal.basis,0.0)
        _last_goals[side]=goal
    _update_prop(a==7 and p>=0.20 and p<0.30/0.85)
    if optic!=null:optic.camera=camera;optic.update_optic()

func _reload_pose(goals:Dictionary,t:float,empty:bool) -> void:
    var seated=seated_transform
    var out=out_transform
    var pouch=Transform3D(Basis.IDENTITY,Vector3(-0.12,-0.30,0.05))
    var mag_xf=seated
    if t<0.24:pass
    elif t<0.46:mag_xf=seated.interpolate_with(out,smoothstep(0.24,0.46,t))
    elif t<0.64:mag_xf=out.interpolate_with(pouch,smoothstep(0.46,0.64,t))
    elif t<0.8:mag_xf=pouch
    elif t<1.12:mag_xf=pouch.interpolate_with(out,smoothstep(0.8,1.12,t))
    elif t<1.4:mag_xf=out.interpolate_with(seated,smoothstep(1.12,1.4,t))
    if t<0.64:magazine.transform=mag_xf
    elif t<1.4:
        magazine.visible=false;spare.visible=true;spare.global_transform=weapon.global_transform*mag_xf
    magazine.visible=t<0.64 or t>=1.4
    var base:Transform3D=goals.L
    var target=weapon.to_global(mag_xf*magazine_grip)
    var held=Transform3D(base.basis,target-base.basis*palms.L)
    var w=smoothstep(0,0.20,t)*(1-smoothstep(1.43,1.65,t))
    goals.L=base.interpolate_with(held,w)
    if empty and t>1.48:
        var release_basis=weapon.global_basis*Basis.from_euler(Vector3(0,0,-PI*0.5))*references.L
        var slide_goal=Transform3D(release_basis,weapon.to_global(Vector3(-0.02,0.065,0.025))-release_basis*palms.L)
        var sw=smoothstep(1.48,1.68,t)*(1-smoothstep(1.82,2.12,t))
        goals.L=(goals.L as Transform3D).interpolate_with(slide_goal,sw)

func _update_prop(show_prop:bool) -> void:
    _show_prop(show_prop)
    if show_prop:
        var wrist=IK.world(skeleton,skeleton.find_bone("wrist.L"))
        hand_prop.global_transform=wrist*Transform3D(Basis.IDENTITY,palms.L)
