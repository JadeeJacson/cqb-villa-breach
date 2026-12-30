extends Node
## Exercise the actual, stand-alone character viewer and its bound V2 skeleton.
const Lab:=preload("res://scenes/labs/character_v2_lab.tscn")
const Exporter:=preload("res://tests/visuals/neutral_rest_review_export.gd")
const Actor:=preload("res://scripts/characters/v2/character_v2.gd")
const WAVE:=&"neutral/hello_once"
const REST:=&"neutral/rest_breath"
var checks:=0
var failed:=0
func ck(ok: bool,label: String)->void:
    checks+=1
    if not ok:failed+=1;print("GREETING_FAIL ",label)
func _ready()->void:_run.call_deferred()
func key(k: Key)->void:
    var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey;up.pressed=false;get_viewport().push_input(up)
    await get_tree().process_frame
func sample(p: AnimationPlayer,clip: StringName,t: float,sk: Skeleton3D)->Array:
    p.play(clip,0);p.seek(t,true);p.advance(0);sk.force_update_all_bone_transforms()
    var a: Array=[]
    for i in sk.get_bone_count():a.append(sk.get_bone_global_pose(i))
    return a
func loc(a: Array,sk: Skeleton3D,n: String)->Vector3:return (a[sk.find_bone(n)] as Transform3D).origin
func same(a: Array,b: Array)->bool:
    for i in a.size():
        if not (a[i] as Transform3D).is_equal_approx(b[i]):return false
    return true
