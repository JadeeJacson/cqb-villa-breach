extends "res://scripts/ai/villa_mission_buddy.gd"
## The generic FOLLOW offset may project off a narrow stair onto the floor below.
## Rejoin the player's real position until both bodies are on the same landing;
## retain the original command/combat behavior and RVO/body motor elsewhere.
func _tick_behavior(delta: float) -> void:
    if order == Order.FOLLOW and is_instance_valid(_player) and not _player.is_dead \
            and absf(global_position.y - _player.global_position.y) > .65:
        _nav.target_position = _player.global_position
        _move_nav(FOLLOW_SPEED, delta)
        return
    super._tick_behavior(delta)
