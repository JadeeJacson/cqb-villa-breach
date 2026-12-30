extends RefCounted
## Finite contact patch rolling/spin resistance against static world geometry.
## No airborne drag, no target pose and no positional/velocity correction.
static func impulse(omega:Vector3,inverse_inertia:Basis,normal_impulse:float,length_m:float)->Vector3:
    if not omega.is_finite() or not inverse_inertia.is_finite():return Vector3.ZERO
    if not is_finite(normal_impulse) or not is_finite(length_m) or normal_impulse<=0.0 or length_m<=0.0:return Vector3.ZERO
    var speed:=omega.length()
    if speed<.000001:return Vector3.ZERO
    var axis:=omega/speed
    var effective_inverse:=axis.dot(inverse_inertia*axis)
    if effective_inverse<=.000001:return Vector3.ZERO
    return -axis*minf(length_m*normal_impulse,.75*speed/effective_inverse)
static func apply(body:PhysicsBody3D,length_m:float)->float:
    var state:=PhysicsServer3D.body_get_direct_state(body.get_rid())
    if state==null:return 0.0
    var normal_impulse:=0.0
    for i in state.get_contact_count():
        var other:=state.get_contact_collider(i)
        if not other.is_valid() or PhysicsServer3D.body_get_mode(other)!=PhysicsServer3D.BODY_MODE_STATIC:continue
        normal_impulse+=absf(state.get_contact_impulse(i).dot(state.get_contact_local_normal(i).normalized()))
    var torque:=impulse(state.angular_velocity,state.inverse_inertia_tensor,normal_impulse,length_m)
    if torque.is_zero_approx():return 0.0
    PhysicsServer3D.body_apply_torque_impulse(body.get_rid(),torque)
    return torque.length()
