extends "res://tests/villa_round2/verify_training_layout.gd"
const Brief=preload("res://scripts/flow/training_briefing.gd")
const Rows=preload("res://scripts/world/scenarios.gd")
func _run() -> void:
    var old := [GameState.mission,GameState.op,GameState.difficulty,GameState.level_variant,GameState.pending_seed]
    var bindings: Dictionary=GameState.keybinds.duplicate(true)
    var interact_events := InputMap.action_get_events("interact")
    GameState.rebind("interact",KEY_J,false)
    var career: Dictionary=GameState.career.duplicate(true)
    var records: Array=GameState.records.duplicate(true)
    check(get_tree().change_scene_to_file("res://scenes/flow/training.tscn")==OK,"actual training for selected-objective briefings")
    var scene: Node
    for i in 600:
        await get_tree().process_frame
        scene=get_tree().current_scene
        if is_instance_valid(scene) and scene.get("panel")!=null:break
    check(is_instance_valid(scene) and scene.get("panel")!=null,"real training UI ready")
    if not is_instance_valid(scene) or scene.get("panel")==null:AudioManager.request_quit(1);return
    for mission in 4:
        for op in 4:
            GameState.mission=mission;GameState.op=op
            GameState.difficulty=(mission+op)%3;GameState.level_variant=(mission*4+op)%3
            var config := [GameState.mission,GameState.op,GameState.difficulty,GameState.level_variant,GameState.pending_seed]
            scene.briefing()
            var detail := Brief.describe(mission,op,GameState.diff_name(),GameState.variant_name(),GameState.bound_key_text("interact"))
            var expected: Dictionary=Rows.lookup(mission,op)
            check(detail.effective_op==int(expected.op),"effective mode uses production lookup including unsupported fallback")
            check(scene.text.text==detail.body and scene.text.text.contains(detail.row.name),"actual visible body uses selected action")
            check(scene.text.text.contains(GameState.diff_name()) and scene.text.text.contains(GameState.variant_name()),"actual difficulty/time variant are visible")
            check(scene.text.text.contains(detail.row.brief_head) and scene.text.text.contains(detail.row.rule),"actual objective and completion conditions are visible")
            check(not int(expected.op) in [1,3] or scene.text.text.contains(GameState.bound_key_text("interact")),"real remapped interaction key appears for rescue/raid")
            check((int(expected.op)==op) or scene.text.text.contains("未排入所选玩法"),"unsupported combinations explicitly explain fallback")
            check(config==[GameState.mission,GameState.op,GameState.difficulty,GameState.level_variant,GameState.pending_seed],"preparation never rewrites requested selection or seed")
            await _modal_fits(scene,"map %d requested op %d" % [mission,op])
            check(scene.text.get_minimum_size().y<=scene.text.size.y,"selected briefing wraps without clipping")
    check(GameState.career==career and GameState.records==records,"all preparation pages leave career/records unchanged")
    InputMap.action_erase_events("interact")
    for event in interact_events:InputMap.action_add_event("interact",event)
    GameState.keybinds=bindings
    GameState.mission=old[0];GameState.op=old[1];GameState.difficulty=old[2];GameState.level_variant=old[3];GameState.pending_seed=old[4]
    get_tree().paused=false
    scene.queue_free()
    await _settle()
    print("[TRAINING-BRIEFING-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
