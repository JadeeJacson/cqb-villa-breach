extends SceneTree
## 运行在独立 SceneTree 主循环中，换景时测试控制器本身不会被删除。
const SCENE := "res://tests/ui/loading_gate_empty.tscn"
var checks := 0
var failed := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, description: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", description)

func frames(n: int) -> void:
    for i in n:
        await process_frame


func key_tap(code: Key) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.pressed = true
    root.push_input(event)
    var up := event.duplicate() as InputEventKey
    up.pressed = false
    root.push_input(up)

func pad_accept() -> void:
    var event := InputEventJoypadButton.new()
    event.button_index = JOY_BUTTON_A
    event.pressed = true
    root.push_input(event)
    var up := event.duplicate() as InputEventJoypadButton
    up.pressed = false
    root.push_input(up)

func modal_navigation(gate: CanvasLayer, state: Node) -> void:
    # Exercise actual GUI dispatch, not a direct call to the new input filter.
    var bar := HBoxContainer.new()
    current_scene.add_child(bar)
    var first := Button.new()
    var second := Button.new()
    first.text = "First"
    second.text = "Second"
    bar.add_child(first)
    bar.add_child(second)
    # The shipped desktop action map does not bind a controller in headless
    # mode. Exercise a player's mapped A button without changing the product.
    var binding := InputEventJoypadButton.new()
    binding.button_index = JOY_BUTTON_A
    var added := not InputMap.action_has_event("ui_accept", binding)
    if added:
        InputMap.action_add_event("ui_accept", binding)
    var activations := [0]
    for button in [first, second]:
        button.pressed.connect(func(): activations[0] += 1)
    await frames(1)
    first.grab_focus()
    key_tap(KEY_ENTER)
    check(activations[0] == 1, "uncovered real button accepts Enter")
    pad_accept()
    check(activations[0] == 2, "uncovered real button accepts joypad A")
    key_tap(KEY_TAB)
    check(root.gui_get_focus_owner() == second, "uncovered Tab moves focus")
    for reduced in [false, true]:
        state.set("ui_reduced_motion", reduced)
        first.grab_focus()
        var start: int = activations[0]
        gate.call("begin", "Preparing")
        gate.call("hold")
        key_tap(KEY_ENTER)
        check(activations[0] == start, "held overlay blocks Enter (reduced=%s)" % reduced)
        start = activations[0]
        pad_accept()
        check(activations[0] == start, "held overlay blocks joypad activation (reduced=%s)" % reduced)
        key_tap(KEY_TAB)
        check(root.gui_get_focus_owner() == first, "Tab cannot walk unseen controls (reduced=%s)" % reduced)
        second.grab_focus() # A newly ready menu can choose its intended initial focus.
        start = activations[0]
        key_tap(KEY_SPACE)
        check(activations[0] == start, "newly focused button cannot activate before reveal (reduced=%s)" % reduced)
        gate.call("finish")
        if not reduced:
            start = activations[0]
            key_tap(KEY_ENTER)
            check(gate.visible and activations[0] == start, "fade still shields the destination")
            await frames(30)
        check(not gate.visible and root.gui_get_focus_owner() == second, "closing preserves destination focus (reduced=%s)" % reduced)
        var revealed: int = activations[0]
        pad_accept()
        key_tap(KEY_ENTER)
        check(activations[0] == revealed + 2, "keyboard and controller work again immediately (reduced=%s)" % reduced)
    state.set("ui_reduced_motion", false)
    if added:
        InputMap.action_erase_event("ui_accept", binding)
    bar.queue_free()
    await frames(1)

func run() -> void:
    var gate := root.get_node("LoadingGate") as CanvasLayer
    check(not gate.visible, "direct startup leaves overlay hidden")
    check(int(gate.call("reload", "无当前场景")) == ERR_UNCONFIGURED, "invalid reload reports original error")
    check(not gate.visible, "rejected reload does not cover the menu")
    var rc: int = gate.call("transition", SCENE, "首次载入")
    check(rc == OK, "first scene accepted")
    check(gate.visible, "transition immediately covers old frame")
    await frames(12)
    check(current_scene != null, "fixture scene became current")
    check(gate.visible, "short transition respects minimum display")
    await frames(78)
    check(not gate.visible, "first scene dismisses in under 1.5 s")

    var before := current_scene.get_instance_id()
    rc = gate.call("reload", "重试")
    check(rc == OK, "reload accepted")
    await frames(90)
    check(current_scene != null and current_scene.get_instance_id() != before, "same-path reload replaced scene instance")
    check(not gate.visible, "reloading same file dismisses within 1.5 s")

    rc = gate.call("transition", SCENE)
    gate.call("hold", "准备中")
    await frames(90)
    check(gate.visible, "slow scene can hold overlay across transition")
    gate.call("finish")
    gate.call("finish")
    await frames(30)
    check(not gate.visible, "repeated finish releases held overlay")
    gate.call("hold")
    gate.call("step", "ignored")
    check(not gate.visible, "hold/step alone never reveal gate")

    gate.call("begin", "第一项")
    gate.call("finish")
    await frames(4)
    gate.call("begin", "第二项")
    await frames(40)
    check(gate.visible, "a new begin cancels previous fade and waits for scene change")
    gate.call("finish")
    await frames(30)
    check(not gate.visible, "manual finish still works")
    check(not gate.is_processing(), "hidden overlay does not poll every frame")

    # Reduced interface motion must still hide scene replacement, respect the
    # short-load minimum and explicit long-load holds; only ornament changes.
    var state := root.get_node("GameState")
    state.set("ui_reduced_motion", true)
    before = current_scene.get_instance_id()
    rc = gate.call("reload", "静态加载")
    check(rc == OK and gate.visible, "reduced reload covers previous scene immediately")
    await frames(12)
    check(gate.visible and current_scene.get_instance_id()!=before, "static gate remains over newly loaded scene during minimum show")
    check(gate.get("_root").modulate.a==1.0 and gate.get("_content").modulate.a==1.0, "static load reveals progress text but never leaks old scene")
    await frames(48)
    check(not gate.visible and not gate.is_processing(), "automatic static gate closes cleanly after minimum display")

    gate.call("transition", SCENE, "静态长加载")
    gate.call("hold")
    await frames(90)
    check(gate.visible, "static gate respects long build hold")
    gate.call("step", "静态进度")
    check(gate.get("_status").text=="静态进度", "status updates without animation")
    gate.call("finish")
    check(not gate.visible and not gate.is_processing(), "static explicit finish hides without remaining tween")

    state.set("ui_reduced_motion", false)
    gate.call("begin", "动态切换")
    await frames(10)
    state.set("ui_reduced_motion", true)
    check(gate.visible and gate.get("_root").modulate.a==1.0 and gate.get("_content").modulate.a==1.0, "changing preference mid-load settles decoration without dismissing the gate")
    state.set("ui_reduced_motion", false)
    gate.call("finish")
    await frames(3)
    state.set("ui_reduced_motion", true)
    check(not gate.visible and not gate.is_processing(), "changing preference during completion settles and releases the overlay")
    state.set("ui_reduced_motion", false)
    await modal_navigation(gate, state)
    print("[LOADING-GATE] checks=%d failed=%d" % [checks, failed])
    quit(int(failed > 0))
