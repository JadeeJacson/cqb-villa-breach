extends SkeletonModifier3D
## Additive, spring-supported LOCAL hit reaction; NOT a partial physical ragdoll.
## Attach under Skeleton3D after locomotion / aim / IK modifiers. Never drives root or legs.
var rag:Node
var offsets:Dictionary={}
var stiffness:=90.0
var damping:=18.0
var max_angle:=.16
var max_speed:=3.0
func configure(controller:Node)->String:
 if is_instance_valid(rag):return 'already_configured'
 if not is_instance_valid(controller) or controller.state!='animated' or get_parent()!=controller.skeleton:return 'skeleton_mismatch'
 rag=controller;influence=1.0;return ''
func hit(part:String,world_direction:Vector3,strength:float=2.4)->String:
 if not is_instance_valid(rag) or rag.state!='animated':return 'not_alive'
 if not world_direction.is_finite() or world_direction.length_squared()<.000001 or not is_finite(strength) or strength<0:return 'invalid_hit'
 var selected:=part
 if selected in ['torso','pelvis']:selected='chest'
 if not selected in ['chest','head','upperarm_L','upperarm_R','forearm_L','forearm_R']:return 'unsupported_part'
 var body:PhysicalBone3D=rag.bodies[selected];var bone:=body.get_bone_id()
 var frame:Basis=rag.skeleton.global_basis*rag.skeleton.get_bone_global_pose(bone).basis
 var axis:=Vector3.UP.cross(world_direction.normalized())
 if axis.length_squared()<.001:axis=rag.skeleton.global_basis.x
 var local:Vector3=frame.inverse()*axis.normalized()
 if not offsets.has(bone):offsets[bone]={'angle':Vector3.ZERO,'speed':Vector3.ZERO}
 offsets[bone].speed=(offsets[bone].speed+local*minf(strength,6.0)*.45).limit_length(max_speed)
 return ''
func advance_spring(dt:float)->void:
 if not is_finite(dt) or dt<=0:return
 # Limit catchup after stalls; small stable integration steps independent of renderer.
 var remaining:=minf(dt,.1)
 while remaining>0:
  var step:=minf(remaining,1.0/120.0);remaining-=step
  for bone in offsets:
   var row:Dictionary=offsets[bone]
   row.speed+=( -stiffness*row.angle-damping*row.speed)*step
   row.angle=(row.angle+row.speed*step).limit_length(max_angle)
 for bone in offsets.keys():
  if offsets[bone].angle.length()<.00001 and offsets[bone].speed.length()<.00001:offsets.erase(bone)
func stop()->void:
 offsets.clear();active=false
func _process_modification()->void:
 if not is_instance_valid(rag):return
 if rag.state!='animated':stop();return
 advance_spring(get_process_delta_time())
 var skel:=get_skeleton()
 for bone:int in offsets:
  var angle:Vector3=offsets[bone].angle
  if angle.length_squared()>.0000000001:
   skel.set_bone_pose_rotation(bone,skel.get_bone_pose_rotation(bone)*Quaternion(angle.normalized(),angle.length()))
