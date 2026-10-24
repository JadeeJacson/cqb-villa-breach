extends RefCounted
## Near-contact dissipative guard. No positional correction or repulsion force.
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
const Equipment=preload('res://scripts/characters/ragdoll/equipment_collision.gd')
# Start dissipating before a fast forearm crosses a whole contact gap in one
# 60Hz step. This changes velocity only; there is no pose/position correction.
const SKIN:=.10
# Shared-point equal/opposite impulse remains energy-dissipative. The old
# .9 N.s cap exhausted the available response on the pelvis crossing case.
const MAX_IMPULSE:=4.0
static func impulse(normal:Vector3,relative_velocity:Vector3,inverse_effective_mass:float)->Vector3:
 if not normal.is_finite() or not relative_velocity.is_finite() or not is_finite(inverse_effective_mass) or inverse_effective_mass<=.000001:return Vector3.ZERO
 var closing:=relative_velocity.dot(normal)
 if closing>=-.05:return Vector3.ZERO
 return normal*minf(MAX_IMPULSE,-closing*1.0/inverse_effective_mass)
static func apply_pair(a:PhysicalBone3D,b:PhysicalBone3D,equipment_only:bool=false)->void:
 var aa:=Contacts.capsule(a)
 if aa.is_empty():return
 var chosen:Array=[];var best:=INF;var points:PackedVector3Array
 for shape in Equipment.shapes(b,equipment_only):
  var candidate:=Contacts.shape_capsule(shape)
  var pair:=Geometry3D.get_closest_points_between_segments(aa[0],aa[1],candidate[0],candidate[1])
  var gap:float=pair[0].distance_to(pair[1])-float(aa[2])-float(candidate[2])
  if gap<best:best=gap;chosen=candidate;points=pair
 if chosen.is_empty() or best>SKIN:return
 var bb:=chosen;var separation:Vector3=points[0]-points[1];var distance:=separation.length()
 if distance<.00001:return
 var state_a:=PhysicsServer3D.body_get_direct_state(a.get_rid());var state_b:=PhysicsServer3D.body_get_direct_state(b.get_rid())
 if state_a==null or state_b==null:return
 var normal:=separation/distance
 # Apply both impulses at ONE shared world point: no net linear/angular impulse.
 var point:Vector3=(points[0]-normal*float(aa[2])+points[1]+normal*float(bb[2]))*.5
 var ra:=point-a.global_position;var rb:=point-b.global_position
 var velocity:Vector3=state_a.linear_velocity+state_a.angular_velocity.cross(ra)-state_b.linear_velocity-state_b.angular_velocity.cross(rb)
 var angular_a:=ra.cross(normal);var angular_b:=rb.cross(normal)
 var inverse:float=state_a.inverse_mass+state_b.inverse_mass+angular_a.dot(state_a.inverse_inertia_tensor*angular_a)+angular_b.dot(state_b.inverse_inertia_tensor*angular_b)
 var j:=impulse(normal,velocity,inverse)
 if j.is_zero_approx():return
 PhysicsServer3D.body_apply_impulse(a.get_rid(),j,ra)
 PhysicsServer3D.body_apply_impulse(b.get_rid(),-j,rb)
static func apply(controller:Node)->void:
 for arm in ['forearm_L','forearm_R','hand_L','hand_R']:
  for torso in ['pelvis','abdomen','chest']:apply_pair(controller.bodies[arm],controller.bodies[torso])
 # Upper-arm/chest joint remains solver-excluded; only garment volumes get a
 # velocity-only guard, avoiding adjacent shoulder contact explosions.
 for arm in ['upperarm_L','upperarm_R']:apply_pair(controller.bodies[arm],controller.bodies.chest,true)
 for left in ['thigh_L','shin_L','foot_L']:
  for right in ['thigh_R','shin_R','foot_R']:apply_pair(controller.bodies[left],controller.bodies[right])
