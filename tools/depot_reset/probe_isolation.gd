extends SceneTree
## Run only in a disposable minimal project configured by production_fixture.configure.
## This tests Godot's directory setting; it does not instantiate production actors.
func _initialize() -> void:
    var actual := OS.get_user_data_dir().get_file()
    print("ISOLATION_PROBE actual=",actual)
    if actual!="VillaBreachDepotResetLab":
        push_error("user directory mismatch")
        quit(2)
        return
    var file := FileAccess.open("user://isolation-probe.txt",FileAccess.WRITE)
    if file==null:
        quit(3)
        return
    file.store_string("isolated probe only")
    file.close()
    print("ISOLATION_PROBE_OK")
    quit(0)
