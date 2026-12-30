extends "res://tests/visuals/test_portrait_panel_visibility.gd"

func settle():
    for i in 4: await process_frame

func run():
    root.size=Vector2i(1280,720)
    var v:=View.new();root.add_child(v)
    var ui:=Gallery.new();v.add_child(ui);ui.setup(v)
    await settle()
    var overlay:=ui.get_node("Overlay") as Control
    var panels:Array[Control]=[]
    var desktop:Array[Rect2]=[]
    for id in ["Guide","Navigation","Studio","OrbitControls"]:
        var c:=overlay.get_node(id) as Control;panels.append(c);desktop.append(c.get_global_rect())
    ui.lighting.grab_focus()
    for dims in [Vector2i(800,480),Vector2i(640,360),Vector2i(540,720)]:
        root.size=dims;await settle()
        var dock:=ui.find_child("CompactControls",true,false) as ScrollContainer
        check(dock!=null and dock.is_visible_in_tree(),"small window uses one scrollable column "+str(dims))
        for i in panels.size():
            for j in range(i):check(not panels[i].get_global_rect().intersects(panels[j].get_global_rect()),"no panels overlap")
        if dock==null:continue
        check(overlay.get_global_rect().encloses(dock.get_global_rect()),"dock inside window")
        check(dock.size.x<=dims.x*.56,"character still has unobscured space")
        for i in panels.size():
            check(dock.is_ancestor_of(panels[i]),"same controls in compact layout")
        ui.rest.grab_focus()
        for k in 10:
            key(KEY_TAB);key(KEY_TAB,false);await settle()
            var focused:=root.gui_get_focus_owner()
            check(focused!=null and dock.is_ancestor_of(focused) and dock.get_global_rect().grow(1).encloses(focused.get_global_rect()),"Tab reveals visible button")
        ui.leave.grab_focus();await settle()
        check(dock.get_global_rect().encloses(ui.leave.get_global_rect()),"focused navigation button scrolled into view")
        key(KEY_F2);await settle()
        check(not dock.is_visible_in_tree(),"collapsed dock doesn't intercept pointer")
        key(KEY_F2);await settle()
        check(ui.leave.has_focus(),"focus restored to previous control")
    root.size=Vector2i(1280,720);await settle()
    for i in panels.size():
        check(panels[i].get_parent()==overlay and panels[i].get_global_rect().is_equal_approx(desktop[i]),"original desktop layout restored")
    check(v.other_actions==0 and is_equal_approx(v.yaw,.25),"resizing never changes exhibit state")
    v.free();print("[COMPACT-GALLERY] passed=",ok," failed=",fail);quit(int(fail>0))
