extends "res://scripts/main.gd"
## Opt-in development entry. No save format/default mission-table changes.
func _enter_tree() -> void:
    set_meta("mission_builder",preload("res://scripts/motel_ring/mission_builder.gd"))
    GameState.mission=2
    GameState.auto_start=true
    GameState.daily_mode=false
    set_meta("development_run",true)
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--motel-op="):
            GameState.op=clampi(int(arg.get_slice("=",1)),0,3)
    set_meta("motel_operation",GameState.op)

func _back_to_menu() -> void:
    # Return to the original menu, rather than re-triggering this opt-in auto-start.
    GameState.daily_mode=false
    GameState.auto_start=false
    get_tree().paused=false
    get_tree().change_scene_to_file("res://scenes/main.tscn")
