extends Node
## Real training_flow adapter, explicit fixture actors/GameState/EventBus/Ui.
## Certifies route/observation wiring, NOT real Player mechanics or 27 production checks.
const Flow = preload("res://scripts/flow/training_flow.gd")
const Tactics = preload("res://scripts/flow/training_tactics.gd")
var checks := 0
var failed := 0
func check(value: bool,label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] ",label)
func _ready() -> void:
    run.call_deferred()
func run() -> void:
    var career := GameState.career.duplicate(true)
    var training := Flow.new()
    get_tree().root.add_child(training)
    training.set_process(false)
    check(training.stage == Flow.Stage.INTRO and get_tree().paused,"intro remains paused")
    var entry: Button
    for button in training.actions.get_children():
        if button.text.begins_with("战术练习"):entry = button
    check(entry != null,"tactics entry in actual intro UI")
    if entry != null:entry.pressed.emit()
    check(training.title.text == "战术练习 / 可单独选择" and training.actions.get_child_count() == 4,"actual entry routes to explicit tactics/throw choice")
    training.actions.get_child(0).pressed.emit()
    check(training.tactics_active and not get_tree().paused,"actual choice button enters stance lesson")
    training.start_practice(true)
    check(training.step == 0 and not training.tactics_active,"original six-step guide unchanged")
    training.start_tactics()
    check(training.tactics_active and training.step == -1 and not get_tree().paused,"optional tactics route starts practice")
    check(training.prompt.text.contains("Custom-crouch"),"uses remapped binding in actual prompt")
    check(training.tactics.step == Tactics.Step.CROUCH,"no completion without observed crouch")
    training.player.lean = -1
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.CROUCH,"future stance cannot skip current task")
    training.player.crouched = true
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.LEAN_LEFT,"adapter reads actual crouch method")
    var cancel := InputEventAction.new()
    cancel.action = "ui_cancel"
    cancel.pressed = true
    training._unhandled_input(cancel)
    check(training.stage == Flow.Stage.PAUSED and get_tree().paused,"tactics uses existing pause flow")
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.LEAN_LEFT,"paused frame cannot progress")
    training.resume_practice()
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.LEAN_RIGHT,"resume preserves lesson progress")
    training.player.lean = 1
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.NIGHT_CHANGE,"adapter reads actual lean method")
    training.player.night_vision_on = true
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.NIGHT_RESTORE,"adapter reads night state")
    training.player.night_vision_on = false
    training._process(0.0)
    training.player.flashlight_on = false
    training._process(0.0)
    check(training.tactics.step == Tactics.Step.LIGHT_RESTORE,"adapter reads actual light state")
    training.player.flashlight_on = true
    training._process(0.0)
    check(training.tactics.done() and not training.tactics_active,"all seven actual-state observations complete")
    check(get_tree().paused and training.title.text == "战术姿态练习完成","complete opens separate handoff, not fake mission win")
    check(not training.player.night_vision_on and training.player.flashlight_on,"entry light and night state restored by user observations")
    check(GameState.career == career,"tactics cannot alter career")
    training.start_practice(true)
    check(training.step == 0 and not training.tactics_active,"can continue original guide")
    training.start_tactics()
    training.briefing()
    training._process(0.0)
    check(training.stage == Flow.Stage.BRIEFING,"skip retains existing briefing")
    training.start_tactics()
    training.hostage.state = Hostage.State.DEAD
    training._process(0.0)
    check(training.stage == Flow.Stage.PAUSED and training._failure,"existing hostage failure still closes training")
    check(not training.tactics.done(),"failure cannot award lesson completion")
    check(GameState.career == career,"failure still preserves career")
    get_tree().paused = false
    training.free()
    await get_tree().process_frame
    print("TRAINING-TACTICS-ADAPTER checks=",checks," failed=",failed)
    get_tree().quit(1 if failed else 0)
