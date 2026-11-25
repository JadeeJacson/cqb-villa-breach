extends Node3D
## PR58 V4 hands, low poles, principal twist branch, unchanged rest/bone lengths.
## This is the single final gun-pose writer. Weapon owns ammo, machine owns time.
const Twist=preload("res://scripts/fps/shotgun/m870_twist.gd")
const ShotgunHands=preload("res://scripts/fps/shotgun/m870_hand_shapes.gd")
const SleeveSkin=preload("res://scripts/fps/shotgun/m870_sleeve_skin.gd")
const GrenadeVisual=preload("res://scripts/tactics/grenade_visual.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const Hands=preload("res://scripts/fps/ak/fps_hand_pose.gd")
const Materials=preload("res://scripts/fps/ak/fps_v4_materials.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
const Actions=preload("res://scripts/fps/ak/fps_hand_action.gd")
const Pipe=preload("res://scripts/fps/shotgun/m870_pose_pipeline.gd")
const Frame=preload("res://scripts/fps/core/fps_view_frame.gd")
var arms:Node3D
var arms_rest:=Vector3.ZERO
var skeleton:Skeleton3D
var animation:AnimationPlayer
var model:Node3D
var weapon:Node3D
var camera:Camera3D
var failure:=""
var profile:Dictionary={}
var references:Dictionary={}
var hand_frames:Dictionary={}
var palms:Dictionary={}
var twist_report:Dictionary={}
var twist=Twist.new()
var _ik_seed:Dictionary={}
var _twist_center:={"L":0.0,"R":0.0}
var contact_error:={"R":0.0,"L":0.0}
var solver_failures:Array[String]=[]
var baseline_positions:Array[Vector3]=[]
var baseline_scales:Array[Vector3]=[]
var goals:Dictionary={}
var shapes:Dictionary={}
var refine_report:Dictionary={}
var pipe=Pipe.new()
var shell:Node3D
var grenade:Node3D
var grenades:Dictionary={}
var sleeve_skin=SleeveSkin.new()
var clock:=0.0
var _load_weight:=0.0
var snapshot:Dictionary={}
var _last_goals:Dictionary={}
var _recover:Dictionary={}
var _recover_t:=1.0
var load_shape=ShotgunHands.new()
var prop_kind:="flash"

func setup(actual_model:Node3D, adapter:Node3D, cam:Camera3D) -> bool:
    model=actual_model;weapon=adapter;camera=cam
    profile=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/m870/grip_profile.json"))
    if profile.get("format","")!="cqb-m870-fps-grip-v1":failure="invalid M870 hand profile";return false
    model.reparent(self,false);model.transform=Transform3D.IDENTITY
    arms=load("res://assets/fps/ak/hands_v4/arms_ads.gltf").instantiate()
    Frame.widen_arm_culling(arms)
    arms.position=_vec(profile.arms_origin_m)
    arms_rest=arms.position
    add_child(arms)
    skeleton=_find(arms,"Skeleton3D");animation=_find(arms,"AnimationPlayer")
    if skeleton==null or animation==null:failure="missing PR58 V4 rig";return false
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads");animation.pause();animation.seek(0.4,true)
    skeleton.force_update_all_bone_transforms()
    Materials.apply(arms);refine_report=Refiner.refine(arms,skeleton)
    if not sleeve_skin.setup(arms.find_child("FPS_Sleeves",true,false),skeleton):failure="M870 sleeve skin setup failed";return false
    shapes=Hands.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json").get("shapes",{})
    Hands.apply_shapes(skeleton,shapes,{"grip_R":1.0,"grip_L":1.0})
    load_shape.build(skeleton)
    animation.seek(0.4,true);skeleton.force_update_all_bone_transforms()
    for side in ["R","L"]:
        var w:=IK.world(skeleton,skeleton.find_bone("wrist."+side))
        var palm:=Vector3.ZERO
        for f in [1,2,3,4]:palm+=w.affine_inverse()*IK.world(skeleton,skeleton.find_bone("metacarpal%d.%s"%[f,side])).origin
        palm/=4.0;palms[side]=palm
        var forward:=(w.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger3-1."+side)).origin-palm).normalized()
        var across:=(w.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger5-1."+side)).origin-w.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger2-1."+side)).origin).normalized()
        var n:=forward.cross(across).normalized()
        if side=="L":n=-n
        hand_frames[side]=Basis(forward,n.cross(forward),n).orthonormalized()
        var fwd:=_vec(profile[side].forward).normalized()
        var normal:=_vec(profile[side].normal)
        fwd=(fwd-normal*fwd.dot(normal)).normalized()
        references[side]=Basis(normal,fwd,normal.cross(fwd)).orthonormalized()*Basis(n,forward,n.cross(forward)).orthonormalized().inverse()
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b));baseline_scales.append(skeleton.get_bone_pose_scale(b))
    shell=Node3D.new();shell.name="M870_HeldShell";add_child(shell)
    for candidate in weapon.source.find_children("M870_AMMO_*","MeshInstance3D",true,false):
        var part:Node3D=candidate.duplicate();shell.add_child(part);part.visible=true
    shell.visible=false
    grenade=Node3D.new();grenade.name="M870_HeldGrenade";add_child(grenade)
    for kind in ["flash","frag"]:
        grenades[kind]=GrenadeVisual.build(grenade,kind)
        grenades[kind].visible=false
        # A separate matte view presentation, never mutate Effects' shared world cache.
        for part in grenades[kind].get_children():
            if part is MeshInstance3D and part.material_override is StandardMaterial3D:
                part.material_override=part.material_override.duplicate()
                part.material_override.albedo_color=part.material_override.albedo_color.darkened(0.45)
                part.material_override.roughness=0.85
                part.material_override.metallic=0.05
    grenade.visible=false
    pipe.action_gains={6:float(profile.melee_overlay_gain),7:float(profile.throw_overlay_gain)}
    _layers(self);pipe.reset(false)
    return true

