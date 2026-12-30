extends Node3D
## End-to-end walk cycle on a level floor with the real player camera and settings UI.
const GraphicsPanelScript := preload("res://scripts/ui/graphics_panel.gd")
var checks := 0
var failed := 0
var steps := 0
var player: Player

func _ready() -> void:
    _run.call_deferred()

func _check(value: bool, message: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("COMFORT_FAIL ", message)

func _run() -> void:
    var floor_body := StaticBody3D.new()
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(12, 1, 120)
    collision.shape = box
    floor_body.add_child(collision)
    floor_body.position.y = -.5
    add_child(floor_body)
    player = Player.new()
    player.position.y = .1
    add_child(player)
    SoundBus.heard.connect(func(_pos: Vector3, _radius: float, kind: StringName, source: Node) -> void:
        if source == player and kind == SoundBus.FOOTWALK: steps += 1)
    for i in 20: await get_tree().physics_frame
    # Open the two real menus through their own existing "Graphics" entry signals.
    var main := MainMenu.new()
    add_child(main)
    var panel := main.get_node("画质与性能") as GraphicsPanelScript
    _open_graphics(main)
    _check(panel.visible, "main-menu link opens the real graphics panel")
    for i in 3: await get_tree().process_frame
    var button := panel.find_child("WalkCameraBob", true, false) as Button
    _check(button != null, "comfort preference is available before play and from pause via shared panel")
    _check(button != null and button.focus_mode == Control.FOCUS_ALL, "preference is keyboard focusable")
    if button != null:
        _check(button.text.contains("标准"), "new profile keeps original motion")
        button.grab_focus()
        _check(button.has_focus(), "real control can receive keyboard focus")
        var rect := button.get_global_rect()
        var clear := get_viewport().get_visible_rect().encloses(rect)
        for sibling in button.get_parent().get_children():
            if sibling != button and sibling is Control:
                clear = clear and not rect.intersects((sibling as Control).get_global_rect())
        _check(clear, "control is inside the viewport and does not overlap its footer neighbours")
    panel.close_panel()

    Input.action_press("move_forward")
    for i in 45: await get_tree().physics_frame
    var standard := await _measure()
    _check(standard.x > .018 and standard.x < .027, "default preserves authored camera bob range")
    _check(player.is_on_floor(), "real player walks on the floor")
    if button != null:
        button.pressed.emit()
        _check(button.text.contains("关闭"), "one press opts out with immediate label feedback")
    var pause := PauseMenu.new()
    add_child(pause)
    _open_graphics(pause)
    var pause_panel := pause.get_node("画质与性能") as GraphicsPanelScript
    _check(pause_panel.visible, "pause-menu link opens its own graphics panel")
    var pause_bob := pause_panel.find_child("WalkCameraBob", true, false) as Button
    _check(pause_bob != null and pause_bob.text.contains("关闭"), "pause reflects the pre-game choice")
    pause_panel.close_panel()
    var off := await _measure()
    _check(off.x < .00001, "walk camera is steady when preference is off")
    _check(off.y > 3 and absf(off.y - standard.y) < .01, "walk distance unaffected by comfort option")
    _check(off.z > 0 and standard.z > 0, "walking still emits footsteps")
    if button != null:
        var old_id: String = GraphicsSettings.preset_id
        var cfg := ConfigFile.new()
        var cfg_ok := cfg.load(GameState.SETTINGS_PATH) == OK
        _check(cfg_ok and cfg.get_value("video","walk_camera_bob",-1) == 0, "off selection written immediately to existing settings file")
        GameState.set("walk_camera_bob",2)
        GameState.call("_load_settings")
        panel.refresh()
        _check(button.text.contains("关闭"), "reloading saved settings restores off")
        _check(GraphicsSettings.preset_id == old_id, "personal preference does not mark quality custom")
        panel._pick_preset("ultra")
        _check(button.text.contains("关闭"), "quality preset leaves personal motion preference alone")
        var reset := panel.find_child("B:恢复默认".validate_node_name(), true, false) as Button
        if reset != null: reset.pressed.emit()
        _check(reset != null and button.text.contains("关闭") and GraphicsSettings.preset_id == "high", "quality reset is not a motion-preference reset")
        button.pressed.emit()
        _check(button.text.contains("减弱"), "second press chooses reduced")
    var reduced := await _measure()
    _check(absf(reduced.x / standard.x - .5) < .03, "reduced halves actual camera motion")
    _check(absf(reduced.y - off.y) < .01, "reduced does not change walking distance")
    if button != null:
        button.pressed.emit()
        _check(button.text.contains("标准"), "cycle returns to standard")
    Input.action_release("move_forward")
    Input.action_press("crouch")
    for i in 45: await get_tree().physics_frame
    _check(player.rig.position.y < Player.EYE_STAND - .4, "posture still lowers camera")
    Input.action_release("crouch")
    print("[WALK-CAMERA-SAMPLE] peak_m=%.5f/%.5f/%.5f walk_m=%.3f/%.3f/%.3f footsteps=%d/%d/%d" % [standard.x, off.x, reduced.x, standard.y, off.y, reduced.y, int(standard.z), int(off.z), int(reduced.z)])
    print("[WALK-CAMERA] checks=%d failed=%d" % [checks,failed])
    AudioManager.request_quit(mini(failed,1))

func _open_graphics(menu: Node) -> void:
    for control in menu.find_children("*", "Button", true, false):
        var entry := control as Button
        if entry.text == "画质与性能":
            entry.pressed.emit()
            return

func _measure() -> Vector3:
    var before := player.global_position
    var first_step := steps
    var peak := 0.0
    for frame in 90:
        await get_tree().physics_frame
        peak = maxf(peak, absf(player.cam.global_position.y - player.global_position.y - Player.EYE_STAND))
    return Vector3(peak, before.distance_to(player.global_position), steps - first_step)
