extends Node3D
## Isolated first-person presentation. Never owns production ammo/shooting.
const Asset=preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const EYE_HEIGHT=1.62
const ADS_SECONDS=0.40
const OPTIC_OFFSET=Vector3(0,0,0.12) # rearward mount on the receiver, not a change to the AK asset
const LENS_CENTER=Vector3(0,0.180,0.096)
const LENS_RADIUS=0.0215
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
    arms=load("res://assets/fps/ak/arms_ads.gltf").instantiate()
    arms.position.y=-EYE_HEIGHT
    add_child(arms)
    skeleton=_find_class(arms,"Skeleton3D")
    animation=_find_class(arms,"AnimationPlayer")
    if skeleton==null or animation==null or not animation.has_animation("fps_ads"):
        failure="Missing baked FPS rig/animation";push_error(failure);return
    animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    animation.play("fps_ads");animation.pause();animation.seek(0,true)
    skeleton.force_update_all_bone_transforms()
    var result=Asset.instantiate_checked("ak")
    if result.root==null:failure=str(result.failures);push_error(failure);return
    weapon=result.root;add_child(weapon)
    optic=load("res://assets/fps/ak/reddot_body.gltf").instantiate()
    optic.position=OPTIC_OFFSET
    weapon.add_child(optic)
    weapon.transform=weapon_pose(0)
    for side in ["R","L"]:
        var wrist=IK.world(skeleton,skeleton.find_bone("wrist."+side))
        var target=Asset.find_named(weapon,"WPN_Grip_R" if side=="R" else "WPN_Support_L").global_position
        contact[side]=wrist.affine_inverse()*target
        reference[side]=weapon.global_basis.inverse()*wrist.basis
    for b in skeleton.get_bone_count():
        baseline_positions.append(skeleton.get_bone_pose_position(b))
        baseline_scales.append(skeleton.get_bone_pose_scale(b))
    lens=MeshInstance3D.new();lens.name="CollimatedLensSurface"
    var quad=QuadMesh.new();quad.size=Vector2.ONE*LENS_RADIUS*2.0;lens.mesh=quad
    lens.position=LENS_CENTER
    lens_material=ShaderMaterial.new();lens_material.shader=preload("res://scripts/fps/ak/fps_reddot.gdshader")
    lens.material_override=lens_material;weapon.add_child(lens)
    _set_layer(self,1<<9)
    sample(0)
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
    var ads=Transform3D(Basis.IDENTITY,Vector3(0,-0.180,-0.35))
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
    if camera==null:return
    var eye=weapon.to_local(camera.global_position)
    var dot_center=Vector2(eye.x-LENS_CENTER.x,LENS_CENTER.y-eye.y)/LENS_RADIUS
    lens_material.set_shader_parameter("dot_center",dot_center)
    lens_material.set_shader_parameter("eye_behind_lens",eye.z>LENS_CENTER.z)
    # Nominal 6-MOA angular diameter; subpixel dots use a documented readability floor.
    lens_material.set_shader_parameter("dot_radius_aperture",0.000872665*absf(eye.z-LENS_CENTER.z)/LENS_RADIUS)
# CPU counterpart of collimated ray/lens intersection; used by optical acceptance.
func optical_hit(eye: Vector3) -> Dictionary:
    var local_eye=weapon.to_local(eye)
    if local_eye.z<=LENS_CENTER.z:return {"visible":false,"reason":"eye in front/backward"}
    var p=Vector3(local_eye.x,local_eye.y,LENS_CENTER.z)
    var radial=Vector2(p.x-LENS_CENTER.x,p.y-LENS_CENTER.y).length()
    # Both tube rims must pass. View along axis has constant x/y.
    return {"visible":radial<LENS_RADIUS,"point":weapon.to_global(p),"radial":radial}
