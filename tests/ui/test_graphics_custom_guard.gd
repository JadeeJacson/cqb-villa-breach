extends Node
## Opt-in isolated UI test: the graphics backend must be disposable.
const PanelScript = preload("res://scripts/ui/graphics_panel.gd")
var passed := 0
var failed := 0

func check(value: bool, label: String) -> void:
    if value:
        passed += 1
    else:
        failed += 1
        print("FAIL ", label)

func key(v: Viewport, code: Key) -> void:
    var e := InputEventKey.new()
    e.keycode = code
    e.physical_keycode = code
    e.pressed = true
    v.push_input(e)
    e = e.duplicate() as InputEventKey
    e.pressed = false
    v.push_input(e)

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    if not OS.get_cmdline_user_args().has("--isolated-settings-qa") or not (PanelScript.Gfx as Script).get_script_constant_map().get("DISPOSABLE_CUSTOM_GUARD_QA", false):
        get_tree().quit(2)
        return
    var p := PanelScript.new()
    var entry := Button.new()
    add_child(entry)
    entry.grab_focus()
    add_child(p)
    p.open_panel()
    await get_tree().process_frame
    var reset := p._footer.get_child(-2) as Button
    var low := p._preset_buttons[1] as Button
    var preset := str(PanelScript.Gfx.PRESETS[1].id)
    var comfort_before := GameState.walk_camera_bob
    PanelScript.Gfx.set_value("resolution_scale",2)
    p.refresh()
    # Real buttons + actual viewport key events; no persistence touched.
    for initiator:Button in [reset, low]:
        initiator.grab_focus()
        key(get_viewport(), KEY_ENTER)
        await get_tree().process_frame
        var dialog := p.find_child("ConfirmReplaceCustom", true, false) as ConfirmationDialog
        check(PanelScript.Gfx.preset_id=="custom" and PanelScript.Gfx.value_of("resolution_scale",-1)==2,"opening does not overwrite")
        check(dialog!=null and dialog.visible,"custom overwrite is guarded")
        if dialog==null or not dialog.visible:
            PanelScript.Gfx.set_value("resolution_scale",2)
            continue
        check(dialog.exclusive,"modal")
        check(dialog.gui_get_focus_owner()==dialog.get_cancel_button(),"cancel button initially focused")
        check(dialog.dialog_text.contains("自定义"),"explains loss")
        key(get_viewport(), KEY_ESCAPE)
        await get_tree().process_frame
        check(not dialog.visible and p.visible,"Esc cancels prompt, not settings")
        check(get_viewport().gui_get_focus_owner()==initiator,"restore originating focus")
        check(PanelScript.Gfx.preset_id=="custom" and PanelScript.Gfx.value_of("resolution_scale",-1)==2,"Esc preserves custom values")
        key(get_viewport(),KEY_ENTER)
        await get_tree().process_frame
        key(dialog, KEY_ENTER)
        await get_tree().process_frame
        check(not dialog.visible and PanelScript.Gfx.preset_id=="custom","default Enter keeps current settings")
        key(get_viewport(),KEY_ENTER)
        await get_tree().process_frame
        dialog.get_ok_button().grab_focus()
        key(dialog,KEY_ENTER)
        await get_tree().process_frame
        check(not dialog.visible and p.visible,"confirm returns to settings")
        check(PanelScript.Gfx.preset_id==("high" if initiator==reset else preset),"applied only requested target")
        check(get_viewport().gui_get_focus_owner()==initiator,"confirmed focus")
        check(GameState.walk_camera_bob==comfort_before,"comfort preference untouched")
        PanelScript.Gfx.set_value("resolution_scale",2)
        p.refresh()
    reset.grab_focus()
    key(get_viewport(),KEY_ENTER)
    await get_tree().process_frame
    p.close_panel()
    await get_tree().process_frame
    var d:=p.find_child("ConfirmReplaceCustom",true,false) as ConfirmationDialog
    check(d!=null and not d.visible and not p.visible,"closing parent dismisses prompt")
    check(PanelScript.Gfx.preset_id=="custom","closing parent never applies")
    check(get_viewport().gui_get_focus_owner()==entry,"external close restores opener")
    PanelScript.Gfx.apply_preset("high")
    p.open_panel()
    await get_tree().process_frame
    low.grab_focus()
    key(get_viewport(),KEY_ENTER)
    await get_tree().process_frame
    check(PanelScript.Gfx.preset_id==preset and (d==null or not d.visible),"named presets still one action")
    print("Custom guard: ",passed," passed, ",failed," failed")
    get_tree().quit(int(failed>0))
