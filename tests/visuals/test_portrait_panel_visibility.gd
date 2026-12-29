extends SceneTree
## Exercise the actual neutral gallery UI. A no-op study host substitutes only
## the character and camera so keyboard/GUI events run in a real viewport.
const Gallery = preload("res://scripts/characters/v2/portrait_exhibit_ui.gd")
class View extends Node3D:
    var actor := {"skeleton": null}
    var yaw := 0.25
    var elevation := 0.2
    var distance := 1.5
    var other_actions := 0
    func _exhibit_rest(): other_actions += 1
    func _exhibit_wave(): other_actions += 1
    func _exhibit_frame(): other_actions += 1
    func _start_blink(): other_actions += 1
    func _start_smile(): other_actions += 1
    func _exhibit_glance(): other_actions += 1
    func _exhibit_toggle_pause(): other_actions += 1
    func _exhibit_recenter(): other_actions += 1
    func _exhibit_close(): other_actions += 1
    func _exhibit_next_light(): other_actions += 1
    func _place_camera(): pass
    func _exhibit_zoom(_direction: float): pass

var ok := 0
var fail := 0
func _initialize():
    run.call_deferred()
func check(value: bool, caption: String):
    if value: ok += 1
    else:
        fail += 1
        print("FAIL: ", caption)
func key(code: Key, pressed:=true, echo:=false, ctrl:=false):
    var e := InputEventKey.new()
    e.keycode=code
    e.pressed=pressed
    e.echo=echo
    e.ctrl_pressed=ctrl
    root.push_input(e, true)
func click_button(b: Button):
    var point := b.get_global_rect().get_center()
    for down in [true, false]:
        var event := InputEventMouseButton.new()
        event.button_index=MOUSE_BUTTON_LEFT
        event.position=point
        event.global_position=point
        event.pressed=down
        root.push_input(event, true)
func run():
    root.size=Vector2i(1280,720)
    var v := View.new()
    root.add_child(v)
    var ui := Gallery.new()
    v.add_child(ui)
    ui.setup(v)
    await process_frame
    await process_frame
    var panels := []
    for id in ["Guide", "Navigation", "Studio", "OrbitControls"]:
        var p := ui.get_node("Overlay/"+id)
        panels.append(p)
        check(p.is_visible_in_tree(), "visible at start: "+id)
    var show_button := ui.find_child("RestoreGalleryPanels", true, false) as Button
    var hide_button := ui.find_child("HideGalleryPanels", true, false) as Button
    check(hide_button!=null and show_button!=null, "discoverable controls")
    if hide_button==null or show_button==null:
        print("Portrait visibility: ",ok," passed, ",fail," failed")
        quit(1); return
    check(not show_button.is_visible_in_tree(),"no redundant restore button")
    check(root.gui_get_focus_owner()==ui.rest,"initial focus preserved")
    check(hide_button.accessibility_name!="" and show_button.accessibility_name!="","named controls")
    ui.blink.grab_focus()
    key(KEY_F2, true, false, true)
    key(KEY_F2, true, true)
    key(KEY_F2, false)
    check(hide_button.is_visible_in_tree(),"ignore modifier, repeat, release")
    key(KEY_F2)
    for p in panels: check(not p.is_visible_in_tree(),"panel hidden: "+p.name)
    check(show_button.is_visible_in_tree(),"restore visible")
    check(root.gui_get_focus_owner()==show_button,"focus on restore")
    key(KEY_TAB); key(KEY_TAB,false)
    check(root.gui_get_focus_owner()==show_button,"Tab stays on visible control")
    key(KEY_D)
    check(v.yaw>0.25,"camera shortcut still works")
    key(KEY_F2)
    for p in panels: check(p.is_visible_in_tree(),"restored: "+p.name)
    check(root.gui_get_focus_owner()==ui.blink,"restored original focus")
    hide_button.grab_focus()
    key(KEY_ENTER);key(KEY_ENTER,false)
    check(root.gui_get_focus_owner()==show_button and not hide_button.is_visible_in_tree(),"activate collapse by Enter")
    key(KEY_ENTER);key(KEY_ENTER,false)
    check(root.gui_get_focus_owner()==hide_button and not show_button.is_visible_in_tree(),"restore by Enter")
    check(v.distance==1.5 and v.elevation==0.2 and v.other_actions==0,"no other action or zoom fired")
    click_button(hide_button)
    check(show_button.is_visible_in_tree(),"pointer collapses")
    await process_frame
    click_button(show_button)
    check(hide_button.is_visible_in_tree(),"pointer restores")
    check(not panels[2].get_global_rect().intersects(panels[3].get_global_rect()),"studio clears orbit controls at design resolution")
    v.queue_free()
    await process_frame
    print("Portrait visibility: ",ok," passed, ",fail," failed")
    quit(1 if fail else 0)
