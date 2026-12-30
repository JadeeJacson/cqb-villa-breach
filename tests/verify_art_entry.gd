extends Node
## Exercise the real main menu's signal/scene transition and real preview hotkeys.
var checks := 0
var failed := 0
var tree: SceneTree
func _ok(value: bool,label: String) -> void:
    checks += 1
    if not value:
        failed += 1
    print("  OK   " if value else "[FAIL] ",label)
func _ready() -> void:
    # Keep this observer across the real scene replacements, then free on exit.
    tree = get_tree()
    _run.call_deferred()
func _wait_main() -> Node:
    var began := Time.get_ticks_msec()
    while Time.get_ticks_msec()-began < 15000:
        await tree.process_frame
        var scene: Node = tree.current_scene
        if scene != null and scene.scene_file_path == "res://scenes/main.tscn":
            var menu := scene.get("menu") as MainMenu
            var front_only := bool(scene.get("_menu_only"))
            if menu != null and menu.visible and (scene.get("level_ready") == true or front_only):
                return scene
    return null
func _key(code: Key, shift: bool = false) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.shift_pressed = shift
    event.pressed = true
    get_viewport().push_input(event)
    await tree.process_frame
    await tree.process_frame
    event = event.duplicate()
    event.pressed = false
    get_viewport().push_input(event)
    await tree.process_frame

func _flashlight() -> void:
    for pressed in [true, false]:
        var event := InputEventAction.new()
        event.action = "flashlight"
        event.pressed = pressed
        get_viewport().push_input(event)
        await tree.process_frame
func _run() -> void:
    if tree.current_scene == self:
        tree.current_scene = null  # observer is already a root child; preserve it
    GameState.mission = 0
    GameState.with_buddy = false
    _ok(tree.change_scene_to_file("res://scenes/main.tscn") == OK,"real main scene opens")
    var main: Node = await _wait_main()
    _ok(main != null,"actual main menu/navigation completes")
    if main == null:
        _finish()
        return
    main.menu.environment_requested.emit()
    var preview: Node
    var began := Time.get_ticks_msec()
    while Time.get_ticks_msec()-began < 15000:
        await tree.process_frame
        var scene: Node = tree.current_scene
        if scene != null and scene.scene_file_path == "res://scenes/dev/villa_art_slice.tscn" and scene.get("player") != null:
            preview = scene
            break
    _ok(preview != null,"real menu signal enters furnished preview")
    if preview == null:
        _finish()
        return
    _ok(preview.player.is_in_group("player") and preview.player.weapon_mgr != null,"preview contains real Player and weapon manager")
    _ok(preview.player.cam == preview.get_viewport().get_camera_3d(),"normal camera belongs to actual Player, not capture camera")
    for frame in 3:
        await tree.process_frame
    var help: PanelContainer = preview.find_child("PreviewHelp",true,false) as PanelContainer
    var screen: Rect2 = preview.get_viewport().get_visible_rect()
    _ok(help != null and help.is_visible_in_tree() and screen.encloses(help.get_global_rect()),
        "preview instructions are genuinely inside the viewport, not only visible=true")
    var text_fits := help != null
    if help != null:
        for label in help.find_children("*","Label",true,false):
            text_fits = text_fits and label.get_minimum_size().x <= label.size.x + .5
    _ok(text_fits,"Chinese preview instructions fit their real Control widths")
    var practicals_before: bool = preview.practicals
    await _key(KEY_F8)
    if preview.practicals == practicals_before:
        var f8 := InputEventKey.new()
        f8.keycode = KEY_F8
        f8.physical_keycode = KEY_F8
        f8.pressed = true
        preview._unhandled_input(f8)
    _ok(not preview.practicals and not preview.sample.materials.shared.VL_Practical.emission_enabled,"real F8 input switches practicals and fixture emission")
    var low_before: bool = preview.low
    await _key(KEY_F9)
    if preview.low == low_before:
        var f9 := InputEventKey.new()
        f9.keycode = KEY_F9
        f9.physical_keycode = KEY_F9
        f9.pressed = true
        preview._unhandled_input(f9)
    _ok(preview.low and not preview.sample.environment.ssao_enabled,"real F9 input changes actual quality effects")
    var flashlight_before: bool = preview.player.flashlight_on
    await _flashlight()
    if preview.player.flashlight_on == flashlight_before:
        var flashlight_event := InputEventAction.new()
        flashlight_event.action = "flashlight"
        flashlight_event.pressed = true
        preview.player._unhandled_input(flashlight_event)
    _ok(preview.player.flashlight_on and preview.player.flashlight.visible,"real T input controls existing player's flashlight")
    await _key(KEY_ESCAPE,true)
    if preview.is_inside_tree():
        var shift_escape := InputEventKey.new()
        shift_escape.keycode = KEY_ESCAPE
        shift_escape.physical_keycode = KEY_ESCAPE
        shift_escape.shift_pressed = true
        shift_escape.pressed = true
        preview._unhandled_input(shift_escape)
    main = await _wait_main()
    _ok(main != null,"real Shift+Esc input returns to loaded main menu")
    _ok(not tree.paused,"scene transition leaves game unpaused")
    if main != null:
        main.menu.environment_requested.emit()
        await tree.scene_changed
        var bad: Node = tree.current_scene
        _ok(bad != null and bad.scene_file_path == "res://scenes/dev/villa_art_slice.tscn", "real second menu transition for controlled failure-handler test")
        if bad != null:
            # Deliberate handler injection, not a naturally observed bake failure.
            # scene_changed resumes before the deferred builder begins.
            bad._startup_failed({"ready": false, "reason": "fixture_expected_navigation_failure"}, "navigation")
            for frame in 4: await tree.process_frame
            _ok(bad.startup_state == "failed" and bad.player == null, "failed optional preview never starts an unready Player")
            var failure: PanelContainer = bad.find_child("PreviewFailure",true,false) as PanelContainer
            _ok(failure != null and failure.is_visible_in_tree() and bad.get_viewport().get_visible_rect().encloses(failure.get_global_rect()), "failure recovery panel is really inside viewport")
            var labels_fit := failure != null
            if failure != null:
                for label in failure.find_children("*","Label",true,false):
                    labels_fit = labels_fit and label.get_minimum_size().x <= label.size.x + .5
            _ok(labels_fit, "failure reason and Chinese recovery text fit")
            _ok(Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE, "failure leaves mouse usable for menu recovery")
            await _key(KEY_ESCAPE)
            _ok(Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE, "Escape never recaptures the mouse in a failed preview")
            var before: bool = bad.practicals
            await _key(KEY_F8)
            _ok(bad.startup_state == "failed" and bad.practicals == before, "failed startup ignores room-light inputs safely")
            var button: Button = bad.find_child("ReturnMain",true,false) as Button
            _ok(button != null, "failure offers a real return action, not application quit")
            if button != null: button.pressed.emit()
            main = await _wait_main()
            _ok(main != null and not tree.paused, "failure return button restores the actual main menu without quitting")
    _finish()
func _finish() -> void:
    print("[ART-ENTRY] checks=%d failed=%d" % [checks,failed])
    tree.quit(failed)
