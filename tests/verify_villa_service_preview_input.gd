extends Node
## Real viewport input dispatch to the production isolated preview and Player.
## No physical keyboard/manual-play, mission, audio-output or FPS certification.
const Preview = preload("res://scripts/dev/villa_service_slice.gd")
var checks := 0
var failures := 0
func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)
func _key(code: int) -> void:
    for pressed in [true, false]:
        var event := InputEventKey.new()
        event.keycode = code
        event.physical_keycode = code
        event.pressed = pressed
        get_viewport().push_input(event)
        await get_tree().process_frame
func _shadows(sample: Dictionary) -> int:
    var total := 0
    for light in sample.lights:
        if light.shadow_enabled:
            total += 1
    return total
func _practicals_hidden(sample: Dictionary) -> bool:
    for light in sample.lights:
        if light.get_meta("art_light_group") == "practical" and light.visible:
            return false
    return true
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var preview := Preview.new()
    add_child(preview)
    var deadline := Time.get_ticks_msec() + 20000
    while not preview.ready_for_input and Time.get_ticks_msec() < deadline:
        await get_tree().process_frame
    _ok(preview.ready_for_input, "actual service preview builds and bakes before input")
    if not preview.ready_for_input:
        get_tree().quit(1)
        return
    preview.actor.set_physics_process(false)
    preview.actor.set_process(false)
    _ok(not preview.low and _shadows(preview.sample) == 15, "preview starts Balanced with fifteen individually audited/authored shadow lights")
    await _key(KEY_F7)
    _ok(preview.low and _shadows(preview.sample) == 15, "viewport F7 reaches preview and retains Low occlusion")
    _ok("quality (Low)" in preview.status.text, "F7 updates actual status label")
    await _key(KEY_F7)
    _ok(not preview.low and _shadows(preview.sample) == 15, "viewport F7 returns Balanced without losing guards")
    await _key(KEY_F6)
    _ok(not preview.practicals and _practicals_hidden(preview.sample), "viewport F6 hides actual practical lights")
    _ok(not preview.sample.materials.shared.VL_Practical.emission_enabled, "F6 also disables actual emitter material")
    await _key(KEY_F7)
    _ok(preview.low and _practicals_hidden(preview.sample), "F7 does not secretly turn practicals back on")
    await _key(KEY_F6)
    _ok(preview.practicals and preview.sample.materials.shared.VL_Practical.emission_enabled, "F6 restores lights and emitter")
    var action_event: InputEventKey = InputMap.action_get_events("flashlight")[0]
    var original_key: int = action_event.physical_keycode
    _ok(("flashlight: " + OS.get_keycode_string(original_key)) in preview.status.text, "flashlight hint matches actual InputMap rather than hardcoded L")
    var was_on: bool = preview.actor.flashlight_on
    await _key(original_key)
    _ok(preview.actor.flashlight_on != was_on and preview.actor.flashlight.visible == preview.actor.flashlight_on,
        "bound viewport key toggles actual production Player flashlight")
    await _key(original_key)
    _ok(preview.actor.flashlight_on == was_on, "second bound key restores actual flashlight")
    # In-memory only: do not write user settings or change production input defaults.
    var original_bindings: Dictionary = GameState.keybinds.duplicate(true)
    GameState.rebind("flashlight", KEY_L, false)
    preview._status()
    _ok("flashlight: L" in preview.status.text, "hint follows in-memory user remap")
    await _key(KEY_L)
    _ok(preview.actor.flashlight_on != was_on, "remapped key reaches real Player without actor modification")
    GameState.rebind("flashlight", original_key, false)
    GameState.keybinds = original_bindings
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    preview.queue_free()
    AudioManager.stop_all()
    await get_tree().process_frame
    await get_tree().process_frame
    # stop_all() requests teardown; two unthrottled headless frames can finish
    # before the audio mix thread releases WAV playbacks. Allow real time to drain.
    # QA fixture only: no production AudioManager edits or audio-output acceptance.
    await get_tree().create_timer(.2).timeout
    print("[SERVICE-PREVIEW-INPUT] checks=%d failed=%d" % [checks, failures])
    get_tree().quit(failures)
