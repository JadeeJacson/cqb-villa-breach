extends Node3D
## Presentation only. One action clock from Director; V4 rotation-only IK, low elbows.
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const Frame=preload("res://scripts/fps/core/fps_view_frame.gd")
const Hands=preload("res://scripts/fps/ak/fps_hand_pose.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
const ArmMaterials=preload("res://scripts/fps/arms/fps_arm_materials.gd")
const ArmShape=preload("res://scripts/fps/arms/fps_arm_shape.gd")
const ArmSleeveSkin=preload("res://scripts/fps/arms/fps_arm_sleeve_skin.gd")
## Authored V4 local thumb pose; all other fingers retain the existing knife grip.
const THUMB_GRIP={
    "finger1-1.R":Quaternion(0.176357135,0.939835846,-0.112965316,-0.269899309),
    "finger1-2.R":Quaternion(0.663148224,0.385870785,-0.304541409,0.564440191),
    "finger1-3.R":Quaternion(-0.065759279,0.027127136,0.323220223,0.943646431),
}
var automatic=false
var camera:Camera3D
var motion_strength=0.7
var motion_clock=0.0
var amount=0.0
var failure=""
var hand_action={}
var prop_kind="frag"
var weapon:Node3D
var grip_anchor:Node3D
var arms:Node3D
var skeleton:Skeleton3D
var animation:AnimationPlayer
var palms={}
var references={}
var shapes={}
var contact_error={"R":0.0,"L":0.0}
var twist_report={"R":{},"L":{}}
var sleeve_skin=null
var arm_shape_report={}
var nail_report={}
var solver_failures:Array[String]=[]
var baseline_positions:Array[Vector3]=[]
var baseline_scales:Array[Vector3]=[]
var snapshot={"action":0,"action_p":0.0,"combo_stage":0}
var hand_prop:MeshInstance3D

func _ready() -> void:
    arms=load("res://assets/fps/ak/hands_v4/arms_ads.gltf").instantiate()
    Frame.widen_arm_culling(arms)
    arms.position=Vector3(0,-1.65,-0.01)
    add_child(arms)
    skeleton=_find(arms,"Skeleton3D");animation=_find(arms,"AnimationPlayer")
    if skeleton==null or animation==null:
        failure="missing V4 rig";return
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads");animation.pause();animation.seek(0.4,true)
    skeleton.force_update_all_bone_transforms()
    ArmMaterials.apply(arms);Refiner.refine_with_sample(arms,skeleton)
    var sleeves=arms.find_child("FPS_Sleeves",true,false) as MeshInstance3D
    arm_shape_report=ArmShape.thicken(sleeves)
    nail_report=ArmMaterials.mark_nails(arms.find_child("FPS_Gloves",true,false) as MeshInstance3D)
    sleeve_skin=ArmSleeveSkin.new()
    if not sleeve_skin.setup(sleeves,skeleton):
        failure="knife sleeve DQ skin setup failed";return
    weapon=load("res://assets/fps/knife/dagger.gltf").instantiate();add_child(weapon)
    grip_anchor=weapon.find_child("WPN_Grip_R",true,false) as Node3D
    if grip_anchor==null:
        failure="missing dagger grip anchor";return
    shapes=Hands.load_shapes("res://assets/fps/ak/hands_v4/grip_shapes.json").get("shapes",{})
    for side in ["R","L"]:
        var wrist=IK.world(skeleton,skeleton.find_bone("wrist."+side))
        var palm=Vector3.ZERO
        for f in [1,2,3,4]:
            palm+=wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("metacarpal%d.%s"%[f,side])).origin
        palm/=4.0;palms[side]=palm
        var forward=(wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger3-1."+side)).origin-palm).normalized()
        var across=(wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger5-1."+side)).origin-wrist.affine_inverse()*IK.world(skeleton,skeleton.find_bone("finger2-1."+side)).origin).normalized()
        var normal=forward.cross(across).normalized()
        if side=="L":normal=-normal
        var source=Basis(normal,forward,normal.cross(forward)).orthonormalized()
        # Right knuckle row follows the handle axis; palm faces the grip.
        var n=Vector3(-1,0,0) if side=="R" else Vector3(1,0,0)
        var f=(Vector3(0,0.20,-0.98) if side=="R" else Vector3(0,0.98,-0.20)).normalized()
        references[side]=Basis(n,f,n.cross(f)).orthonormalized()*source.inverse()
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b));baseline_scales.append(skeleton.get_bone_pose_scale(b))
    _layers(self);sample(0)

