extends Enemy
## Optional furnished-world traffic intent. No damage/perception/ROE override.
func _physics_process(delta: float) -> void:
    if has_meta("villa_door_recovery"):
        var traffic: Node=get_meta("villa_door_recovery")
        if is_instance_valid(traffic) and traffic.recover(self,delta):return
    super._physics_process(delta)
