extends RefCounted
## Shared authoring/runtime pose solver. Only callers own update order; no process callback.
## Uses the existing anatomical chain (including its roll joints), not a replacement rig.
## Reference switch is process-local and never touches project/user settings.
static var batched_limbs:bool=not "--character-reference" in OS.get_cmdline_user_args()
static func clone_skeleton(source: Skeleton3D) -> Skeleton3D:
    var result := Skeleton3D.new()
    for i in source.get_bone_count():
        result.add_bone(source.get_bone_name(i))
        result.set_bone_parent(i,source.get_bone_parent(i))
        result.set_bone_rest(i,source.get_bone_rest(i))
        result.set_bone_pose(i,source.get_bone_pose(i))
    return result
static func snapshot(sk: Skeleton3D) -> Array[Transform3D]:
    var result: Array[Transform3D] = []
    for i in sk.get_bone_count(): result.append(sk.get_bone_pose(i))
    return result
static func apply(sk: Skeleton3D, pose: Array[Transform3D]) -> void:
    for i in pose.size():sk.set_bone_pose(i,pose[i])
    sk.force_update_all_bone_transforms()
static func point(sk: Skeleton3D, name: String) -> Vector3:
    return sk.get_bone_global_pose(sk.find_bone(name)).origin
static func set_global_basis(sk: Skeleton3D, bone: int, basis: Basis, commit: bool = true) -> void:
    var parent := sk.get_bone_parent(bone)
    var parent_basis := sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
    sk.set_bone_pose_rotation(bone,(parent_basis.inverse()*basis).orthonormalized().get_rotation_quaternion())
    if commit: sk.force_update_all_bone_transforms()
