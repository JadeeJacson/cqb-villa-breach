extends "res://scripts/lab/depot_bootstrap.gd"
## Replaces only the final scene open, not bootstrap/autoload ordering or save loading.
func _open_depot() -> void:
    var state := root.get_node("GameState")
    var passed: bool = OS.get_user_data_dir().get_file() == PROFILE and int(state.mission) == 1
    print("[DEPOT-PROFILE] user_dir=", OS.get_user_data_dir().get_file(), " autoload_mission=", state.mission, " passed=", passed)
    if not passed:
        push_error("depot bootstrap read wrong profile")
    root.get_node("AudioManager").request_quit(0 if passed else 1)
