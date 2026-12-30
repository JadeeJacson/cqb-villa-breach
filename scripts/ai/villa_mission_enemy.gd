extends Enemy
## Optional furnished-world traffic intent. No damage/perception/ROE override.
func _ready() -> void:
    super._ready()
    # Same furnished stair/corner path frame already used by production Buddy.
    # Enemy's legacy .7m early skip cut across B1 rails and narrow door corners.
    _nav.path_height_offset=NavigationServer3D.map_get_cell_height(get_world_3d().navigation_map)*1.5
    _nav.path_desired_distance=.2

func _physics_process(delta: float) -> void:
    if has_meta("villa_door_recovery"):
        var traffic: Node=get_meta("villa_door_recovery")
        if is_instance_valid(traffic) and traffic.recover(self,delta):
            # Recovery moves the real body; continue the fixed-step skin so
            # planted turns, feet and upper body never freeze during retreat.
            if not is_dead:
                _update_gun_aim(delta)
            _update_rig(delta)
            return
    super._physics_process(delta)
