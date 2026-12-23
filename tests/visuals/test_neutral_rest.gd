extends Node
## Actual V2 character art viewer, original rig and signed baked clips untouched.
const LabScene := preload("res://scenes/labs/character_v2_lab.tscn")
const Actor := preload("res://scripts/characters/v2/character_v2.gd")
const NeutralIdle := preload("res://scripts/characters/v2/neutral_idle_study.gd")
const ReviewExport := preload("res://tests/visuals/neutral_rest_review_export.gd")
var checks := 0
var failed := 0

func _ready() -> void:
    _run.call_deferred()

func _ok(value: bool,label: String) -> void:
    checks+=1
    if not value:
        failed+=1
        print("NEUTRAL_REST_FAIL ",label)

func _snapshot(sk: Skeleton3D) -> Array[Transform3D]:
    sk.force_update_all_bone_transforms()
    var result: Array[Transform3D]=[]
    for i in sk.get_bone_count():result.append(sk.get_bone_global_pose(i))
    return result

func _equal(a: Array[Transform3D],b: Array[Transform3D]) -> bool:
    if a.size()!=b.size():return false
    for i in a.size():
        if not a[i].is_equal_approx(b[i]):return false
    return true

func _finite_pose(sk: Skeleton3D) -> bool:
    for i in sk.get_bone_count():
        var q:=sk.get_bone_pose_rotation(i)
        if not q.is_finite() or absf(q.length()-1.0)>.001: return false
        if not sk.get_bone_pose_position(i).is_finite(): return false
        if not sk.get_bone_pose_scale(i).is_equal_approx(sk.get_bone_rest(i).basis.get_scale()):
            return false
    return true

