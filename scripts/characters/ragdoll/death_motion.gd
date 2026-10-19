extends RefCounted
## WORLD-space samples of the actual posed segment centers, not animation names.
## Root velocity is authoritative; articulated residuals are mass-centered so
## a walking clip cannot accidentally add a second copy of locomotion speed.
static func capture(rig:Skeleton3D, bodies:Dictionary)->Dictionary:
 var result:={}
 rig.force_update_all_bone_transforms()
 for part in bodies:
  var body:PhysicalBone3D=bodies[part]
  result[part]=rig.global_transform*rig.get_bone_global_pose(body.get_bone_id())*body.body_offset
 return result

static func derive(previous:Dictionary,current:Dictionary,dt:float,root_velocity:Vector3,bodies:Dictionary)->Dictionary:
 if not is_finite(dt) or dt<=0.0 or not root_velocity.is_finite() or bodies.is_empty():return {}
 if previous.size()!=bodies.size() or current.size()!=bodies.size():return {}
 var result:={}
 var mean:=Vector3.ZERO
 var mass:=0.0
 for part in bodies:
  var a=previous.get(part);var b=current.get(part)
  if not a is Transform3D or not b is Transform3D:return {}
  if not a.is_finite() or not b.is_finite():return {}
  var linear:Vector3=(b.origin-a.origin)/dt
  var delta:Quaternion=b.basis.orthonormalized().get_rotation_quaternion()*a.basis.orthonormalized().get_rotation_quaternion().inverse()
  if delta.w<0.0:delta=-delta
  var angle:=delta.get_angle()
  var angular:=Vector3.ZERO if absf(angle)<.000001 else delta.get_axis()*angle/dt
  # Teleports/discontinuous clips must be rejected rather than launched.
  if not linear.is_finite() or not angular.is_finite() or linear.length()>15.0 or angular.length()>20.0:return {}
  result[part]={"linear":linear,"angular":angular}
  var m:float=bodies[part].mass
  mean+=linear*m;mass+=m
 if mass<=0.0:return {}
 mean/=mass
 for row:Dictionary in result.values():row.linear+=root_velocity-mean
 return result
