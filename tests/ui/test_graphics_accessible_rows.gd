extends Node
## Native, focusable UI metadata; not a claim about a specific screen reader.
const PanelScript = preload("res://scripts/ui/graphics_panel.gd")
var total:=0
var fails:=0

func ck(ok:bool,message:String)->void:
    total+=1
    if not ok:
        fails+=1
        print("GRAPHICS-A11Y-FAIL ",message)

func _ready()->void:
    run.call_deferred()

func press_key(code:Key)->void:
    var key:=InputEventKey.new()
    key.keycode=code
    key.physical_keycode=code
    key.pressed=true
    get_viewport().push_input(key)
    key=key.duplicate() as InputEventKey
    key.pressed=false
    get_viewport().push_input(key)
    await get_tree().process_frame

func run()->void:
    # Setting changes from a real game backend can write a user profile.
    # Require an explicitly isolated user data directory for this QA scene.
    if not OS.get_cmdline_user_args().has("--isolated-settings-qa"):
        push_error("Use a disposable user profile and pass -- --isolated-settings-qa")
        get_tree().quit(2)
        return
    var panel:=PanelScript.new()
    var entry:=Button.new()
    entry.text="画质与性能"
    add_child(entry)
    entry.grab_focus()
    add_child(panel)
    panel.open_panel()
    await get_tree().process_frame
    var saw_check:=false
    var saw_choice:=false
    var saw_job:=false
    for g:Dictionary in PanelScript.Gfx.GROUPS:
        if String(g.id) not in ["display","render"]: continue
        panel._pick_group(String(g.id))
        for row in panel._rows.get_children():
            var lab:=row.get_child(0) as Label
            var control:=row.get_child(1) as Button
            var caption:=lab.text.trim_suffix("（辅助选项）")
            var original_text:=control.text
            var original_mode:=control.focus_mode
            ck(control.accessibility_name==caption and not control.text.is_empty(),"focused setting has meaningful name: "+caption)
            ck(not control.tooltip_text.is_empty() and control.accessibility_description==control.tooltip_text,"schema hint supplied as native description")
            control.grab_focus()
            ck(get_viewport().gui_get_focus_owner()==control and control.focus_mode==original_mode and control.text==original_text,"focus and visible control text preserved")
            ck(panel._hint.text==control.tooltip_text,"existing visible keyboard help preserved")
            if control is CheckButton and not saw_check:
                var old:=control.button_pressed
                await press_key(KEY_SPACE)
                ck(control.button_pressed!=old and control.accessibility_name==caption,"native checked state changes without renaming the switch")
                await press_key(KEY_SPACE)
                saw_check=true
            if control is OptionButton and not saw_choice and control.item_count>1:
                var old_idx:int=control.selected
                var next: int=(old_idx+1)%control.item_count
                await press_key(KEY_ENTER)
                ck(control.get_popup().visible,"focused native option opens with Enter")
                await press_key(KEY_DOWN if next>old_idx else KEY_UP)
                await press_key(KEY_ENTER)
                next=control.selected
                ck(not control.get_popup().visible and next!=old_idx,"arrow and Enter select a different option")
                ck(control.accessibility_name==caption and control.text==control.get_item_text(next),"choice update announced by native metadata")
                control.select(old_idx)
                control.item_selected.emit(old_idx)
                saw_choice=true
            if control.name=="SteadyFixtureLights":
                var prev:=GameState.steady_fixture_lights
                await press_key(KEY_SPACE)
                ck(GameState.steady_fixture_lights!=prev and control.accessibility_name==caption and control.text!=original_text,"no stale comfort-button selection after update in place")
                await press_key(KEY_SPACE)
                saw_job=true
    ck(saw_check and saw_choice and saw_job,"check, option and no-rebuild comfort row exercised")
    panel._pick_group("display")
    var oldrow:=panel._rows.find_child("UiReducedMotion",true,false) as Button
    ck(oldrow!=null,"display comfort option exists")
    if oldrow:
        oldrow.grab_focus()
        var prev:=GameState.ui_reduced_motion
        await press_key(KEY_SPACE)
        var newrow:=panel._rows.find_child("UiReducedMotion",true,false) as Button
        ck(newrow!=oldrow and GameState.ui_reduced_motion!=prev and get_viewport().gui_get_focus_owner()==newrow,"focus retained across real row replacement")
        ck(newrow.accessibility_name=="减少界面动效" and newrow.text==("减少" if GameState.ui_reduced_motion else "标准") and not newrow.accessibility_description.is_empty(),"replacement retains name and current choice")
        await press_key(KEY_SPACE)
    panel.close_panel()
    ck(get_viewport().gui_get_focus_owner()==entry,"close returns focus to original opener")
    print("[GRAPHICS-ACCESSIBLE-ROWS] checks=%d failed=%d"%[total,fails])
    get_tree().quit(int(fails>0))
