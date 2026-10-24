extends "res://scripts/motel_ring/preview.gd"
## Shared furnished world, without preview capsule, camera, HUD or input.
func _ready() -> void:
    set_physics_process(false)
    set_process_unhandled_input(false)
    build_world(false)