func _export_pose(actor: Node3D,path: String) -> void:
    var group:=Node3D.new()
    group.name="NeutralRestReview"
    add_child(group)
    for item: MeshInstance3D in actor.meshes:
        if not item.is_visible_in_tree():continue
        var result:=ReviewExport.bake(item,actor.skeleton)
        if not result.ok:
            push_error("Neutral art export failed: "+str(item.name)+": "+str(result.error))
            failed+=1
            continue
        var baked: ArrayMesh=result.mesh
        print("NEUTRAL_REVIEW_BIND ",item.name," rest_error_m=",result.rest_error)
        var piece:=MeshInstance3D.new()
        piece.name=item.name
        piece.mesh=baked
        group.add_child(piece)
        piece.global_transform=item.global_transform
        for i in baked.get_surface_count():
            piece.set_surface_override_material(i,item.get_active_material(i))
    var doc:=GLTFDocument.new()
    var state:=GLTFState.new()
    var err:=doc.append_from_scene(group,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    if err!=OK:
        push_error("Neutral pose export failed: "+error_string(err))
        failed+=1
    group.free()

func _run() -> void:
    var lab:=LabScene.instantiate()
    add_child(lab)
    await get_tree().process_frame
    var actor: Node3D=lab.actor
    _ok(actor!=null and actor.load_failure.is_empty(),"actual character art rig loaded")
    if actor==null or not actor.load_failure.is_empty():
        get_tree().quit(1);return
    var player: AnimationPlayer=actor.animation_player
    var sk: Skeleton3D=actor.skeleton
    var names: Array=actor.manifest.clips
    _ok(names.size()==9 and names.all(func(name)->bool:return player.has_animation(name)),
        "all nine original clips remain present")
    _ok(actor.current_clip==actor.initial_clip,"original initial clip unchanged")
    var button:=lab.find_child("NeutralRest",true,false) as Button
    _ok(button!=null and button.focus_mode==Control.FOCUS_ALL and not button.disabled,
        "focusable real neutral-rest control")
    _ok(player.has_animation(NeutralIdle.CLIP),"separate neutral AnimationPlayer library")
    if not player.has_animation(NeutralIdle.CLIP):
        print("[NEUTRAL-REST] checks=%d failed=%d"%[checks,failed])
        get_tree().quit(1);return
    var animation:=player.get_animation(NeutralIdle.CLIP)
    _ok(animation.length==NeutralIdle.LENGTH and animation.loop_mode==Animation.LOOP_LINEAR,
        "4.2-second breathing loop is explicitly authored")
    _ok(animation.get_track_count()==sk.get_bone_count()*3,"all rig pose components specified in the separate clip")
    var key:=InputEventKey.new()
    key.pressed=true
    key.keycode=KEY_N
    lab._unhandled_input(key)
    _ok(actor.current_clip==NeutralIdle.CLIP and not lab.paused,"N selects the real neutral clip")
    # Wait for animation time rather than wall time (headless can run several
    # process frames before the AnimationPlayer has advanced the blend).
    for i in 90:
        if player.current_animation_position>=.18:break
        await get_tree().process_frame
    var wrist_idx:=sk.find_bone("wrist.L")
    sk.force_update_all_bone_transforms()
    print("NEUTRAL_UI_STATE ",player.current_animation," t=",player.current_animation_position,
        " wrist=",sk.get_bone_global_pose(wrist_idx).origin," button=",button.get_global_rect())
    _ok(player.current_animation==NeutralIdle.CLIP and player.current_animation_position>=.18 and
        sk.get_bone_global_pose(wrist_idx).origin.y<.98,
        "actual UI blend reaches the lowered-arm idle while playing")
    _ok(button!=null and lab.get_viewport().get_visible_rect().encloses(button.get_global_rect()),
        "neutral-rest button fits the real lab canvas")
    _ok(not button.get_global_rect().intersects(lab._framing_button.get_global_rect()) and
        not button.get_global_rect().intersects(lab._blink_button.get_global_rect()),
        "neutral-rest does not overlap either portrait control")
    button.grab_focus()
    _ok(lab.get_viewport().gui_get_focus_owner()==button,"neutral-rest can receive keyboard focus")
    button.release_focus()
    _ok(actor.meshes.all(func(m: MeshInstance3D)->bool:
        return not m.visible if str(m.name).begins_with("TrainingRifle") or str(m.name).begins_with("Cuffs") else true),
        "neutral art study shows no held props")
    # Finish the selection blend before sampling this animation on its own.
    actor.play_study_clip(str(NeutralIdle.CLIP),0.0)
    player.advance(0.0)
    player.seek(0.0,true)
    var low:=_snapshot(sk)
    var head:=sk.find_bone("head")
    var wrist_l:=sk.find_bone("wrist.L")
    var wrist_r:=sk.find_bone("wrist.R")
    var foot_l:=sk.find_bone("foot.L")
    var foot_r:=sk.find_bone("foot.R")
    var pelvis:=sk.find_bone("pelvis")
    _ok(low[wrist_l].origin.x>.28 and low[wrist_l].origin.x<.36 and
        low[wrist_r].origin.x<-.28 and low[wrist_r].origin.x>-.36 and
        low[wrist_l].origin.y>.85 and low[wrist_l].origin.y<.98 and
        low[wrist_r].origin.y>.85 and low[wrist_r].origin.y<.98,
        "actual wrists rest beside the hips rather than in the previous pose")
    _ok(absf(low[wrist_l].origin.x+low[wrist_r].origin.x)<.0001 and
        absf(low[wrist_l].origin.y-low[wrist_r].origin.y)<.0001,
        "neutral arm placement symmetric")
    _ok(_finite_pose(sk),"finite rest pose with original scales")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:_export_pose(actor,args[0].path_join("neutral-rest.glb"))
    player.seek(1.05,true)
    var midway:=_snapshot(sk)
    player.seek(2.1,true)
    var high:=_snapshot(sk)
    _ok(high[head].origin.y-low[head].origin.y>.003 and high[head].origin.y-low[head].origin.y<.008,
        "gentle actual upper body lift, not whole-body translation")
    _ok(high[wrist_l].origin.y-low[wrist_l].origin.y>.003 and
        high[wrist_l].origin.y-low[wrist_l].origin.y<.009,
        "relaxed arms follow the breathing motion")
    _ok(midway[head].origin.y>low[head].origin.y and midway[head].origin.y<high[head].origin.y,
        "inhale evolves continuously between endpoints")
    _ok(low[foot_l].is_equal_approx(high[foot_l]) and low[foot_r].is_equal_approx(high[foot_r]) and
        low[pelvis].is_equal_approx(high[pelvis]),"both feet and pelvis remain authored and still")
    var legs_ok:=true
    for i in sk.get_bone_count():
        var name:=sk.get_bone_name(i)
        if name.begins_with("upperleg") or name.begins_with("lowerleg") or name.begins_with("toe"):
            legs_ok=legs_ok and low[i].is_equal_approx(high[i])
    _ok(legs_ok,"all leg and toe joints fixed during the breath")
    _ok(_finite_pose(sk),"finite inhale pose with preserved scales")
    print("NEUTRAL_REST_MOTION head_lift_mm=",(high[head].origin.y-low[head].origin.y)*1000,
        " wrist_lift_mm=",(high[wrist_l].origin.y-low[wrist_l].origin.y)*1000)
    if args.size()==1:_export_pose(actor,args[0].path_join("neutral-inhale.glb"))
    player.seek(3.15,true)
    var returning:=_snapshot(sk)
    _ok(_equal(returning,midway),"symmetric return breath")
    player.seek(NeutralIdle.LENGTH,true)
    _ok(_equal(_snapshot(sk),low),"all 164 bones close the loop")
    player.seek(.10,true)
    var just_after:=_snapshot(sk)
    player.seek(NeutralIdle.LENGTH-.10,true)
    _ok(_equal(just_after,_snapshot(sk)),"small intervals meet without a pose jump")

    player.seek(2.1,true)
    player.pause()
    lab.paused=true
    lab.set_portrait_view(true)
    var before_blink:=_snapshot(sk)
    var before_time:=player.current_animation_position
    lab._start_blink()
    lab._advance_blink(.09)
    _ok(lab._blink_shape>=0 and lab._blink_head.get_blend_shape_value(lab._blink_shape)>.9,
        "native eyelid expression remains available during neutral rest")
    _ok(player.current_animation_position==before_time and _equal(_snapshot(sk),before_blink),
        "manual blink does not move the paused neutral body")
    lab.set_portrait_view(false)
    _ok(lab._blink_head.get_blend_shape_value(lab._blink_shape)==0.0,"portrait exit restores open eyes")
    var second:=Actor.new()
    add_child(second)
    await get_tree().process_frame
    second.animation_player.pause()
    var other:=_snapshot(second.skeleton)
    var other_time:float=second.animation_player.current_animation_position
    player.seek(0,true)
    _ok(_equal(other,_snapshot(second.skeleton)) and
        other_time==second.animation_player.current_animation_position,"second actor does not receive this neutral pose")
    _ok(second.animation_player.get_animation(NeutralIdle.CLIP)!=animation,"per-instance neutral animation resources")
    second.free()
    var tiny:=Skeleton3D.new()
    tiny.add_bone("not_the_v2_rig")
    _ok(NeutralIdle.make_animation(tiny,NodePath("Skeleton3D"))==null,"incompatible rig rejected")
    tiny.free()
    lab.free()
    print("[NEUTRAL-REST] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