func _find(n:Node,kind:String):
    if n.is_class(kind):return n
    for c in n.get_children():
        var f=_find(c,kind)
        if f!=null:return f
    return null
func _layers(n:Node) -> void:
    if n is VisualInstance3D:n.layers=1<<9
    for c in n.get_children():_layers(c)
func enter(_ammo:int) -> void:
    snapshot={"action":0,"action_p":0.0,"combo_stage":0};sample(0)
func fire_ready() -> bool:return true
func cancel_action(_committed:bool) -> void:enter(0)
func sync_state(delta:float,snap:Dictionary,_ammo:int) -> void:
    snapshot=snap;motion_clock+=maxf(delta,0.0);sample(0)

## Wide left slash, wide right slash, then forward thrust.
## All presentation keys use the Director action clock. Combat markers are unchanged.
static func idle_pose() -> Transform3D:
    # +Y is blade direction; +Z is the outward broad face presented to the camera.
    return Transform3D(Basis.from_euler(Vector3(-.12,-.20,.58)),Vector3(.19,-.18,-.34))

static func _key(rot:Vector3,pos:Vector3) -> Transform3D:
    return Transform3D(Basis.from_euler(rot),pos)

static func attack_pose(stage:int,p:float) -> Transform3D:
    var times=[0.0,.18,.20/.48,.58,.78,1.0]
    var poses=[Transform3D.IDENTITY]
    if stage==1:
        poses.append(_key(Vector3(-.08,-.25,-.80),Vector3(.085,.035,.045)))
        poses.append(_key(Vector3(.12,.15,.60),Vector3(-.15,.015,-.035)))
        poses.append(_key(Vector3(.1,.3,1.12),Vector3(-.37,-.02,-.02)))
        poses.append(_key(Vector3(-.1,.05,.40),Vector3(-.12,-.10,.045)))
    elif stage==2:
        times[2]=.22/.50
        poses.append(_key(Vector3(-.08,.20,.95),Vector3(-.31,.01,.03)))
        poses.append(_key(Vector3(.10,-.12,-.45),Vector3(-.16,.025,-.04)))
        poses.append(_key(Vector3(.10,-.25,-1.35),Vector3(.19,-.025,.02)))
        poses.append(_key(Vector3(-.08,-.10,-.40),Vector3(.05,-.10,.045)))
    elif stage==3:
        times[2]=.28/.66;times[3]=.52
        poses.append(_key(Vector3(-.28,0,-.25),Vector3(-.02,-.03,.065)))
        poses.append(_key(Vector3(-1.32,.10,-.58),Vector3(-.15,.045,-.23)))
        poses.append(_key(Vector3(-1.32,.10,-.58),Vector3(-.15,.045,-.23)))
        poses.append(_key(Vector3(-.35,0,-.20),Vector3(-.045,-.065,.015)))
    else:return Transform3D.IDENTITY
    poses.append(Transform3D.IDENTITY)
    p=clampf(p,0,1)
    for i in range(times.size()-1):
        if p<=times[i+1]:
            return (poses[i] as Transform3D).interpolate_with(poses[i+1],smoothstep(times[i],times[i+1],p))
    return Transform3D.IDENTITY

static func shoulder_offset(stage:int,p:float) -> Vector3:
    var offset=attack_pose(stage,p).origin
    # Small upper-body lean, not bone stretching or gameplay/player displacement.
    return Vector3(offset.x*.13,0,minf(offset.z,0)*(.68 if stage==3 else .34))

