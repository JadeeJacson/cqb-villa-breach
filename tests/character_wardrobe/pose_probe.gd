extends "res://tests/character_v2_probe.gd"
const WardrobeActor = preload("res://scripts/characters/wardrobe/character_wardrobe_study.gd")
func create_actor() -> Node3D:
    return WardrobeActor.new()
func finish() -> void:
    print("CHARACTER_WARDROBE_POSE_DONE checks=%d failures=%d" % [checks, failures])
    get_tree().quit(0 if failures == 0 else 1)
