extends Node
const Gallery:=preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Historic:=preload("res://scenes/labs/character_v2_lab.tscn")
const Gesture:=preload("res://scripts/characters/v2/portrait_glance.gd")
const Export:=preload("res://tests/visuals/portrait_glance_export.gd")
var checks:=0
var failed:=0
var gallery:Node3D
var sk:Skeleton3D
var gesture:Gesture
var reference:Array[Transform3D]=[]
var captured:Array[Transform3D]=[]
var requested_file:=""
var count:=0
var stored:=false
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("GLANCE_FAIL ",label)
func finish()->void:print("[PORTRAIT-GLANCE] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
func _ready()->void:run.call_deferred()
func key(code:Key,echo:=false)->void:
    var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=true;e.echo=echo;get_viewport().push_input(e)
    var u:=e.duplicate() as InputEventKey;u.pressed=false;u.echo=false;get_viewport().push_input(u)
func pose()->Array[Transform3D]:
    var result:Array[Transform3D]=[]
    for i in sk.get_bone_count():result.append(sk.get_bone_global_pose(i))
    return result
func equal(a:Array[Transform3D],b:Array[Transform3D])->bool:
    if a.size()!=b.size():return false
    for i in a.size():
        if not a[i].is_equal_approx(b[i]):return false
    return true
func processed()->void:
    # This is the engine's final post-animation pose, not an artificial
    # rotation of the rendered pupil or a read after Godot restored the bones.
    captured=pose();count+=1
    if not requested_file.is_empty():
        stored=Export.save(self,gallery.actor,requested_file)
        requested_file=""
func step(dt:float)->void:
    sk.advance(dt);await get_tree().process_frame;await get_tree().process_frame
func angle_at(i:int)->float:
    return rad_to_deg(reference[i].basis.get_rotation_quaternion().angle_to(captured[i].basis.get_rotation_quaternion()))
func run()->void:
    var old:bool=GameState.ui_reduced_motion;GameState.ui_reduced_motion=true
    gallery=Gallery.instantiate();add_child(gallery)
    for i in 3:await get_tree().process_frame
    sk=gallery.actor.skeleton;gesture=gallery._glance
    var ui=gallery._exhibit_ui;var b:Button=ui.glance
    ck(sk.get_bone_count()==164 and gesture!=null,"actual 164-bone exhibit and two-eye modifier")
    if gesture==null:GameState.ui_reduced_motion=old;gallery.free();finish();return
    ck(gesture.get_skeleton()==sk and not gesture.active and gallery.paused,"real exhibit begins still; glance never autoplays")
    ck(not b.is_visible_in_tree() and b.disabled,"full figure does not show or enable a face-only action")
    key(KEY_G);ck(not gesture.active,"full-figure shortcut is harmless")
    key(KEY_F);await get_tree().process_frame;await get_tree().process_frame
    ck(b.is_visible_in_tree() and not b.disabled and b.focus_mode==Control.FOCUS_ALL,"native face panel exposes keyboard control")
    var gap:float=ui.get_node("Overlay/Navigation").get_global_rect().position.y-ui.get_node("Overlay/Guide").get_global_rect().end.y
    ck(gap>=8.0 and get_viewport().get_visible_rect().encloses(b.get_global_rect()),"larger portrait sidebar still clears its bottom navigation")
    key(KEY_G,true);ck(not gesture.active,"held-key auto-repeat ignored")
    sk.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
    reference=pose();gesture.modification_processed.connect(processed)
    var pl:AnimationPlayer=gallery.actor.animation_player;var clip:float=pl.current_animation_position
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:ck(Export.save(self,gallery.actor,args[0].path_join("center.glb")),"genuine centered skin/eyes before gesture")
    b.grab_focus();key(KEY_ENTER);await get_tree().process_frame
    ck(gesture.active and gesture.elapsed>=0 and b.has_focus(),"Enter on the real current control starts the gesture")
    await step(Gesture.SLEW*.5)
    ck(captured.size()==164 and angle_at(gesture.left)>7 and angle_at(gesture.left)<9,"eased intermediate pose is genuinely visible")
    var t0:=gesture.elapsed;key(KEY_G);ck(is_equal_approx(t0,gesture.elapsed),"repeated action does not restart or accumulate")
    if args.size()==1:requested_file=args[0].path_join("side-a.glb");stored=false
    await step(Gesture.SLEW*.5+.04)
    if args.size()==1:ck(stored,"first side exported at final skinning signal")
    var mla:=angle_at(gesture.left);var mra:=angle_at(gesture.right)
    ck(mla>15.8 and mla<16.3 and absf(mla-mra)<.02,"two real eyes turn together by the prescribed bounded amount")
    var change:=0;var drift:=0.0
    for i in reference.size():
        if not reference[i].is_equal_approx(captured[i]):change+=1
        drift=maxf(drift,reference[i].origin.distance_to(captured[i].origin))
    ck(change==2 and drift<.000001,"all 164 pivot centres fixed; only the two eye joint bases change")
    var lrot:=captured[gesture.left].basis*reference[gesture.left].basis.inverse()
    var rrot:=captured[gesture.right].basis*reference[gesture.right].basis.inverse()
    ck(lrot.is_equal_approx(rrot),"mirrored local eye axes resolve to one common head-relative rotation")
    ck(not pl.is_playing() and is_equal_approx(clip,pl.current_animation_position),"eyes can move without unpausing body")
    var side_a:=lrot*Vector3.BACK
    # Independent existing face channels remain available; neither owns eye bones.
    key(KEY_V);key(KEY_M);gallery._process(.10)
    ck(gallery._blink_head.get_blend_shape_value(0)>.98 and gallery._blink_head.get_blend_shape_value(1)>.02 and gesture.active,"blink and smile coexist with the skeletal gesture")
    # Finish the other two optional expressions; exported frames isolate gaze.
    gallery._process(2.0)
    ck(gallery._smile.time<0 and gallery._blink_time<0 and gesture.active,"independent expressions return without cancelling glance")
    await step(Gesture.HOLD)
    ck(angle_at(gesture.left)>10 and angle_at(gesture.left)<=16.3,"return starts from the held point, not an instant reset")
    await step(1.0)
    ck(not gesture.active and gesture.elapsed<0 and equal(reference,pose()),"long frame returns exact unmodified original pose")
    if args.size()==1:ck(Export.save(self,gallery.actor,args[0].path_join("center-return.glb")),"true restored six-surface export, no hidden residual morph")
    key(KEY_G);if args.size()==1:requested_file=args[0].path_join("side-b.glb");stored=false
    await step(Gesture.SLEW+.02)
    if args.size()==1:ck(stored,"opposite side exported on the genuine native signal")
    var side_b:Vector3=captured[gesture.left].basis*reference[gesture.left].basis.inverse()*Vector3.BACK
    ck(side_a.x*side_b.x<-.04 and absf(absf(side_a.x)-absf(side_b.x))<.004,"next request looks equally far in the opposite horizontal direction")
    b.grab_focus();key(KEY_F);await get_tree().process_frame
    ck(not gesture.active and not b.visible and b.disabled and ui.frame.has_focus() and equal(reference,pose()),"leaving portrait cancels cleanly and does not strand keyboard focus")
    # The normal player does not call Skeleton3D.advance manually. Exercise
    # the actual idle modifier callback while the reduced-motion body is still.
    key(KEY_F);sk.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
    var old_count:=count;key(KEY_G);var deadline:=Time.get_ticks_msec()+1600;var saw_turn:=false
    while gesture.active and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
        if captured.size()==164 and angle_at(gesture.left)>12:saw_turn=true
    ck(saw_turn and count>old_count+2 and not gesture.active and equal(reference,pose()),"ordinary native idle frames animate and release the paused-body gaze without a manual tick")
    key(KEY_G);key(KEY_H);await get_tree().process_frame
    ck(not gallery.portrait_view and not gesture.active and gallery.actor.current_clip=="neutral/hello_once","switching to full-figure greeting cancels glance")
    var archive=Historic.instantiate();add_child(archive)
    ck(archive.find_child("VoluntaryPortraitGlance",true,false)==null and archive._glance==null,"historic viewer and other characters get no modifier")
    var empty:=Skeleton3D.new();var unmatched:=Gesture.new()
    ck(not unmatched.configure(empty) and not unmatched.begin(),"missing eye joints fail closed on unrelated rigs")
    unmatched.free();empty.free();archive.free();gallery.free();GameState.ui_reduced_motion=old
    print("GLANCE_SAMPLE peak_deg=%.4f/%.4f origin_error_m=%.9f changed=%d guide_gap_px=%.1f native_callbacks=%d"%[mla,mra,drift,change,gap,count]);finish()
