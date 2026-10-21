extends RefCounted
## Optional low-speed presentation release. Own RNG; no root warp.
## Stage23 adds a bounded horizontal chest impulse, separately switchable.
## Small equal/opposite joint torque impulses model asymmetric residual support release.
const DEFAULT_STRENGTH:=1.4
const DEFAULT_DIRECTION_STRENGTH:=2.8
static func plan(seed_value:int,velocity:Vector3,impact:Vector3,strength:float=DEFAULT_STRENGTH,direction_enabled:bool=true,direction_strength:float=DEFAULT_DIRECTION_STRENGTH,staged_support:bool=true)->Dictionary:
 if not is_finite(direction_strength) or direction_strength<0.0 or direction_strength>4.0:return {}
 if not is_finite(strength) or strength<.5 or strength>1.6:return {}
 var speed:=Vector2(velocity.x,velocity.z).length()
 var gain:=clampf(1.0-speed/.55,0,1)*clampf(1.0-absf(velocity.y)/.5,0,1)
 if gain<=.001:return {}
 gain*=1.0/(1.0+impact.length()/8.0)
 var rng:=RandomNumberGenerator.new();rng.seed=seed_value
 var result:={'seed':seed_value,'gain':gain,'support_left':rng.randf()<.5,'lean':rng.randf_range(-1.0,1.0),'roll':rng.randf_range(-1.0,1.0),'knee':rng.randf_range(.035,.075),'waist':rng.randf_range(.055,.11),'lateral_deg':rng.randf_range(11.0,18.0),'delay':rng.randf_range(.035,.12),'strength':strength}
 # 1.0 reproduces stage21 joint inputs; extra direction draws are appended below.
 if strength!=1.0:result.delay=.035+(float(result.delay)-.035)*strength
 # Additional private draws only AFTER all stage21/22 joint draws.
 var angle:=rng.randf_range(0.0,TAU)
 result['push_local']=Vector3(cos(angle),0,sin(angle))*rng.randf_range(1.0,2.0)*direction_strength if direction_enabled else Vector3.ZERO
 result['direction_strength']=direction_strength
 result['linear_energy_cap']=.20*maxf(1.0,direction_strength)
 result['staged_support']=staged_support
 result['second_delay']=float(result.delay)+rng.randf_range(.055,.14)
 return result
static func waist_damping(choice:Dictionary,elapsed:float)->float:
 if choice.is_empty() or not choice.get('staged_support',false):return 1.0
 # Brief residual resistance, then release; never target an upright pose.
 return lerpf(1.15,.50,smoothstep(.14,.65,elapsed))
static func apply_limits(controller:Node,choice:Dictionary)->void:
 if choice.is_empty():return
 # A standing hip is not a spherical shoulder: limit ADDITIONAL lateral splay,
 # preserving the existing stance and sagittal flexion. Derive axes from actual joint frame.
 var side_axis:Vector3=controller.skeleton.global_basis.z.normalized()
 for part in ['thigh_L','thigh_R']:
  var body:PhysicalBone3D=controller.bodies[part]
  var frame:Basis=body.global_basis*Basis.from_euler(body.joint_rotation)
  var dots:=[absf(frame.x.dot(side_axis)),absf(frame.y.dot(side_axis)),absf(frame.z.dot(side_axis))]
  var index:int=dots.find(dots.max())
  # Do not clamp the twist axis if the rig is already in a non-standing pose.
  if index==1 or dots[index]<.75:continue
  var axis:String=['x','y','z'][index]
  # PhysicalBone3D inspector properties are DEGREES (server API uses radians).
  var prefix:='joint_constraints/'+axis+'/'
  var lower:float=body.get(prefix+'angular_limit_lower')
  var upper:float=body.get(prefix+'angular_limit_upper')
  var target:float=choice.lateral_deg
  body.set(prefix+'angular_limit_lower',lerpf(lower,maxf(lower,-target),choice.gain))
  body.set(prefix+'angular_limit_upper',lerpf(upper,minf(upper,target),choice.gain))
static func bounded_impulse(torque:Vector3,relative:Vector3,inverse:Basis)->Vector3:
 # For scale k<=1: positive deltaE <= k*linear + k^2*quadratic <= .15 J.
 var linear:=maxf(0.0,relative.dot(torque))
 var quadratic:=maxf(0.0,.5*torque.dot(inverse*torque))
 var energy_bound:=linear+quadratic
 return torque*(.15/energy_bound) if energy_bound>.15 else torque