static func align(sk: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
    if from.length()<0.00001 or to.length()<0.00001:return
    var delta := Quaternion(from.normalized(),to.normalized())
    set_global_basis(sk,bone,Basis(delta)*sk.get_bone_global_pose(bone).basis)
static func arm(sk: Skeleton3D, side: String, goal: Transform3D, pole: Vector3, commit: bool = true) -> float:
    return limb(sk,"upperarm01."+side,"lowerarm01."+side,"wrist."+side,goal,pole,commit)
## Godot 4.7.2 get_bone_global_pose() updates its dirty ancestor chain natively.
## Keep sequential dependencies (including roll joints and scaled chains), but do
## not traverse/notify the WHOLE skeleton after every individual rotation write.
## Default is an immediate commit for standalone callers. Inside the production
## pose pass, defer until _sync_ports(), before same-tick hitboxes and death capture.
static func _set_dependency_basis(sk:Skeleton3D,bone:int,basis:Basis) -> void:
    var parent:=sk.get_bone_parent(bone)
    var parent_basis:=sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
    sk.set_bone_pose_rotation(bone,(parent_basis.inverse()*basis).orthonormalized().get_rotation_quaternion())
static func _align_dependency(sk:Skeleton3D,bone:int,from:Vector3,to:Vector3) -> void:
    if from.length()<.00001 or to.length()<.00001:return
    var delta:=Quaternion(from.normalized(),to.normalized())
    _set_dependency_basis(sk,bone,Basis(delta)*sk.get_bone_global_pose(bone).basis)
static func limb(sk: Skeleton3D, upper_name: String, lower_name: String, end_name: String, goal: Transform3D, pole: Vector3, commit: bool = true) -> float:
    if not batched_limbs:return _limb_reference(sk,upper_name,lower_name,end_name,goal,pole)
    var upper := sk.find_bone(upper_name)
    var lower := sk.find_bone(lower_name)
    var wrist := sk.find_bone(end_name)
    var shoulder := sk.get_bone_global_pose(upper).origin
    var elbow := sk.get_bone_global_pose(lower).origin
    var hand := sk.get_bone_global_pose(wrist).origin
    var a := shoulder.distance_to(elbow)
    var b := elbow.distance_to(hand)
    var direction := goal.origin-shoulder
    var distance := clampf(direction.length(),absf(a-b)+0.0001,a+b-0.0001)
    var axis := direction.normalized()
    var across := pole-shoulder
    across = (across-axis*across.dot(axis)).normalized()
    var along := (a*a-b*b+distance*distance)/(2.0*distance)
    var height := sqrt(maxf(0,a*a-along*along))
    var target_elbow := shoulder+axis*along+across*height
    _align_dependency(sk,upper,elbow-shoulder,target_elbow-shoulder)
    elbow=sk.get_bone_global_pose(lower).origin
    hand=sk.get_bone_global_pose(wrist).origin
    _align_dependency(sk,lower,hand-elbow,goal.origin-elbow)
    _set_dependency_basis(sk,wrist,goal.basis)
    if commit: sk.force_update_all_bone_transforms()
    return sk.get_bone_global_pose(wrist).origin.distance_to(goal.origin)
static func _limb_reference(sk: Skeleton3D, upper_name: String, lower_name: String, end_name: String, goal: Transform3D, pole: Vector3) -> float:
    var upper := sk.find_bone(upper_name)
    var lower := sk.find_bone(lower_name)
    var wrist := sk.find_bone(end_name)
    var shoulder := sk.get_bone_global_pose(upper).origin
    var elbow := sk.get_bone_global_pose(lower).origin
    var hand := sk.get_bone_global_pose(wrist).origin
    var a := shoulder.distance_to(elbow)
    var b := elbow.distance_to(hand)
    var direction := goal.origin-shoulder
    var distance := clampf(direction.length(),absf(a-b)+0.0001,a+b-0.0001)
    var axis := direction.normalized()
    var across := pole-shoulder
    across = (across-axis*across.dot(axis)).normalized()
    var along := (a*a-b*b+distance*distance)/(2.0*distance)
    var height := sqrt(maxf(0,a*a-along*along))
    var target_elbow := shoulder+axis*along+across*height
    align(sk,upper,elbow-shoulder,target_elbow-shoulder)
    elbow=sk.get_bone_global_pose(lower).origin
    hand=sk.get_bone_global_pose(wrist).origin
    align(sk,lower,hand-elbow,goal.origin-elbow)
    set_global_basis(sk,wrist,goal.basis)
    return sk.get_bone_global_pose(wrist).origin.distance_to(goal.origin)
static func fit_head(sk: Skeleton3D, sight: Vector3, facing: Basis) -> Dictionary:
    var neck := sk.find_bone("neck01")
    var head := sk.find_bone("head")
    var n := sk.get_bone_global_pose(neck)
    var h := sk.get_bone_global_pose(head)
    var offset := h.affine_inverse()*point(sk,"eye.R")
    var head_basis := Basis(Vector3.BACK,0.12)*facing
    var best := INF
    var chosen := Vector2.ZERO
    # Bounded two-angle pose fit. Pure authoring, not a per-frame look-at override.
    for ri in range(0,36):
        for pi in range(0,36):
            var r := float(ri)*0.02
            var p := float(pi)*0.02
            var rotation := Basis(Vector3.BACK,r)*Basis(Vector3.RIGHT,p)
            var eye := n.origin+rotation*(h.origin-n.origin)+head_basis*offset
            var error := Vector2(eye.x-sight.x,eye.y-sight.y).length_squared()
            if error<best:best=error;chosen=Vector2(r,p)
    for step:float in [0.002,0.0002]:
        var centre:=chosen
        for ri in range(-10,11):
            for pi in range(-10,11):
                var candidate:=Vector2(clampf(centre.x+ri*step,0,0.7),clampf(centre.y+pi*step,0,0.7))
                var rotation:=Basis(Vector3.BACK,candidate.x)*Basis(Vector3.RIGHT,candidate.y)
                var eye:=n.origin+rotation*(h.origin-n.origin)+head_basis*offset
                var error:=Vector2(eye.x-sight.x,eye.y-sight.y).length_squared()
                if error<best:best=error;chosen=candidate
    var delta := Basis(Vector3.BACK,chosen.x)*Basis(Vector3.RIGHT,chosen.y)
    set_global_basis(sk,neck,delta*n.basis)
    set_global_basis(sk,head,head_basis)
    return {"eye_axis_error_m":sqrt(best),"neck_roll_rad":chosen.x,"neck_pitch_rad":chosen.y}
