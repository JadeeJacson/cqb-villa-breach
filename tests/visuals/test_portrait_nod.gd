extends Node
const Gallery := preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Historic := preload("res://scenes/labs/character_v2_lab.tscn")
const FigureExport := preload("res://tests/visuals/neutral_rest_review_export.gd")
const FaceExport := preload("res://tests/visuals/portrait_glance_export.gd")
var checks := 0
var failed := 0
var view:Node3D
var sk:Skeleton3D
var baseline:Array[Transform3D]
var captured:Array[Transform3D]
var pending_file := ""
var captures := 0

func ck(ok:bool, label:String)->void:
    checks += 1
    if not ok:
        failed += 1
        print("NOD_FAIL ",label)

func done()->void:
    print("[PORTRAIT-NOD] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed!=0))

func key(code:Key, echo:=false)->void:
    var down:=InputEventKey.new()
    down.keycode=code;down.physical_keycode=code;down.pressed=true;down.echo=echo
    get_viewport().push_input(down)
    var up:=down.duplicate() as InputEventKey
    up.pressed=false;up.echo=false;get_viewport().push_input(up)

func poses()->Array[Transform3D]:
    var p:Array[Transform3D]=[]
    for i in sk.get_bone_count():p.append(sk.get_bone_global_pose(i))
    return p

func all_same(a:Array[Transform3D],b:Array[Transform3D])->bool:
    if a.size()!=b.size():return false
    for i in a.size():
        if not a[i].is_equal_approx(b[i]):return false
    return true

func processed()->void:
    captured=poses()
    captures+=1
    if not pending_file.is_empty():
        ck(FaceExport.save(self,view.actor,pending_file),"real visible face exported during native modifier signal")
        ck(FigureExport.save_visible_pose(self,view.actor,pending_file.get_basename()+"-figure.glb").ok,"actual clothed gallery pose for visual review")
        pending_file=""

func step(dt:float)->void:
    sk.advance(dt)
    for i in 2:await get_tree().process_frame

func angle(i:int)->float:
    return rad_to_deg(baseline[i].basis.get_rotation_quaternion().angle_to(captured[i].basis.get_rotation_quaternion()))

func _ready()->void:run.call_deferred()

func run()->void:
    var old:=GameState.ui_reduced_motion
    GameState.ui_reduced_motion=true
    view=Gallery.instantiate();add_child(view)
    for i in 4:await get_tree().process_frame
    sk=view.actor.skeleton
    var modifier:=sk.find_child("VoluntaryPortraitNod",false,false) as SkeletonModifier3D
    var button:=view.find_child("GalleryNod",true,false) as Button
    ck(sk.get_bone_count()==164 and view.paused,"real neutral gallery starts with requested stillness")
    ck(modifier!=null,"gallery owns the requested nod modifier")
    ck(button!=null,"gallery has an actual nod control")
    if modifier==null or button==null:
        view.free();GameState.ui_reduced_motion=old;done();return
    ck(not modifier.active and view._exhibit_ui.rest.has_focus(),"never starts automatically or takes initial focus")
    ck(button.is_visible_in_tree() and not button.disabled and button.focus_mode==Control.FOCUS_ALL,"button available in default full-figure mode")
    ck(not button.accessibility_name.is_empty() and not button.tooltip_text.is_empty(),"gesture has a descriptive accessible name and tooltip")
    var upper:=view.get_node("PortraitExhibition/Overlay/Studio") as Control
    var lower:=view.get_node("PortraitExhibition/Overlay/OrbitControls") as Control
    ck(upper.get_global_rect().encloses(button.get_global_rect()) and not upper.get_global_rect().intersects(lower.get_global_rect()),"native control lies within its panel, away from the orbit panel")
    key(KEY_F);await get_tree().process_frame
    ck(view.portrait_view and button.is_visible_in_tree(),"gesture remains available in close-up")
    sk.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
    var pl:AnimationPlayer=view.actor.animation_player
    var clip_time:=pl.current_animation_position
    var cam:Transform3D=view.camera.transform
    baseline=poses()
    modifier.modification_processed.connect(processed)
    var dir:=""
    if OS.get_cmdline_user_args().size()==1:dir=OS.get_cmdline_user_args()[0]
    if dir!="":
        ck(FaceExport.save(self,view.actor,dir.path_join("neutral.glb")),"real neutral head/eye/lip/brow export")
        ck(FigureExport.save_visible_pose(self,view.actor,dir.path_join("neutral-figure.glb")).ok,"actual clothed gallery figure at rest")
    key(KEY_J,true);ck(not modifier.active,"keyboard autorepeat ignored")
    button.grab_focus();key(KEY_ENTER)
    ck(modifier.active and button.has_focus(),"pressing Enter on the real focused control starts voluntarily")
    await step(.14)
    var hi:=sk.find_bone("head")
    ck(captured.size()==164 and angle(hi)>5.8 and angle(hi)<7.2,"smooth midpoint sample is visible, not an instantaneous snap")
    var start:float=modifier.get("elapsed")
    key(KEY_J)
    ck(is_equal_approx(start,modifier.get("elapsed")),"second press does not restart or compound")
    if dir!="":pending_file=dir.path_join("low.glb")
    await step(.18)
    var peak:=angle(hi)
    var eyes:=(baseline[sk.find_bone("eye.L")].origin+baseline[sk.find_bone("eye.R")].origin)*0.5
    var front:=(eyes-baseline[hi].origin).slide(Vector3.UP).normalized()
    var tip:Vector3=(captured[hi].basis*baseline[hi].basis.inverse())*front
    ck(peak>12.9 and peak<13.1 and tip.y<-.20,"13-degree head pitch bends toward the floor")
    var changed:=PackedStringArray()
    for i in baseline.size():
        var parent:=sk.get_bone_parent(i)
        var orig:=baseline[i] if parent<0 else baseline[parent].affine_inverse()*baseline[i]
        var final:=captured[i] if parent<0 else captured[parent].affine_inverse()*captured[i]
        if not orig.is_equal_approx(final):changed.append(sk.get_bone_name(i))
        if not orig.origin.is_equal_approx(final.origin) or not orig.basis.get_scale().is_equal_approx(final.basis.get_scale()):
            ck(false,"unexpected translation or stretching of "+sk.get_bone_name(i))
    ck(changed==PackedStringArray(["neck02","neck03","head"]),"only three local rotations change; body, relative eye poses and digits unchanged")
    for name in ["root","spine01","wrist.L","wrist.R","foot.L","foot.R"]:
        var ix:=sk.find_bone(name)
        ck(ix>=0 and baseline[ix].is_equal_approx(captured[ix]),"fixed world pose: "+name)
    ck(not pl.is_playing() and is_equal_approx(clip_time,pl.current_animation_position) and view.camera.transform.is_equal_approx(cam),"does not move camera or unpause the body")
    key(KEY_G);key(KEY_M);key(KEY_V)
    ck(view._glance.active and view._smile.time>=0 and view._blink_time>=0,"existing gaze, smile and blink remain independently available")
    view._glance.cancel();view._smile.cancel();view._cancel_blink()
    await step(.25)
    ck(angle(hi)>5 and angle(hi)<12.9,"slower eased recovery after a readable hold")
    await step(2.0)
    ck(not modifier.active and all_same(baseline,poses()),"long frame returns exactly to resting pose; no residual")
    if dir!="":ck(FaceExport.save(self,view.actor,dir.path_join("returned.glb")),"original neutral shape after returning")
    sk.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
    var previous:=captures;key(KEY_J)
    var deadline:=Time.get_ticks_msec()+2500;var seen:=false
    while modifier.active and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
        if captures>previous and angle(hi)>10:seen=true
    ck(seen and not modifier.active and all_same(baseline,poses()),"normal engine frames complete a real gesture even while body animation is paused")
    var archive:=Historic.instantiate();add_child(archive)
    ck(archive.find_child("VoluntaryPortraitNod",true,false)==null and archive.find_child("GalleryNod",true,false)==null,"no modifier/control added to technical viewer or other character")
    archive.free();view.free();GameState.ui_reduced_motion=old
    print("NOD_SAMPLE head_deg=%.3f tip_y=%.4f local_edits=%s"%[peak,tip.y,",".join(changed)])
    done()
