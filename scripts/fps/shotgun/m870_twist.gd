extends RefCounted
## Transport the unwrapped wrist twist continuously; cloth axial roll has an 80ms response.
## Only distributes roll over the original collinear forearm chain. Wrist basis is exact.
const Hands=preload("res://scripts/fps/ak/fps_hand_pose.gd")
var applied:Dictionary={}
func reset() -> void:applied.clear()
func distribute(sk:Skeleton3D,side:String,wrist_world:Basis,center:float,dt:float) -> Dictionary:
    var wrist:=sk.find_bone("wrist."+side)
    var l1:=sk.find_bone("lowerarm01."+side);var l2:=sk.find_bone("lowerarm02."+side)
    var before:=wrapf(Hands.twist_angle(sk,side),center-PI,center+PI)
    var value:float=applied.get(side,before)
    value=lerpf(value,before,1.0-exp(-maxf(dt,0.0)/0.08));applied[side]=value
    var position:Vector3=(sk.global_transform*sk.get_bone_global_pose(wrist)).origin
    var axis1:=sk.get_bone_rest(l2).origin.normalized();var axis2:=sk.get_bone_rest(wrist).origin.normalized()
    sk.set_bone_pose_rotation(l1,(sk.get_bone_pose_rotation(l1)*Quaternion(axis1,value*Hands.TWIST_SHARE[0])).normalized())
    sk.force_update_all_bone_transforms()
    sk.set_bone_pose_rotation(l2,(sk.get_bone_pose_rotation(l2)*Quaternion(axis2,value*Hands.TWIST_SHARE[1])).normalized())
    sk.force_update_all_bone_transforms()
    var parent:Basis=sk.global_basis*sk.get_bone_global_pose(l2).basis
    sk.set_bone_pose_rotation(wrist,(parent.inverse()*wrist_world).orthonormalized().get_rotation_quaternion())
    sk.force_update_all_bone_transforms()
    return {"before_rad":before,"distributed_rad":value,"after_rad":Hands.twist_angle(sk,side),"wrist_shift_m":position.distance_to((sk.global_transform*sk.get_bone_global_pose(wrist)).origin)}
