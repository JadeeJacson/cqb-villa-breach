extends "res://tests/character_wardrobe/deform_probe.gd"
func create_actor() -> Node3D:return preload("res://scripts/characters/hold/hold_study.gd").new()
func finish() -> void:
    print("HOLD_DEFORM_DONE checks=%d failures=%d"%[checks,failures])
    get_tree().quit(0 if failures==0 else 1)
