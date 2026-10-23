extends Node3D
## Presentation only. One action clock from Director; V4 rotation-only IK, low elbows.
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const Hands=preload("res://scripts/fps/ak/fps_hand_pose.gd")
const Materials=preload("res://scripts/fps/ak/fps_v4_materials.gd")
const Refiner=preload("res://scripts/fps/ak/fps_v4_refiner.gd")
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
var solver_failures:Array[String]=[]
var baseline_positions:Array[Vector3]=[]
var baseline_scales:Array[Vector3]=[]
var snapshot={"action":0,"action_p":0.0,"combo_stage":0}
var hand_prop:MeshInstance3D

func _ready() -> void:
    arms=load("res://assets/fps/ak/hands_v4/arms_ads.gltf").instantiate()
    arms.position=Vector3(0,-1.65,-0.01)
    add_child(arms)
    skeleton=_find(arms,"Skeleton3D");animation=_find(arms,"AnimationPlayer")
    if skeleton==null or animation==null:
        failure="missing V4 rig";return
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads");animation.pause();animation.seek(0.4,true)
    skeleton.force_update_all_bone_transforms()
    Materials.apply(arms);Refiner.refine(arms,skeleton)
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

## Authored three-part cuts: diagonal inward, reverse cut, forward thrust.
## Sampled directly from action progress; no Tween or independent combat timer.
static func attack_pose(stage:int,p:float) -> Transform3D:
    var wind=Transform3D.IDENTITY
    var strike=Transform3D.IDENTITY
    if stage==1:
        wind=Transform3D(Basis.from_euler(Vector3(-.15,-.18,-.48)),Vector3(.065,.045,.02))
        strike=Transform3D(Basis.from_euler(Vector3(.12,.25,.75)),Vector3(-.23,-.03,-.09))
    elif stage==2:
        wind=Transform3D(Basis.from_euler(Vector3(-.1,.25,.50)),Vector3(-.12,.015,.02))
        strike=Transform3D(Basis.from_euler(Vector3(.15,-.25,-.70)),Vector3(.04,-.035,-.12))
    elif stage==3:
        wind=Transform3D(Basis.from_euler(Vector3(-.25,0,-.1)),Vector3(.01,-.025,.045))
        strike=Transform3D(Basis.from_euler(Vector3(-.95,.05,.10)),Vector3(-.08,.025,-.12))
    var hit_p=.425
    if p<.22:return Transform3D.IDENTITY.interpolate_with(wind,smoothstep(0,.22,p))
    if p<hit_p:return wind.interpolate_with(strike,smoothstep(.22,hit_p,p))
    return strike.interpolate_with(Transform3D.IDENTITY,smoothstep(hit_p,1.0,p))

func sample(_ads:float) -> void:
    if skeleton==null or not failure.is_empty():return
    animation.seek(.4,true);skeleton.force_update_all_bone_transforms()
    Hands.apply_shapes(skeleton,shapes,{"grip_R":1.0})
    Hands.curl(skeleton,["finger2-1.R","finger2-2.R","finger2-3.R"],[58,65,35],1.0)
    Hands.curl(skeleton,["finger1-1.R","finger1-2.R","finger1-3.R"],[24,32,18],1.0)
    # Free support hand remains in a relaxed protective curl, below the sightline.
    Hands.open_hand(skeleton,"L",1.0)
    for f in [2,3,4,5]:Hands.curl(skeleton,["finger%d-1.L"%f,"finger%d-2.L"%f,"finger%d-3.L"%f],[58,68,35],1.0)
    Hands.curl(skeleton,["finger1-1.L","finger1-2.L","finger1-3.L"],[32,38,20],1.0)
    var a=int(snapshot.get("action",0));var p=float(snapshot.get("action_p",0.0))
    var base=Transform3D(Basis.from_euler(Vector3(-.12,-.45,-.23)),Vector3(.19,-.18,-.40))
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
    if a==8:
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
        var pole=Vector3(.45,-.85,-.05) if side=="R" else Vector3(-.65,-.85,-.20)
        var result=IK.solve(skeleton,side,goal,to_global(pole))
        if not result.ok:
            var label=side+":"+str(result)
            if not solver_failures.has(label):solver_failures.append(label)
        contact_error[side]=IK.world(skeleton,skeleton.find_bone("wrist."+side)).origin.distance_to(goal.origin)
        twist_report[side]=Hands.distribute_twist(skeleton,side,goal.basis,0.0)
    _prop(a==7 and p>=.20 and p<.30/.85)

func _prop(show:bool) -> void:
    if hand_prop==null:
        if not show:return
        hand_prop=MeshInstance3D.new();var m=CylinderMesh.new();m.top_radius=.026;m.bottom_radius=.026;m.height=.085
        hand_prop.mesh=m;hand_prop.layers=1<<9;add_child(hand_prop)
    hand_prop.visible=show
    if show:
        hand_prop.global_transform=IK.world(skeleton,skeleton.find_bone("wrist.L"))*Transform3D(Basis.IDENTITY,palms.L)
