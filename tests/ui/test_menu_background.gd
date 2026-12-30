extends Node3D
## Real default main-scene preview, its real settings menu, and the no-interior fallback.
const Preview := preload("res://scripts/ui/menu_cam.gd")
const PanelScript := preload("res://scripts/ui/graphics_panel.gd")
var checks := 0
var failed := 0
func _ready() -> void:
    _run.call_deferred()
func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("BACKGROUND_FAIL ",label)

func _run() -> void:
    GameState.auto_start = false
    var main := (load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
    add_child(main)
    for i in 24: await get_tree().process_frame
    var preview := main.get("menu_cam") as Preview
    _check(preview != null and main.get("_menu_only"), "actual default main runs its menu preview")
    if preview == null: _done(); return
    _check(preview.shot_count() > 0 and not preview._fallback, "actual composed interior preview available")
    preview.set_process(false)
    preview._t = Preview.FADE + 1.0
    preview._process(.02)
    var before := preview.cam.transform
    preview._process(.50)
    var moving := preview.cam.transform
    _check(before.origin.distance_to(moving.origin) > .005, "original ambient dolly still moves with default preference")
    var menu := main.get("menu") as Node
    var panel := menu.get_node("画质与性能") as PanelScript
    for p in menu.find_children("*", "Button", true, false):
        if (p as Button).text == "画质与性能":
            p.pressed.emit()
            break
    for i in 3: await get_tree().process_frame
    var button := panel.find_child("MenuBackgroundMotion", true, false) as Button
    _check(panel.visible and button != null, "pre-play graphics page offers still background")
    if button != null:
        _check(button.text.contains("动态"),"fresh profile retains original animated background")
        button.grab_focus()
        _check(button.focus_mode == Control.FOCUS_ALL and button.has_focus(),"keyboard-operable preference")
        var rect := button.get_global_rect()
        var clear := get_viewport().get_visible_rect().encloses(rect)
        for sibling in button.get_parent().get_children():
            if sibling != button and sibling is Control:
                clear = clear and not rect.intersects(sibling.get_global_rect())
        _check(clear,"footer remains inside viewport and does not overlap neighbours")
        button.pressed.emit()
        _check(button.text.contains("静止"),"control relabels immediately")
    var selected := preview._index
    for i in 40: preview._process(.50)
    var still := preview.cam.transform
    _check(moving.is_equal_approx(still), "still background holds the current composed pose")
    _check(preview._index == selected and preview._fade.color.a < .0001,"no more transitions or lingering dark cover")
    if button != null:
        var cfg := ConfigFile.new()
        _check(cfg.load(GameState.SETTINGS_PATH) == OK and not cfg.get_value("video","menu_background_motion",true),"preference persisted before returning to menu")
        GameState.set("menu_background_motion",true)
        GameState.call("_load_settings")
        panel.refresh()
        _check(button.text.contains("静止"),"reload retains still background")
        panel._pick_preset("low")
        _check(button.text.contains("静止"),"graphics preset does not override motion preferences")
        var reset := panel.find_child("B:恢复默认".validate_node_name(),true,false) as Button
        if reset != null: reset.pressed.emit()
        _check(reset != null and button.text.contains("静止"),"quality reset also leaves still mode selected")
    # A newly constructed interior preview must be visible immediately when a
    # still preference has been saved (including setup before the first frame).
    var cold := Preview.new()
    main.add_child(cold)
    cold.setup(main,"villa_living")
    cold.set_process(false)
    _check(cold.shot_count() > 0 and cold._fade.color.a < .0001,"saved still preference starts composed, not black")
    var cold_pose := cold.cam.transform
    cold._process(.5)
    _check(cold.cam.transform.is_equal_approx(cold_pose),"first frame of cold start is also still")
    cold.free()
    if button != null:
        button.pressed.emit()
        _check(button.text.contains("动态"),"can reenable ambient dolly")
    preview._process(.25)
    _check(preview._index == selected and still.origin.distance_to(preview.cam.position) > .0001 and still.origin.distance_to(preview.cam.position) < .15, "resumes from same shot without jump")
    # Test the case where motion is turned off during a black transition.
    if button != null:
        preview._t = .15
        preview._process(.02)
        _check(preview._fade.color.a > .4,"fixture exercises an active transition")
        var edge := preview.cam.transform
        button.pressed.emit()
        preview._process(.25)
        _check(preview._fade.color.a < .0001 and preview.cam.transform.is_equal_approx(edge),"disabling during fade keeps pose and clears the fade")
    # Exercise an empty preview fixture without probing any actual scene layout.
    var blank := Node3D.new()
    add_child(blank)
    var fallback := Preview.new()
    blank.add_child(fallback)
    fallback.setup(blank,"blank")
    fallback.set_process(false)
    var orbit := fallback.cam.transform
    _check(fallback._fallback and orbit.origin.length() > 10.0 and fallback._fade.color.a < .0001,"fallback begins with a valid visible background")
    for i in 4: fallback._process(1.0)
    _check(fallback.cam.transform.is_equal_approx(orbit),"fallback exterior camera also stays still")
    if button != null:
        button.pressed.emit()
        fallback._process(.25)
        _check(fallback.cam.position.distance_to(orbit.origin) > .05,"fallback can resume too")
    blank.free()
    panel.close_panel()
    print("[MENU-MOTION-SAMPLE] moving_distance=%.6f still_distance=%.6f shot=%s" % [before.origin.distance_to(moving.origin),moving.origin.distance_to(still.origin),preview.current_name()])
    _done()

func _done() -> void:
    print("[MENU-BACKGROUND] checks=%d failed=%d" % [checks,failed])
    AudioManager.request_quit(mini(failed,1))
