extends "res://tests/visuals/test_portrait_panel_visibility.gd"
# Actual viewport and overlay; substitute only the isolated exhibition host.
class CameraStudy extends View:
    var placements:=0
    func _place_camera():placements+=1

func settle():
    for i in 4:await process_frame

func values(v:CameraStudy)->Vector3:return Vector3(v.yaw,v.elevation,v.distance)

func run():
    root.size=Vector2i(1280,720)
    var v:=CameraStudy.new();root.add_child(v)
    var ui:=Gallery.new();v.add_child(ui);ui.setup(v);ui.blink.hide();await settle()
    var save:=ui.find_child("SaveAngle",true,false) as Button
    var recall:=ui.find_child("LoadAngle",true,false) as Button
    check(save!=null and recall!=null,"mouse and keyboard controls available")
    if not save or not recall:v.free();quit(1);return
    var panel:=ui.find_child("OrbitControls",true,false) as Control
    var studio:=ui.find_child("Studio",true,false) as Control
    check(panel.get_global_rect().encloses(recall.get_global_rect()),"buttons within camera panel")
    check(not panel.get_global_rect().intersects(studio.get_global_rect()),"extra row clears studio panel")
    check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(panel.get_global_rect()),"desktop panel stays on screen")
    check(recall.disabled,"initially no remembered camera")
    key(KEY_F4);check(v.placements==0,"empty recall does nothing")
    var wide:=values(v)
    key(KEY_F3,true,false,true);key(KEY_F3,true,true);key(KEY_F3,false)
    check(recall.disabled,"ignore modified, echoed and released save keys")
    click_button(save)
    check(not recall.disabled and save.text.begins_with("更新"),"mouse stores body angle")
    key(KEY_D);key(KEY_W);v.distance=4.7
    check(not values(v).is_equal_approx(wide),"visitor can inspect from another angle")
    click_button(recall);check(values(v).is_equal_approx(wide),"pointer returns body angle, tilt and distance")
    ui.blink.show();v.distance=.55;v.yaw=-1.2;v.elevation=.21;await settle()
    check(recall.disabled,"close-up has no full-body camera to recall")
    var close:=values(v)
    key(KEY_F3);check(not recall.disabled,"save close-up independently")
    key(KEY_F2);key(KEY_D);v.distance=.89;key(KEY_F4)
    check(values(v).is_equal_approx(close),"recall even with hidden panels")
    key(KEY_F2);ui.blink.hide();await settle()
    key(KEY_F4);check(values(v).is_equal_approx(wide),"body mark survived close-up")
    root.size=Vector2i(540,420);await settle()
    save.grab_focus();await settle();v.distance=3.75;key(KEY_ENTER);key(KEY_ENTER,false)
    v.distance=4.25;key(KEY_F4);check(is_equal_approx(v.distance,3.75),"update saved body shot in compact keyboard layout")
    check(v.other_actions==0,"no pose, lighting, framing or exit action fired")
    v.free()
    var v2:=CameraStudy.new();root.add_child(v2)
    var ui2:=Gallery.new();v2.add_child(ui2);ui2.setup(v2);await settle()
    check((ui2.find_child("LoadAngle",true,false) as Button).disabled,"new visit starts empty")
    v2.free();print("[GALLERY-MARKS] passed=",ok," failed=",fail);quit(int(fail>0))