func sample(_ads:float) -> void:
    if skeleton==null or not failure.is_empty():return
    animation.seek(.4,true);skeleton.force_update_all_bone_transforms()
    Hands.apply_shapes(skeleton,shapes,{"grip_R":1.0})
    Hands.curl(skeleton,["finger2-1.R","finger2-2.R","finger2-3.R"],[58,65,35],1.0)
    # Knife-only thumb opposition: low proximal joint, diagonal pad over upper grip.
    # Absolute local rotations replace AK thumb + additive curl; resets cannot accumulate.
    for bone in THUMB_GRIP:
        skeleton.set_bone_pose_rotation(skeleton.find_bone(bone),THUMB_GRIP[bone])
    skeleton.force_update_all_bone_transforms()
    # Free support hand remains in a relaxed protective curl, below the sightline.
    Hands.open_hand(skeleton,"L",1.0)
    for f in [2,3,4,5]:Hands.curl(skeleton,["finger%d-1.L"%f,"finger%d-2.L"%f,"finger%d-3.L"%f],[58,68,35],1.0)
    Hands.curl(skeleton,["finger1-1.L","finger1-2.L","finger1-3.L"],[32,38,20],1.0)
    var a=int(snapshot.get("action",0));var p=float(snapshot.get("action_p",0.0))
    var base=idle_pose()
    var stage=int(snapshot.get("combo_stage",1))
    arms.position=Vector3(0,-1.65,-.01)+(shoulder_offset(stage,p) if a==6 else Vector3.ZERO)
    skeleton.force_update_all_bone_transforms()
    var offset=attack_pose(int(snapshot.get("combo_stage",1)),p) if a==6 else Transform3D.IDENTITY
    weapon.transform=Transform3D(offset.basis*base.basis,base.origin+offset.origin)
    if a==9:
        var w=smoothstep(0,.2,p)*(1-smoothstep(.75,1,p))
        weapon.transform=weapon.transform.interpolate_with(Transform3D(Basis.from_euler(Vector3(.15,.65,-.4)),Vector3(.12,-.12,-.43)),w)
    var goals={}
    var rb=weapon.global_basis*(references.R as Basis)
    var rp=grip_anchor.global_position+weapon.global_basis*Vector3(.002,-.005,.064)
    goals.R=Transform3D(rb,rp-rb*(palms.R as Vector3))
    var lb=global_basis*Basis.from_euler(Vector3(.1,-.2,-.35))*(references.L as Basis)
    var lp=to_global(Vector3(-.17,-.22,-.39))
    if a==6:
        # Keep the free hand low and outside the cut rather than lifting its elbow.
        lp+=global_basis*(Vector3(-.055,-.075,.045)*sin(PI*p)+shoulder_offset(stage,p)*.7)
    elif a==8:
        var reach=sin(PI*p)
        lp+=global_basis*Vector3(.03,.04,-.15)*reach
        Hands.open_hand(skeleton,"L",reach)
    elif a==7:
        var w=smoothstep(0,.20,p)*(1-smoothstep(.60,1,p))
        lp+=global_basis*Vector3(.02,.08,-.12)*w
        Hands.open_hand(skeleton,"L",smoothstep(.34,.4,p))
    goals.L=Transform3D(lb,lp-lb*(palms.L as Vector3))
    for side in ["R","L"]:
        var goal:Transform3D=goals[side]
        var pole=Frame.POLE_R if side=="R" else Frame.POLE_L
        var result=IK.solve(skeleton,side,goal,to_global(pole))
        if not result.ok:
            var label=side+":"+str(result)
            if not solver_failures.has(label):solver_failures.append(label)
        contact_error[side]=IK.world(skeleton,skeleton.find_bone("wrist."+side)).origin.distance_to(goal.origin)
        twist_report[side]=Hands.distribute_twist(skeleton,side,goal.basis,0.0)
    if sleeve_skin!=null:sleeve_skin.update()
    _prop(a==7 and p>=.20 and p<.30/.85)

func _prop(show:bool) -> void:
    if hand_prop==null:
        if not show:return
        hand_prop=MeshInstance3D.new();var m=CylinderMesh.new();m.top_radius=.026;m.bottom_radius=.026;m.height=.085
        hand_prop.mesh=m;hand_prop.layers=1<<9;add_child(hand_prop)
    hand_prop.visible=show
    if show:
        hand_prop.global_transform=IK.world(skeleton,skeleton.find_bone("wrist.L"))*Transform3D(Basis.IDENTITY,palms.L)