func _run()->void:
    var lab=Lab.instantiate();add_child(lab);await get_tree().process_frame
    var actor=lab.actor;var sk: Skeleton3D=actor.skeleton;var player: AnimationPlayer=actor.animation_player
    ck(actor.load_failure.is_empty() and sk.get_bone_count()==164,"actual production art rig")
    ck(player.has_animation(REST) and actor.manifest.clips.size()==9,"preceding resting study and original clips present")
    var button:=lab.find_child("FriendlyGreeting",true,false) as Button
    ck(button!=null and button.focus_mode==Control.FOCUS_ALL and not button.disabled,"accessible single greeting control")
    ck(player.has_animation(WAVE),"separate one-shot greeting animation")
    if button==null or not player.has_animation(WAVE):finish();return
    var a:=player.get_animation(WAVE)
    ck(a.loop_mode==Animation.LOOP_NONE and a.length>=2.7 and a.length<=4.0,"bounded non-looping gesture")
    var neutral:=lab.find_child("NeutralRest",true,false) as Button
    ck(button.get_viewport_rect().encloses(button.get_global_rect()) and not button.get_global_rect().intersects(neutral.get_global_rect()),"greeting button is on-canvas and separate")
    button.grab_focus();await key(KEY_ENTER)
    ck(actor.current_clip==WAVE and player.current_animation==WAVE,"Enter on the focused control starts greeting")
    ck(actor.weapon_meshes.all(func(x)->bool:return not x.visible) and actor.cuff_meshes.all(func(x)->bool:return not x.visible),"no held or attached props visible")
    button.release_focus()
    await key(KEY_N);await key(KEY_H)
    ck(actor.current_clip==WAVE,"H starts greeting after a neutral selection")
    await key(KEY_SPACE)
    ck(lab.paused and not player.is_playing(),"pause freezes gesture")
    await key(KEY_SPACE)
    ck(not lab.paused and player.is_playing(),"resume continues same gesture")
    var baseline:=sample(player,REST,0,sk)
    var start:=sample(player,WAVE,0,sk)
    var apex:=sample(player,WAVE,1.30,sk)
    ck(same(start,baseline),"all 164 bones start in the reference resting pose")
    var shoulder:=loc(apex,sk,"upperarm01.R");var wrist:=loc(apex,sk,"wrist.R")
    var right_index:=loc(apex,sk,"finger2-1.R");var right_little:=loc(apex,sk,"finger5-1.R")
    var center:=loc(apex,sk,"finger3-1.R")
    var up:=(center-wrist).normalized();var palm:=(right_index-right_little).cross(center-wrist).normalized()
    print("GREETING_APEX shoulder=",shoulder," wrist=",wrist," palm=",palm," up=",up)
    ck(wrist.y>shoulder.y+.075 and wrist.x<-.30 and wrist.z>shoulder.z,"raised right hand beside, not inside, face")
    ck(up.dot(Vector3.UP)>.77 and palm.dot(Vector3.BACK)>.72,"hand faces forward with fingertips up in the original skeleton frame")
    ck(loc(apex,sk,"finger3-3.R").y>center.y+.025 and loc(apex,sk,"finger5-3.R").y>right_little.y+.012,"visible extended fingers rather than a folded fist")
    var left:=sample(player,WAVE,1.16,sk)
    var right:=sample(player,WAVE,1.53,sk)
    var travel:=absf(loc(left,sk,"finger3-3.R").x-loc(right,sk,"finger3-3.R").x)
    print("GREETING_SWING fingertip horizontal range=",travel)
    ck(travel>.025,"measurable side-to-side motion at the fingertips")
    var fixed:=true;var finite:=true
    for j in 19:
        var pose:=sample(player,WAVE,a.length*j/19.,sk)
        for i in sk.get_bone_count():
            var b:=sk.get_bone_name(i);var transform:Transform3D=pose[i]
            finite=finite and transform.is_finite() and absf(transform.basis.determinant()-1.0)<.01
            if b in ["pelvis","foot.L","foot.R","wrist.L","lowerarm01.L","upperleg01.R","upperleg01.L"]:
                fixed=fixed and transform.is_equal_approx(baseline[i])
    ck(fixed,"feet, pelvis and opposite arm do not drift")
    ck(finite,"all sampled native bones have finite, unit-scale transforms")
    # Measure full motion, not merely the held poses in the QA illustration.
    var last:=start
    var greatest_tip_step:=0.0
    var greatest_joint_turn:=0.0
    for frame in range(1,97):
        var pose:=sample(player,WAVE,minf(a.length-.000001,a.length*frame/96.),sk)
        greatest_tip_step=maxf(greatest_tip_step,loc(pose,sk,"finger3-3.R").distance_to(loc(last,sk,"finger3-3.R")))
        for name in ["upperarm01.R","lowerarm01.R","wrist.R","finger3-1.R"]:
            var joint:=sk.find_bone(name)
            var q0:Quaternion=(last[joint] as Transform3D).basis.get_rotation_quaternion()
            var q1:Quaternion=(pose[joint] as Transform3D).basis.get_rotation_quaternion()
            greatest_joint_turn=maxf(greatest_joint_turn,q0.angle_to(q1))
        last=pose
    print("GREETING_CONTINUITY max_30hz_tip_step=",greatest_tip_step," joint_degrees=",rad_to_deg(greatest_joint_turn))
    ck(greatest_tip_step<.125,"no sudden fingertip jump during lift, sway or return")
    ck(greatest_joint_turn<deg_to_rad(22),"no abrupt limb-axis flip over 96 consecutive intervals")
    var end:=sample(player,WAVE,a.length-.000001,sk)
    ck(same(end,baseline),"exact neutral rest restored at end")
    var sibling:=Actor.new();add_child(sibling)
    ck(not sibling.animation_player.has_animation(WAVE) and sibling.current_clip==sibling.initial_clip,"ordinary actors do not install or autoplay the optional clip")
    var another=Lab.instantiate();add_child(another)
    ck(another.actor.animation_player.get_animation(WAVE)!=a and another.actor.current_clip==another.actor.initial_clip,"independent second viewer and no default autoplay")
    another.free()
    sibling.free()
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        for frame in [["hello-rest",0.0],["hello-left",1.16],["hello-right",1.53]]:
            sample(player,WAVE,frame[1],sk)
            # Real skinning export, same review pipeline as neutral idle.
            var receipt:=Exporter.save_visible_pose(self,actor,args[0].path_join(frame[0]+".glb"))
            ck(receipt.get("ok",false) and receipt.get("count",0)==9,"native visible-rig export "+frame[0])
    await key(KEY_N);await key(KEY_H)
    player.seek(a.length-.03,true);player.advance(.06)
    await get_tree().process_frame
    ck(actor.current_clip==REST and player.current_animation==REST,"one-shot automatically returns to the unarmed breathing loop")
    await key(KEY_H);await key(KEY_N)
    ck(actor.current_clip==REST,"another selection can interrupt a greeting")
    lab.free();finish()
func finish()->void:
    print("[GREETING-STUDY] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
