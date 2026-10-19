extends "res://scripts/characters/ragdoll/character_ragdoll.gd"
# Actual never-created joints. Setting an existing PhysicalBone to NONE alone
# does not clear the server joint in this engine version (official source).
func _bind_joints_current_pose()->void:
 for b:PhysicalBone3D in bodies.values():
  b.global_transform=skeleton.global_transform*skeleton.get_bone_global_pose(b.get_bone_id())*b.body_offset
func begin_death(velocity:Vector3,part:String,impulse:Vector3,world_hit:Vector3)->String:
 var result:=super.begin_death(velocity,part,impulse,world_hit)
 _damping_pairs.clear()
 return result
