extends "res://tests/visuals/test_portrait_panel_visibility.gd"
## Reuse the exhibition viewport harness and its input dispatch helpers.
func run():
    root.size=Vector2i(1280,720)
    var v := View.new()
    root.add_child(v)
    var ui := Gallery.new()
    v.add_child(ui)
    ui.setup(v)
    await process_frame
    await process_frame
    var b := ui.find_child("PortraitAutoBlink",true,false) as Button
    var t := ui.find_child("PortraitBlinkInterval",true,false) as Timer
    check(b!=null and t!=null,"new controls exist")
    if b==null or t==null:
        print("Cadence: ",ok," passed, ",fail," failed")
        quit(1)
        return
    check(not b.button_pressed and t.is_stopped(),"opt-in and idle by default")
    check(t.one_shot and not t.autostart,"silent idle timer")
    check(b.accessibility_name!="" and b.accessibility_description!="","named with help")
    ui.blink.hide()
    ui.blink.disabled=true
    b.grab_focus()
    key(KEY_ENTER); key(KEY_ENTER,false)
    check(b.button_pressed and b.text.ends_with("开"),"keyboard opts in")
    check(t.is_stopped() and v.other_actions==0,"body framing cannot blink")
    ui.blink.show()
    await process_frame
    check(t.is_stopped(),"missing shape cannot blink")
    ui.blink.hide()
    ui.blink.show()
    ui.blink.disabled=false
    await process_frame
    check(t.time_left>3,"face entry schedules, does not fire immediately")
    var previous_delay:=t.wait_time
    t.start(0.01)
    await t.timeout
    check(v.other_actions==1,"actual engine timeout fires once")
    check(t.wait_time!=previous_delay and t.wait_time>3,"next blink spaced differently")
    key(KEY_F2)
    await process_frame
    check(not b.is_visible_in_tree() and not t.is_stopped(),"collapsed controls preserve cadence")
    t.start(0.02)
    key(KEY_V)
    check(t.time_left>3,"manual shortcut defers automatic blink")
    key(KEY_F2)
    await process_frame
    t.start(0.02)
    click_button(ui.blink)
    check(v.other_actions==2 and t.time_left>3,"manual button still works and defers")
    ui.blink.hide()
    ui.blink.disabled=true
    await process_frame
    check(t.is_stopped(),"no clock running away from close-up")
    ui.blink.show()
    ui.blink.disabled=false
    await process_frame
    check(not t.is_stopped(),"return to face starts a new quiet interval")
    click_button(b)
    check(not b.button_pressed and b.text.ends_with("关") and t.is_stopped(),"mouse opts out")
    check(v.other_actions==2,"no unintended host commands")
    var studio:=ui.get_node("Overlay/Studio") as Control
    var orbit:=ui.get_node("Overlay/OrbitControls") as Control
    check(not studio.get_global_rect().intersects(orbit.get_global_rect()),"panels clear at design size")
    ui.queue_free()
    await process_frame
    check(not is_instance_valid(t),"no timer left on exit")
    print("Cadence: ",ok," passed, ",fail," failed")
    quit(1 if fail else 0)
