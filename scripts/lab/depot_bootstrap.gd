extends SceneTree
## Set the existing depot profile BEFORE autoloads read user://settings.cfg.
## Do not relax production_lab.gd's shared-career refusal guard.
const PROFILE := "VillaBreachDepotResetLab"
func _init() -> void:
    ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name", PROFILE)
    var error := DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
    if error != OK:
        push_error("Cannot create isolated depot profile (error=%d)" % error)
        quit(2)
func _initialize() -> void:
    if OS.get_user_data_dir().get_file() != PROFILE:
        push_error("Depot profile isolation failed")
        quit(2)
        return
    call_deferred("_open_depot")
func _open_depot() -> void:
    var path := "res://scenes/dev/depot_reset_mission.tscn"
    if "--depot-lab" in OS.get_cmdline_user_args():
        path = "res://scenes/dev/depot_reset_production_lab.tscn"
    var error := change_scene_to_file(path)
    if error != OK:
        push_error("Cannot open isolated depot scene (error=%d)" % error)
        quit(2)
