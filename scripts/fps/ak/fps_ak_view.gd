extends Node3D
## Isolated first-person presentation. Never owns production ammo/shooting.
const Asset=preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const EYE_HEIGHT=1.62
const ADS_SECONDS=0.40
const OPTIC_SOCKET=Vector3(0,0.1066,-0.015)
const LENS_CENTER=OPTIC_SOCKET+Vector3(0,0.028,-0.00856)
const LENS_HALF_SIZE=Vector2(0.015,0.013)
const TARGET_EYE_DISTANCE=0.127
const OPTIC_MODELS=["sq01_frameless","sq02_thinframe"]
var optic_variant=1 # default thin protective frame; 1/2 switch in the isolated lab
var arms: Node3D
var skeleton: Skeleton3D
var animation: AnimationPlayer
var weapon: Node3D
var optic: Node3D
var lens: MeshInstance3D
var lens_material: ShaderMaterial
var camera: Camera3D
var amount=0.0
var wants_ads=false
var failure=""
var solver_failures: Array[String]=[]
var contact: Dictionary={}
var reference: Dictionary={}
var contact_error={"R":0.0,"L":0.0}
var baseline_positions: Array[Vector3]=[]
var baseline_scales: Array[Vector3]=[]
var automatic=true
func _ready() -> void:
    arms=load(_get_arms_asset()).instantiate()
    arms.position.y=-EYE_HEIGHT
    add_child(arms)
    skeleton=_find_class(arms,"Skeleton3D")
    animation=_find_class(arms,"AnimationPlayer")
    if skeleton==null or animation==null or not animation.has_animation("fps_ads"):
        failure="Missing baked FPS rig/animation";push_error(failure);return
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads");animation.pause();animation.seek(0,true)
    skeleton.force_update_all_bone_transforms()
    var result=Asset.instantiate_checked("ak",Asset.BASE,{"optic":OPTIC_MODELS[optic_variant]})
    if result.root==null:failure=str(result.failures);push_error(failure);return
    weapon=result.root;optic=result.optic;add_child(weapon)
    if optic==null:failure="Missing reusable optic";push_error(failure);return
    lens=optic.lens
    lens_material=optic.material
    weapon.transform=weapon_pose(0)
    for side in ["R","L"]:
        var wrist=IK.world(skeleton,skeleton.find_bone("wrist."+side))
        var target=Asset.find_named(weapon,"WPN_Grip_R" if side=="R" else "WPN_Support_L").global_position
        contact[side]=wrist.affine_inverse()*target
        reference[side]=weapon.global_basis.inverse()*wrist.basis
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b))
        baseline_scales.append(skeleton.get_bone_pose_scale(b))
    _set_layer(self,1<<9)
    sample(0)
func _get_arms_asset() -> String:
    return "res://assets/fps/ak/square_ads/arms_ads.gltf"
func set_optic_variant(index: int) -> void:
    if index<0 or index>=OPTIC_MODELS.size():return
    optic_variant=index
    var result:=Asset.set_optic(weapon,OPTIC_MODELS[index])
    if not (result.failures as Array).is_empty():
        failure=str(result.failures);push_error(failure);return
    optic=result.node
    # The FPS adapter is the one camera-parameter writer for this presentation.
    optic.set_process(false)
    lens=optic.lens
    lens_material=optic.material
    _set_layer(optic,1<<9)
    update_optic()
func _find_class(node: Node,type_name: String):
    if node.is_class(type_name):return node
    for child in node.get_children():
        var found=_find_class(child,type_name)
        if found!=null:return found
    return null
func _set_layer(node: Node,layer: int) -> void:
    if node is VisualInstance3D:node.layers=layer
    for child in node.get_children():_set_layer(child,layer)
static func weight(value: float) -> float:
    return smoothstep(0,1,clampf(value,0,1))
static func weapon_pose(value: float) -> Transform3D:
    var w=weight(value)
    var hip=Transform3D(Basis(Vector3.UP,-0.045)*Basis(Vector3.RIGHT,-0.10),Vector3(0.18,-0.27,-0.28))
    var ads=Transform3D(Basis.IDENTITY,Vector3(0,-LENS_CENTER.y,-TARGET_EYE_DISTANCE-LENS_CENTER.z))
    return Transform3D(hip.basis.slerp(ads.basis,w),hip.origin.lerp(ads.origin,w))
func _process(delta: float) -> void:
    if automatic:advance(delta)
func advance(delta: float) -> void:
    if delta<0 or not failure.is_empty():return
    sample(move_toward(amount,1.0 if wants_ads else 0.0,delta/ADS_SECONDS))
func sample(value: float) -> void:
    if not failure.is_empty():return
    amount=clampf(value,0,1)
    animation.seek(amount*ADS_SECONDS,true)
    skeleton.force_update_all_bone_transforms()
    weapon.transform=weapon_pose(amount)
    # Baked pose first, then a single rotations-only contact correction writer.
    for side in ["R","L"]:
        var target=Asset.find_named(weapon,"WPN_Grip_R" if side=="R" else "WPN_Support_L").global_position
        # basis 保留缩放（v4 整套 ×0.90 缩放壳）：手腕骨架同样带 0.9，掌心偏移按 0.9 算
        # 才能精确落在缩小的握把上——goal.origin = target - 0.9R·c 与实际掌心自洽。
        var basis: Basis=weapon.global_basis*reference[side]
        var goal=Transform3D(basis,target-basis*contact[side])
        var pole=to_global(Vector3(0.48 if side=="R" else -0.48,-0.47,-0.20))
        var result=IK.solve(skeleton,side,goal,pole)
        if not result.ok:
            var label="%s at %.4f: %s"%[side,amount,str(result)]
            if not solver_failures.has(label):solver_failures.append(label)
        contact_error[side]=(IK.world(skeleton,skeleton.find_bone("wrist."+side))*contact[side]).distance_to(target)
    update_optic()
func update_optic() -> void:
    if camera==null or optic==null:return
    optic.camera=camera
    optic.update_optic()
# CPU counterpart of the same rounded-square aperture in the lens shader.
func optical_hit(eye: Vector3) -> Dictionary:
    return optic.optical_hit(eye)
func eye_distance() -> float:
    if camera==null:return NAN
    return float(optic.optical_hit(camera.global_position).distance_m)
