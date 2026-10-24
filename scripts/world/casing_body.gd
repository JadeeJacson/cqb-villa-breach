extends RigidBody3D
## One-shot raw contact sampling. Avoid contact_monitor's scene-signal bookkeeping
## for 2.6-second cosmetic bodies, including slow frames and scene teardown.
var contact_callback: Callable
var _reported := false
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
    if _reported or state.get_contact_count()==0:return
    _reported = true
    var collider: Object = state.get_contact_collider_object(0)
    if contact_callback.is_valid():contact_callback.call_deferred(collider,self)
