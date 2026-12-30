extends Buddy
## Optional scene-owned dynamic-door recovery; all regular commands stay in Buddy.
func _physics_process(delta: float) -> void:
    if has_meta("villa_door_recovery"):
        var traffic: Node=get_meta("villa_door_recovery")
        if is_instance_valid(traffic) and traffic.recover(self,delta):
            # Recovery moves the real body; continue the fixed-step skin so
            # planted turns, feet and upper body never freeze during retreat.
            if not is_dead and not is_downed:
                _update_gun_aim(delta)
            _update_rig(delta)
            return
    super._physics_process(delta)
