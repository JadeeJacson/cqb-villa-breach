extends Node
var checks := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)
func _ready() -> void:
    call_deferred("run")
func key(code: Key, ctrl: bool = false, echo: bool = false) -> void:
    var down := InputEventKey.new()
    down.keycode = code
    down.physical_keycode = code
    down.pressed = true
    down.ctrl_pressed = ctrl
    down.echo = echo
    get_viewport().push_input(down)
    if not echo:
        var up := InputEventKey.new()
        up.keycode = code
        up.physical_keycode = code
        up.ctrl_pressed = ctrl
        get_viewport().push_input(up)
    await get_tree().process_frame
func run() -> void:
    get_viewport().size = Vector2i(1280, 720)
    var scene := load("res://scenes/labs/replay_core_lab.tscn") as PackedScene
    var lab: Node3D = scene.instantiate()
    lab.storage_dir = OS.get_environment("CQB_REPLAY_QA").path_join("shortcut-saves")
    add_child(lab)
    lab.set_process(false)
    await get_tree().process_frame
    await get_tree().process_frame
    check(lab.ready_ok, "shortcut fixture ready")
    lab.save_button.grab_focus()
    lab.status_label.text = "keyboard focus sentinel"
    await key(KEY_SPACE)
    check(lab.player.playing, "Space toggles play with Save focused")
    check(lab.status_label.text == "keyboard focus sentinel", "Space does not accidentally activate focused Save")
    await key(KEY_SPACE)
    check(not lab.player.playing, "Space pauses with Save focused")
    await key(KEY_RIGHT)
    check(absf(lab.timeline.value - 4.033333) < 0.000001, "Right steps actual sample independent of focus")
    await key(KEY_LEFT)
    check(lab.timeline.value == 4.0, "Left steps back to visible start")
    lab.timeline.value = 9.0
    await key(KEY_HOME)
    check(lab.timeline.value == 4.0 and not lab.player.playing, "Home restarts")
    var before: float = lab.timeline.value
    await key(KEY_RIGHT, false, true)
    check(lab.timeline.value == before, "key echo cannot double-step")
    await key(KEY_S, true)
    var path: String = lab.storage_dir.path_join("lab.vbreplay")
    check(FileAccess.file_exists(path) and lab.status_label.text.begins_with("Saved"), "Ctrl+S saves actual replay")
    lab.timeline.value = 8.0
    await key(KEY_O, true)
    check(lab.timeline.value == 4.0 and lab.status_label.text.begins_with("Loaded"), "Ctrl+O loads actual replay")
    lab.free()
    print("REPLAY-SHORTCUTS checks=", checks, " failed=", failed)
    get_tree().quit(1 if failed else 0)