static func bounded_push(impulse:Vector3,velocity:Vector3,inverse_mass:float,energy_cap:float=.20)->Vector3:
 # Central impulse deltaE = v dot J + .5*inverse_mass*J^2. Max +0.20 J.
 if not impulse.is_finite() or not velocity.is_finite() or not is_finite(inverse_mass) or inverse_mass<=0 or not is_finite(energy_cap) or energy_cap<=0:return Vector3.ZERO
 var bound:=maxf(0.0,velocity.dot(impulse))+.5*inverse_mass*impulse.length_squared()
 return impulse*(energy_cap/bound) if bound>energy_cap else impulse
static func apply_direction(controller:Node,choice:Dictionary)->void:
 var local_push:Vector3=choice.get('push_local',Vector3.ZERO)
 choice['applied_push']=Vector3.ZERO
 if local_push.is_zero_approx():return
 var body:PhysicalBone3D=controller.bodies.chest
 var direct:=PhysicsServer3D.body_get_direct_state(body.get_rid())
 if direct==null:return
 var request:Vector3=controller.skeleton.global_basis.orthonormalized()*local_push
 request.y=0.0
 if request.is_zero_approx():return
 request=request.normalized()*local_push.length()*float(choice.gain)
 var impulse:=bounded_push(request,direct.linear_velocity,direct.inverse_mass,float(choice.linear_energy_cap))
 # Deliberate external horizontal presentation bias, NOT bullet momentum.
 PhysicsServer3D.body_apply_central_impulse(body.get_rid(),impulse)
 choice.applied_push=impulse
static func couple(child:PhysicalBone3D,parent:PhysicalBone3D,torque:Vector3)->void:
 # Presentation assist, not passive damping. Bound added angular energy per couple.
 var a:=PhysicsServer3D.body_get_direct_state(child.get_rid())
 var b:=PhysicsServer3D.body_get_direct_state(parent.get_rid())
 if a==null or b==null or torque.is_zero_approx():return
 var ia:Basis=a.inverse_inertia_tensor
 var ib:Basis=b.inverse_inertia_tensor
 var inverse:=Basis(ia.x+ib.x,ia.y+ib.y,ia.z+ib.z)
 torque=bounded_impulse(torque,a.angular_velocity-b.angular_velocity,inverse)
 # Equal/opposite impulses: no external linear or angular impulse from this couple.
 PhysicsServer3D.body_apply_torque_impulse(child.get_rid(),torque)
 PhysicsServer3D.body_apply_torque_impulse(parent.get_rid(),-torque)
static func apply_knee(controller:Node,choice:Dictionary,preferred:bool)->void:
 var side:String=('L' if bool(choice.support_left) else 'R') if preferred else ('R' if bool(choice.support_left) else 'L')
 var shin:PhysicalBone3D=controller.bodies['shin_'+side]
 var thigh:PhysicalBone3D=controller.bodies['thigh_'+side]
 var hinge_axis:Vector3=(shin.global_basis*Basis.from_euler(shin.joint_rotation)).z.normalized()
 var magnitude:float=choice.knee*choice.gain*(float(choice.strength) if preferred else .25/float(choice.strength))
 couple(shin,thigh,-hinge_axis*magnitude)
static func apply_release(controller:Node,choice:Dictionary)->void:
 if choice.is_empty():return
 var strength:float=choice.get('strength',1.0)
 var basis:Basis=controller.skeleton.global_basis.orthonormalized()
 var lean:Vector3=basis.x*float(choice.lean)+basis.z*float(choice.roll)*.6*sqrt(strength)
 if choice.get('staged_support',false) and not choice.push_local.is_zero_approx():
  var desired:Vector3=basis*choice.push_local.normalized();desired.y=0
  # Small relative chest/pelvis rotation coherent with the horizontal tipping bias.
  lean=lean*.35+Vector3.UP.cross(desired)*1.4
 couple(controller.bodies.chest,controller.bodies.pelvis,lean*float(choice.waist)*float(choice.gain)*strength)
 apply_knee(controller,choice,true)
 if not choice.get('staged_support',false):apply_knee(controller,choice,false)
 apply_direction(controller,choice)
