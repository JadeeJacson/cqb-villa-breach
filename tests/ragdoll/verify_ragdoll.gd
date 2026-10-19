extends Node
func _ready() -> void:
    var implemented := ResourceLoader.exists("res://scripts/characters/ragdoll/character_ragdoll.gd")
    print("RAGDOLL_BASELINE module exists: ", implemented)
    print("RAGDOLL_BASELINE_DONE checks=1 failures=", 0 if implemented else 1)
    get_tree().quit(0 if implemented else 1)
