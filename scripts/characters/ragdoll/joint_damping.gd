extends RefCounted
## Passive viscous couple: equal/opposite angular impulses, no target pose.
## The discrete effective-inertia cap prevents a large timestep from adding energy.
static func impulse(relative_omega:Vector3,inverse_a:Basis,inverse_b:Basis,coefficient:float,dt:float)->Vector3:
    if not relative_omega.is_finite() or not inverse_a.is_finite() or not inverse_b.is_finite():return Vector3.ZERO
    if not is_finite(coefficient) or not is_finite(dt) or coefficient<=0.0 or dt<=0.0:return Vector3.ZERO
    var speed:=relative_omega.length()
    if speed<0.000001:return Vector3.ZERO
    var axis:=relative_omega/speed
    var effective_inverse:=axis.dot(inverse_a*axis+inverse_b*axis)
    if effective_inverse<=0.000001:return Vector3.ZERO
    var magnitude:=minf(coefficient*speed*dt,0.75*speed/effective_inverse)
    return -axis*magnitude

static func apply_pair(child:PhysicsBody3D,parent:PhysicsBody3D,coefficient:float,dt:float)->void:
    var a:=PhysicsServer3D.body_get_direct_state(child.get_rid())
    var b:=PhysicsServer3D.body_get_direct_state(parent.get_rid())
    if a==null or b==null:return
    var couple:=impulse(a.angular_velocity-b.angular_velocity,a.inverse_inertia_tensor,b.inverse_inertia_tensor,coefficient,dt)
    if couple.is_zero_approx():return
    PhysicsServer3D.body_apply_torque_impulse(child.get_rid(),couple)
    PhysicsServer3D.body_apply_torque_impulse(parent.get_rid(),-couple)
