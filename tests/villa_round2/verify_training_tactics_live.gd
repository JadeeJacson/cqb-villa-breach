extends "res://tests/villa_round2/verify_full_mission.gd"
## Real production Player input, posture interpolation, lights and training adapter.
## No fixture actors, state assignment, synthetic success events, or career awards.
func _frames(count: int) -> void:
    for i in count: await get_tree().physics_frame

func _press(action: String, down: bool) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = down
    Input.parse_input_event(event)

func _tap(action: String) -> void:
    _press(action,true)
    await _frames(3)
    _press(action,false)
    await _frames(3)

func _training() -> Node:
    for i in 600:
        var scene := get_tree().current_scene
        if is_instance_valid(scene) and scene.get("player") != null and scene.get("panel") != null:
            return scene
        await get_tree().process_frame
    return null

func _run() -> void:
    var career: Dictionary = GameState.career.duplicate(true)
    var records: Array = GameState.records.duplicate(true)
    var old_crouch: bool = GameState.crouch_toggle
    var old_lean: bool = GameState.lean_toggle
    for toggle in [false,true]:
        GameState.crouch_toggle = toggle
        GameState.lean_toggle = toggle
        check(get_tree().change_scene_to_file("res://scenes/flow/training.tscn") == OK,"real training scene enters; toggle="+str(toggle))
        var scene := await _training()
        check(scene != null,"production training ready")
        if scene == null: break
        check(scene.player is Player and scene.player.get_script().resource_path == "res://scripts/player/player.gd","production Player, never fixture")
        var initial_night: bool = scene.player.night_vision_on
        var initial_light: bool = scene.player.flashlight_on
        scene.start_tactics()
        await _frames(4)
        check(scene.tactics.step == 0 and scene.tactics_active,"idle input cannot skip crouch")
        _press("crouch",true)
        await _frames(30)
        _press("crouch",false)
        check(scene.player.is_crouched() and scene.tactics.step == 1,"actual interpolated crouch completes first lesson")
        _press("lean_left",true)
        await _frames(30)
        _press("lean_left",false)
        check(scene.player.lean_amount() <= -0.75 and scene.tactics.step == 2,"actual left lean completes second lesson")
        _press("lean_right",true)
        await _frames(40)
        _press("lean_right",false)
        check(scene.player.lean_amount() >= 0.75 and scene.tactics.step == 3,"actual right lean completes third lesson")
        await _tap("night_vision")
        check(scene.player.night_vision_on != initial_night and scene.tactics.step == 4,"real night-vision input changes production state")
        await _tap("night_vision")
        check(scene.player.night_vision_on == initial_night and scene.tactics.step == 5,"night vision restored before light lesson")
        await _tap("flashlight")
        check(scene.player.flashlight_on != initial_light and scene.player.flashlight.visible == scene.player.flashlight_on and scene.tactics.step == 6,"real light input changes physical spotlight visibility")
        await _tap("flashlight")
        check(scene.player.flashlight_on == initial_light and scene.player.flashlight.visible == initial_light,"actual spotlight restored to entry state")
        check(scene.tactics.done() and not scene.tactics_active and scene.stage == scene.Stage.INTRO and get_tree().paused,"all seven real lessons finish into safe modal")
        check(GameState.career == career and GameState.records == records,"real tactics never award career/records")
        scene.start_tactics()
        await _frames(2)
        await _tap("ui_cancel")
        var step: int = scene.tactics.step
        await _frames(8)
        check(scene.tactics_active and scene.tactics.step == step and get_tree().paused,"pause freezes real tactics progress")
        scene.resume_practice()
        check(scene.tactics_active and not get_tree().paused,"resume preserves tactics mode")
        scene.briefing()
        check(get_tree().paused and scene.stage == scene.Stage.BRIEFING,"tactics can be skipped safely to briefing")
    GameState.crouch_toggle = old_crouch
    GameState.lean_toggle = old_lean
    for action in ["crouch","lean_left","lean_right","night_vision","flashlight"]:
        _press(action,false)
    get_tree().paused = false
    var scene := get_tree().current_scene
    if is_instance_valid(scene): scene.queue_free()
    await _frames(4)
    check(get_tree().get_nodes_in_group("player").is_empty(),"teardown leaves no fixture or duplicate Player")
    print("[TRAINING-TACTICS-LIVE-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures == 0 else 1)
