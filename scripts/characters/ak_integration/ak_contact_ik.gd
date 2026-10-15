extends RefCounted
## Rotation-only analytic two-bone solve; never changes bone origins/rest/lengths.
static func set_world_basis(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
    var parent := skeleton.get_bone_parent(bone)
    var parent_basis := skeleton.global_basis
    if parent >= 0:
        parent_basis = skeleton.global_basis * skeleton.get_bone_global_pose(parent).basis
    skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * basis).orthonormalized().get_rotation_quaternion())
    skeleton.force_update_all_bone_transforms()

static func world(skeleton: Skeleton3D, bone: int) -> Transform3D:
    return skeleton.global_transform * skeleton.get_bone_global_pose(bone)

static func solve(skeleton: Skeleton3D, side: String, goal: Transform3D, pole: Vector3) -> Dictionary:
    var shoulder := skeleton.find_bone("upperarm01." + side)
    var elbow := skeleton.find_bone("lowerarm01." + side)
    var wrist := skeleton.find_bone("wrist." + side)
    if mini(shoulder, mini(elbow, wrist)) < 0:
        return {"ok":false,"reason":"missing arm chain"}
    var a := world(skeleton, shoulder).origin
    var b := world(skeleton, elbow).origin
    var c := world(skeleton, wrist).origin
    var upper := a.distance_to(b)
    var lower := b.distance_to(c)
    var delta := goal.origin - a
    var reach := delta.length()
    if reach < 0.0001 or reach > upper + lower - 0.00001 or reach < absf(upper-lower)+0.00001:
        return {"ok":false,"reason":"unreachable wrist target","reach":reach,"limit":upper+lower}
    var direction := delta / reach
    var outside := pole - a
    outside -= direction * outside.dot(direction)
    if outside.length() < 0.0001:
        return {"ok":false,"reason":"degenerate elbow pole"}
    outside = outside.normalized()
    var along := (upper*upper-lower*lower+reach*reach) / (2.0*reach)
    var elbow_goal := a + direction*along + outside*sqrt(maxf(0.0,upper*upper-along*along))
    var old_upper := (b-a).normalized()
    var next_upper := (elbow_goal-a).normalized()
    var rotation := Quaternion(old_upper,next_upper)
    set_world_basis(skeleton, shoulder, Basis(rotation)*world(skeleton,shoulder).basis)
    b = world(skeleton,elbow).origin
    c = world(skeleton,wrist).origin
    rotation = Quaternion((c-b).normalized(),(goal.origin-b).normalized())
    set_world_basis(skeleton,elbow,Basis(rotation)*world(skeleton,elbow).basis)
    set_world_basis(skeleton,wrist,goal.basis)
    return {"ok":true,"error_m":world(skeleton,wrist).origin.distance_to(goal.origin),"upper_m":upper,"lower_m":lower}
