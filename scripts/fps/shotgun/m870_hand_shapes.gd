extends RefCounted
## Dedicated load pinch built on PR58 fingers. Rotation-only, cached once per rig.
## CCD targets finger PADS (extrapolated distal tips), not metacarpal/bone-head average.
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
var rotations:Dictionary={}
var report:Dictionary={}

static func tip(sk:Skeleton3D,digit:int,side:String) -> Vector3:
    var last:=IK.world(sk,sk.find_bone("finger%d-3.%s"%[digit,side])).origin
    var prev:=IK.world(sk,sk.find_bone("finger%d-2.%s"%[digit,side])).origin
    return last+(last-prev)*0.70

func build(sk:Skeleton3D) -> void:
    var saved:Dictionary={}
    for digit in [1,2]:
        for part in [1,2,3]:
            var bone:=sk.find_bone("finger%d-%d.L"%[digit,part])
            saved[bone]=sk.get_bone_pose_rotation(bone)
    var thumb:=tip(sk,1,"L");var index:=tip(sk,2,"L")
    var middle:Vector3=(thumb+index)*0.5
    var across:Vector3=(thumb-index).normalized()
    # 18mm pad gap accommodates the 12-gauge hull plus glove surface thickness.
    for digit in [1,2]:
        var target:Vector3=middle+across*(0.009 if digit==1 else -0.009)
        for iteration in 18:
            for part in [3,2,1]:
                var bone:=sk.find_bone("finger%d-%d.L"%[digit,part])
                var origin:=IK.world(sk,bone).origin
                var before:Vector3=tip(sk,digit,"L")-origin
                var after:Vector3=target-origin
                if minf(before.length(),after.length())<1e-6:continue
                var delta:=Quaternion(before.normalized(),after.normalized())
                var angle:=delta.get_angle()
                if angle>deg_to_rad(12.0):delta=Quaternion.IDENTITY.slerp(delta,deg_to_rad(12.0)/angle)
                IK.set_world_basis(sk,bone,Basis(delta)*IK.world(sk,bone).basis)
                var candidate:=sk.get_bone_pose_rotation(bone)
                var max_angle:=deg_to_rad(65.0 if part==1 else 50.0)
                var moved:=2.0*acos(clampf(absf(candidate.dot(saved[bone])),0.0,1.0))
                if moved>max_angle:sk.set_bone_pose_rotation(bone,(saved[bone] as Quaternion).slerp(candidate,max_angle/moved))
                sk.force_update_all_bone_transforms()
    for bone in saved:rotations[bone]=sk.get_bone_pose_rotation(bone)
    report={"before_pad_gap_m":thumb.distance_to(index),"pad_gap_m":tip(sk,1,"L").distance_to(tip(sk,2,"L")),"bones":rotations.size(),"rotation_only":true}
    for bone in saved:sk.set_bone_pose_rotation(bone,saved[bone])
    sk.force_update_all_bone_transforms()

func apply(sk:Skeleton3D,weight:float) -> void:
    for bone in rotations:sk.set_bone_pose_rotation(bone,sk.get_bone_pose_rotation(bone).slerp(rotations[bone],clampf(weight,0,1)).normalized())
    sk.force_update_all_bone_transforms()
