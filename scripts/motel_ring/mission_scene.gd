extends "res://scripts/main.gd"
## Opt-in development entry. No save format/default mission-table changes.
func _enter_tree() -> void:
    set_meta("mission_builder",preload("res://scripts/motel_ring/mission_builder.gd"))
    GameState.mission=2
    GameState.auto_start=true
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--motel-op="):
            GameState.op=clampi(int(arg.get_slice("=",1)),0,3)
