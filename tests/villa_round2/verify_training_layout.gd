extends "res://tests/villa_round2/verify_full_mission.gd"
## Actual production UI geometry. A live screenshot exposed prompt/HUD overlap;
## this gate verifies control rectangles, not a screenshot or human-play claim.
func _settle() -> void:
    for i in 5: await get_tree().process_frame

func _opaque(control: Control, style_name: String) -> bool:
    var style := control.get_theme_stylebox(style_name)
    return style is StyleBoxFlat and style.bg_color.a >= 0.95

func _modal_fits(scene: Node, name_tag: String) -> void:
    await _settle()
    var bounds := Rect2(Vector2.ZERO,Vector2(1280,720))
    var panel: Rect2 = scene.panel.get_global_rect()
    check(bounds.encloses(panel),name_tag+": panel within design frame")
    check(not scene.prompt.visible and scene.panel.visible,name_tag+": prompt hidden under modal")
    check(panel.encloses(scene.title.get_global_rect()) and panel.encloses(scene.text.get_global_rect()),name_tag+": heading/body within panel")
    check(_opaque(scene.panel,"panel"),name_tag+": opaque backing separates world labels")
    var previous: Rect2 = scene.text.get_global_rect()
    for button in scene.actions.get_children():
        var rectangle: Rect2 = button.get_global_rect()
        check(panel.encloses(rectangle),name_tag+": action contained "+button.text)
        check(not previous.intersects(rectangle),name_tag+": actions do not overlap body/previous action")
        previous = rectangle

func _practice_fits(scene: Node, name_tag: String) -> void:
    await _settle()
    var rectangle: Rect2 = scene.prompt.get_global_rect()
    check(Rect2(Vector2.ZERO,Vector2(1280,720)).encloses(rectangle),name_tag+": prompt within design frame")
    check(scene.prompt.visible and not scene.panel.visible,name_tag+": practice prompt visible")
    check(not rectangle.intersects(scene.hud._task_box.get_global_rect()),name_tag+": no objective/light HUD overlap")
    check(not rectangle.intersects(scene.hud._time_box.get_global_rect()),name_tag+": no timer overlap")
    check(not rectangle.intersects(scene.hud._interact.get_global_rect()),name_tag+": center interaction remains clear")
    check(scene.prompt.get_minimum_size().y <= scene.prompt.size.y,name_tag+": wrapped text fits allocated height")
    check(scene.prompt.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and scene.prompt.vertical_alignment == VERTICAL_ALIGNMENT_TOP,name_tag+": readable top-aligned wrapping")
    check(_opaque(scene.prompt,"normal"),name_tag+": readable backing on bright world")

func _run() -> void:
    check(get_tree().change_scene_to_file("res://scenes/flow/training.tscn") == OK,"load actual training UI")
    var scene: Node
    for i in 600:
        await get_tree().process_frame
        scene = get_tree().current_scene
        if is_instance_valid(scene) and scene.get("panel") != null:break
    check(is_instance_valid(scene) and scene.get("panel") != null,"actual UI ready")
    if not is_instance_valid(scene) or scene.get("panel") == null:AudioManager.request_quit(1);return
    await _modal_fits(scene,"intro")
    scene.start_practice(true)
    await _practice_fits(scene,"guided")
    # Layout-only sampling of each instruction; not a gameplay progress claim.
    for step in 6:
        scene.step=step
        await _practice_fits(scene,"lesson "+str(step))
    scene.start_tactics()
    await _practice_fits(scene,"tactics")
    var event := InputEventAction.new();event.action="ui_cancel";event.pressed=true
    scene._unhandled_input(event)
    await _modal_fits(scene,"paused")
    scene._tactical_menu()
    await _modal_fits(scene,"tactical choice")
    scene.start_throwing()
    await _practice_fits(scene,"throwing")
    # Geometry-only completion sampling, not a real grenade-play claim.
    scene.throwing_lesson.step = scene.Throwing.Step.DONE
    scene._throwing_tick()
    await _modal_fits(scene,"throwing completion")
    scene.briefing()
    await _modal_fits(scene,"briefing")
    scene._practice_failed()
    await _modal_fits(scene,"failure")
    get_tree().paused=false
    scene.queue_free()
    await _settle()
    print("[TRAINING-LAYOUT-DONE] checks=%d failures=%d" % [checks,failures])
    AudioManager.request_quit(0 if failures == 0 else 1)
