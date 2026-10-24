extends Node
## Actual child process handshake for Launcher; never touches gameplay/career.
func _ready() -> void:
    var output := ""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--handshake="): output = arg.trim_prefix("--handshake=")
    if output.is_empty():
        get_tree().quit(2)
        return
    var file := FileAccess.open(output, FileAccess.WRITE)
    if file == null:
        get_tree().quit(2)
        return
    file.store_string(JSON.stringify({"ar":OS.get_environment("CQB_AR_FPS"), "cs01_present":OS.has_environment("CQB_CS01_FPS"), "pid":OS.get_process_id()}))
    file.close()
    AudioManager.request_quit()