func _find(n:Node,kind:String):
    if n.is_class(kind):return n
    for child in n.get_children():
        var found=_find(child,kind)
        if found!=null:return found
    return null
func _layers(n:Node) -> void:
    if n is VisualInstance3D:n.layers=1<<9
    if n is GeometryInstance3D:n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for c in n.get_children():_layers(c)
func begin_draw() -> void:
    # View was hidden during switch/death; start a fresh low-ready contact branch.
    _recover.clear();_last_goals.clear();_ik_seed.clear()
    _recover_t=1.0;_load_weight=0.0;_twist_center={"L":0.0,"R":0.0}
    twist.reset()
    pipe.reset(true)

func cancel() -> void:
    _recover=_last_goals.duplicate();_recover_t=0.0
    if shell!=null:shell.visible=false
    grenade.visible=false

func sample(dt:float,snap:Dictionary,events:Array=[]) -> void:
    if not failure.is_empty():return
    var action_dt:=dt*float(snap.get("action_rate",1.0))
    snapshot=snap;clock+=dt;_recover_t+=action_dt
    var ads:=float(snap.get("ads",0.0))
    var phase:=String(snap.get("phase","idle"));var t:=float(snap.get("action_t",0))
    var p:=float(snap.get("action_p",0))
    animation.seek(0.4,true);skeleton.force_update_all_bone_transforms()
    # Previous analytic solution before twist distribution is the rotation seed.
    # Never feed the distributed forearm roll back into the next solve.
    for bone in _ik_seed:skeleton.set_bone_pose_rotation(int(bone),_ik_seed[bone])
    skeleton.force_update_all_bone_transforms()
    Hands.apply_shapes(skeleton,shapes,{"grip_R":1.0,"grip_L":1.0})
    weapon.sample_external_cycle(t if phase in ["fire","pump"] else 1.0e9)
    var hip:=Transform3D(Basis.from_euler(_vec(profile.hip_euler_rad)),_vec(profile.hip_origin_m))
    if "hip_extra" in weapon:hip.origin+=weapon.hip_extra
    var aim:=Transform3D(Basis.IDENTITY,Vector3(0,-0.047,float(profile.ads_origin_z_m)))
    if "ads_extra" in weapon:aim.origin+=weapon.ads_extra
    var sight:=model.find_child("M870_AimReference",true,false) as Node3D
    if sight!=null:aim.origin.y=-sight.position.y
    var base:=_blend(hip,aim,smoothstep(0,1,ads))
    var arm_offset:=Vector3.ZERO
    if "hip_extra" in weapon:arm_offset+=weapon.hip_extra*(1.0-ads)
    if "ads_extra" in weapon:arm_offset+=weapon.ads_extra*ads
    arms.position=arms_rest+arm_offset
    var overlay:Transform3D=pipe.step(dt,snap,{"speed":float(snap.get("speed",0.0)),"vy":float(snap.get("vy",0.0)),"yaw_rate":float(snap.get("yaw_rate",0.0)),"pitch_rate":float(snap.get("pitch_rate",0.0))},events)
    var load_weight:=0.0
    if phase=="load_begin":load_weight=smoothstep(0,1,p)
    elif phase=="shell":load_weight=1.0
    elif phase=="load_end":load_weight=1.0-smoothstep(0,1,p)
    # Cancellation must unwind the gun roll too, not only blend the detached hand.
    _load_weight=move_toward(_load_weight,load_weight,maxf(action_dt,0.0)/0.20)
    load_weight=_load_weight
    var roll:=Basis(Vector3.FORWARD,deg_to_rad(float(profile.load_roll_deg))*load_weight)
    var pivot:=Vector3(0,-0.06,0.025)
    var load_xf:=Transform3D(roll,pivot-roll*pivot+Vector3(0,0.015,0)*load_weight)
    model.transform=overlay*base*load_xf
    var actions:=Actions.sample({"a":snap.get("action",0),"p":p})
    if phase=="inspect":actions={} # inspect rotates the gun, support grip stays on forend
    var load_contact:=Vector3.ZERO
    if phase in ["load_begin","shell","load_end"]:
        var pinch_weight:=1.0
        if phase=="load_begin":pinch_weight=smoothstep(0,1,p)
        elif phase=="load_end":pinch_weight=1.0-smoothstep(0,1,p)
        load_shape.apply(skeleton,pinch_weight)
        load_contact=_pinch_local()
    for side in ["R","L"]:
        var anchor:Node3D=weapon.anchor("WPN_Grip_R" if side=="R" else "WPN_Support_L")
        var target:Vector3=anchor.global_position
        target+=weapon.global_basis*_vec(profile[side].palm_offset_m)
        if side=="L":target+=weapon.global_basis*Vector3(0,0,weapon.pump_displacement())
        var basis:Basis=weapon.global_basis*references[side]
        var goal:=Transform3D(basis,target-basis*(palms[side] as Vector3))
        if side=="L" and phase in ["load_begin","shell","load_end"]:
            var pouch:=Transform3D(goal.basis,to_global(_vec(profile.shell_pouch_wrist_m)))
            var port:Vector3=weapon.anchor("WPN_ShellLoadPort").global_position
            var insertion:=smoothstep(0.34,0.48,t) if phase=="shell" else 0.0
            var load_palm:=port+weapon.global_basis*Vector3(-0.012,-0.022,lerpf(0.02,-0.035,insertion))
            var insert:=Transform3D(goal.basis,load_palm-basis*load_contact)
            if phase=="load_begin":goal=_blend(goal,pouch,smoothstep(0,1,p))
            elif phase=="load_end":goal=_blend(pouch,goal,smoothstep(0,1,p))
            elif t<0.34:goal=_blend(pouch,insert,smoothstep(0.08,0.34,t))
            elif t<0.48:goal=insert
            else:goal=_blend(insert,pouch,smoothstep(0.48,0.62,t))
        elif actions.has(side):
            goal=Actions.apply_goal(self,goal,actions[side])
            var opening:=float(actions[side].get("open",0))
            if phase=="throw" and side=="R":
                opening=opening*0.15 if t<0.30 else opening
            Hands.open_hand(skeleton,side,opening)
            if phase=="throw" and side=="R":
                goal.origin+=global_basis*Vector3(0.16,0.09,-0.14)*sin(PI*p)
        if phase=="fire" and side=="R":Hands.curl(skeleton,["finger2-1.R","finger2-2.R","finger2-3.R"],[12.0,18.0,12.0],1.0-smoothstep(0.08,0.16,t))
        if _recover_t<0.24 and _recover.has(side):goal=_blend(_recover[side],goal,smoothstep(0,0.24,_recover_t))
        goals[side]=goal;_last_goals[side]=goal
        var pole:=to_global(_vec(profile[side].pole_m))
        var result:=IK.solve(skeleton,side,goal,pole)
        if not result.ok:
            var label:="%s:%s:%.3f:%s"%[phase,side,t,str(result)]
            if not solver_failures.has(label):solver_failures.append(label)
        for segment in ["upperarm01.","upperarm02.","lowerarm01.","lowerarm02.","wrist."]:
            var bone_index:=skeleton.find_bone(segment+side)
            _ik_seed[bone_index]=skeleton.get_bone_pose_rotation(bone_index)
        # Start from PR58 principal branch, then transport it continuously through
        # this shotgun's rolled loading pose. q/-q must not add a full forearm turn.
        twist_report[side]=twist.distribute(skeleton,side,goal.basis,float(_twist_center[side]),dt)
        _twist_center[side]=float(twist_report[side].before_rad)
        contact_error[side]=IK.world(skeleton,skeleton.find_bone("wrist."+side)).origin.distance_to(goal.origin)
    if shell!=null:
        shell.visible=phase=="shell" and t>=0.08 and t<0.48
        if shell.visible:
            var wrist:=IK.world(skeleton,skeleton.find_bone("wrist.L"))
            var shell_basis:Basis=weapon.global_basis*Basis(Vector3.UP,PI/2)
            shell.global_transform=Transform3D(shell_basis,wrist*_pinch_local()-shell_basis*Vector3(0.031,0,0))
    sleeve_skin.update()
    for kind in grenades:grenades[kind].visible=kind==prop_kind
    grenade.visible=phase=="throw" and t>=0.17 and t<0.30
    if grenade.visible:
        var wrist:=IK.world(skeleton,skeleton.find_bone("wrist.R"))
        var frame:Basis=hand_frames["R"]
        grenade.global_transform=wrist*Transform3D(frame,(palms["R"] as Vector3)+frame.z*0.045)
    if weapon.optic!=null:weapon.optic.camera=camera;weapon.optic.update_optic()

static func _blend(a:Transform3D,b:Transform3D,k:float) -> Transform3D:
    return Transform3D(a.basis.slerp(b.basis,k),a.origin.lerp(b.origin,k))

static func _vec(a:Array) -> Vector3:
    return Vector3(float(a[0]),float(a[1]),float(a[2]))

## Socket derived from current thumb/index distal bones, not the metacarpal centroid.
func _pinch_local() -> Vector3:
    var w:=IK.world(skeleton,skeleton.find_bone("wrist.L"))
    var thumb:=ShotgunHands.tip(skeleton,1,"L")
    var index:=ShotgunHands.tip(skeleton,2,"L")
    return w.affine_inverse()*((thumb+index)*0.5)
