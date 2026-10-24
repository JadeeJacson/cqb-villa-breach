extends "res://scripts/ui/hud.gd"
## Depot clock follows simulation time: pausing must not add wall-clock seconds.
var manager: GameManager
func _process(delta: float) -> void:
    super._process(delta)
    if visible and is_instance_valid(manager):
        _timer.text = GameManager.fmt_time(manager.elapsed)
