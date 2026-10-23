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
func click(control: Control) -> void:
    var point := control.get_global_rect().get_center()
    var motion := InputEventMouseMotion.new()
    motion.position = point
    get_viewport().push_input(motion)
    var down := InputEventMouseButton.new()
    down.position = point
    down.global_position = point
    down.button_mask = MOUSE_BUTTON_MASK_LEFT
    down.button_index = MOUSE_BUTTON_LEFT
    down.pressed = true
    get_viewport().push_input(down)
    await get_tree().process_frame
    var up := InputEventMouseButton.new()
    up.position = point
    up.global_position = point
    up.button_index = MOUSE_BUTTON_LEFT
    up.pressed = false
    get_viewport().push_input(up)
    await get_tree().process_frame
func run() -> void:
    get_viewport().size = Vector2i(1280, 720)
    var scene := load("res://scenes/labs/replay_core_lab.tscn") as PackedScene
    check(scene != null, "actual lab scene loads")
    if scene == null:
        finish()
        return
    var lab: Node3D = scene.instantiate()
    lab.storage_dir = OS.get_environment("CQB_REPLAY_QA").path_join("lab-saves")
    add_child(lab)
    lab.set_process(false)
    await get_tree().process_frame
    await get_tree().process_frame
    await get_tree().process_frame
    check(lab.ready_ok, "actual lab builds and loads tape")
    check(lab.puppets.size() == 6, "six visual puppets")
    check(lab.timeline.value == 4.0 and lab.timeline.max_value == 12.0, "visible eight-second timeline")
    check(lab.play_button.text == "PLAY" and not lab.player.playing, "initial paused state")
    await click(lab.play_button)
    check(lab.player.playing and lab.play_button.text == "PAUSE", "GUI mouse dispatch reaches play button")
    lab._process(0.1)
    check(absf(lab.timeline.value - 4.1) < 0.000001, "process advances timeline")
    await click(lab.play_button)
    check(not lab.player.playing and lab.play_button.text == "PLAY", "GUI mouse dispatch reaches pause button")
    lab.timeline.value = 7.5
    check(not lab.player.playing and lab.transient_count == 0, "slider scrub pauses and suppresses transients")
    check(absf(lab.timeline.value - 7.5) < 0.000001, "slider lands requested time")
    lab.speed_menu.select(4)
    lab.speed_menu.item_selected.emit(4)
    check(lab.player.speed == 4.0, "speed control signal")
    lab.play_button.pressed.emit()
    lab._process(0.1)
    check(absf(lab.timeline.value - 7.9) < 0.000001, "speed affects real lab playback")
    lab.restart_button.pressed.emit()
    check(lab.timeline.value == 4.0 and not lab.player.playing, "restart returns to visible start")
    lab.next_button.pressed.emit()
    check(absf(lab.timeline.value - 4.033333) < 0.000001, "step next exact recorded sample")
    lab.previous_button.pressed.emit()
    check(lab.timeline.value == 4.0, "step previous returns exact sample")
    lab.previous_button.pressed.emit()
    check(lab.timeline.value == 4.0, "step previous cannot show hidden anchor")
    lab.timeline.value = 12.0
    lab.next_button.pressed.emit()
    check(lab.timeline.value == 12.0, "step next bounded at end")
    lab.play_button.pressed.emit()
    check(lab.timeline.value == 4.0 and lab.player.playing, "play at end restarts visible replay")
    lab.restart_button.pressed.emit()
    lab.save_button.pressed.emit()
    var path: String = lab.storage_dir.path_join("lab.vbreplay")
    check(FileAccess.file_exists(path) and lab.status_label.text.begins_with("Saved"), "save button writes actual replay")
    lab.timeline.value = 9.0
    lab.load_button.pressed.emit()
    check(lab.timeline.value == 4.0 and lab.player.speed == 1.0 and lab.speed_menu.selected == 2, "load resets timeline and speed")
    var file := FileAccess.open(path, FileAccess.WRITE)
    file.store_buffer(PackedByteArray([1, 2, 3]))
    file.close()
    lab.timeline.value = 7.0
    lab.load_button.pressed.emit()
    check(lab.status_label.text.begins_with("Load refused") and lab.timeline.value == 7.0, "bad load leaves current replay usable")
    lab.save_button.pressed.emit()
    check(lab.status_label.text.begins_with("Saved"), "valid save replaces corrupted artifact atomically")
    var foreign: Dictionary = lab.tape.duplicate(true)
    foreign["metadata"]["map"] = "production-map"
    check(lab.store.save_tape(path, foreign), "valid foreign-schema test recording saved")
    lab.load_button.pressed.emit()
    check(lab.status_label.text.begins_with("Load refused") and lab.timeline.value == 7.0, "lab refuses unrelated adapter payloads without replacing current tape")
    lab.save_button.pressed.emit()
    var valid_bytes := FileAccess.get_file_as_bytes(path)
    var staging := FileAccess.open(path + ".tmp", FileAccess.WRITE)
    staging.store_buffer(valid_bytes)
    staging.close()
    file = FileAccess.open(path, FileAccess.WRITE)
    file.store_buffer(PackedByteArray([1, 2, 3]))
    file.close()
    lab.recover_button.pressed.emit()
    check(lab.status_label.text.begins_with("Recovered interrupted save"), "recovery control promotes validated staging")
    check(lab.timeline.value == 4.0 and lab.player.speed == 1.0, "recovery loads tape and resets playback")
    check(FileAccess.get_file_as_bytes(path + ".corrupt") == PackedByteArray([1, 2, 3]), "recovery preserves original corrupt bytes")
    check(not FileAccess.file_exists(path + ".tmp"), "recovery consumes staging only after promotion")
    lab.recover_button.pressed.emit()
    check(lab.status_label.text.begins_with("Recovery refused") and lab.ready_ok, "repeated recovery refuses without damaging loaded replay")
    lab.load_button.pressed.emit()
    # Longest runtime status text at the supported minimum viewport.
    var original_size: Vector2i = get_viewport().size
    get_viewport().size = Vector2i(960, 640)
    lab.timeline.value = 10.0
    await get_tree().process_frame
    await get_tree().process_frame
    var buttons: Array = [lab.play_button, lab.restart_button, lab.previous_button, lab.next_button, lab.speed_menu, lab.save_button, lab.load_button, lab.recover_button]
    for i in range(buttons.size()):
        var control: Control = buttons[i]
        var rect := control.get_global_rect()
        check(rect.position.x >= 0 and rect.end.x <= 960 and rect.position.y >= 0 and rect.end.y <= 640, "controls stay inside minimum viewport")
        if i > 0:
            check(not rect.intersects(buttons[i - 1].get_global_rect()), "adjacent controls do not overlap")
    check(lab.status_label.get_global_rect().end.x <= 960, "status container remains onscreen")
    check(lab.time_label.get_minimum_size().x <= lab.time_label.size.x, "timeline worst runtime label fits")
    if not OS.get_environment("CQB_REPLAY_CAPTURE").is_empty():
        await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        check(not image.is_empty(), "native viewport rendered")
        check(image.save_png(OS.get_environment("CQB_REPLAY_CAPTURE")) == OK, "native screenshot saved")
    get_viewport().size = original_size
    lab.free()
    finish()
func finish() -> void:
    print("REPLAY-LAB checks=", checks, " failed=", failed)
    get_tree().quit(1 if failed else 0)
