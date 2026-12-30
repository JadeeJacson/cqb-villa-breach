extends "res://tests/character_v2_probe.gd"
const H=preload("res://scripts/characters/hold/hold_study.gd")
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var contract:Dictionary
func create_actor() -> Node3D:return H.new()
func local_point(name:String) -> Vector3:return S.point(actor.skeleton,name)
func joint_frames() -> Array[Transform3D]:
    var result:Array[Transform3D]=[]
    for i in actor.skeleton.get_bone_count():result.append(actor.skeleton.get_bone_global_pose(i))
    return result
func max_jump(before:Array[Transform3D]) -> float:
    var result:=0.0
    for i in before.size():result=maxf(result,before[i].origin.distance_to(actor.skeleton.get_bone_global_pose(i).origin))
    return result
func probe() -> void:
    actor=create_actor();add_child(actor)
    check("hold initializes without fallback",actor.load_failure.is_empty() and actor.hold_initialized)
    if not actor.load_failure.is_empty():finish();return
    actor.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    contract=JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/hold/prop-contract.json"))
    collect_ground_samples(actor.skeleton)
    check("one visible skeleton",descendants(actor,"Skeleton3D")==1)
    check("one visible AnimationPlayer",descendants(actor,"AnimationPlayer")==1)
    for clip:String in H.ARMED:
        var max_gap:=0.0;var max_angle:=0.0;var max_eye:=0.0;var min_relief:=INF
        for j in 31:
            actor.play_study_clip(clip,0.0)
            actor.animation_player.seek(actor.animation_player.get_animation("hold/"+clip).length*float(j)/30.0,true)
            actor.skeleton.force_update_all_bone_transforms()
            var right:Transform3D=actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist.R"))
            var actual:Transform3D=right.affine_inverse()*actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist.L"))
            max_gap=maxf(max_gap,actual.origin.distance_to(actor.support_grip.origin))
            max_angle=maxf(max_angle,rad_to_deg(actual.basis.get_rotation_quaternion().angle_to(actor.support_grip.basis.get_rotation_quaternion())))
            if clip in ["aim_idle","crouch_aim"]:
                var v:Array=contract.sight_rear;var rear:Vector3=right*Vector3(v[0],v[1],v[2])
                v=contract.sight_front;var front:Vector3=right*Vector3(v[0],v[1],v[2])
                var axis:Vector3=(front-rear).normalized();var eye:=local_point("eye.R")
                max_eye=maxf(max_eye,(eye-rear).cross(axis).length())
                min_relief=minf(min_relief,(rear-eye).dot(axis))
        print("HOLD_CONTACT ",clip," grip_m=",max_gap," angle_deg=",max_angle," eye_axis_m=",max_eye," relief_m=",min_relief)
        check(clip+" common two-hand frame across 31 samples",max_gap<.003 and max_angle<.5)
        if clip in ["aim_idle","crouch_aim"]:
            check(clip+" anatomical right eye within 6mm reference sight axis",max_eye<.006)
            check(clip+" eye remains behind reference optic",min_relief>.05 and min_relief<.22)
    for pair:Array in [["ready_idle","aim_idle"],["aim_idle","ready_idle"],["ready_idle","crouch_ready"],["crouch_ready","ready_idle"],["crouch_ready","crouch_aim"],["crouch_aim","aim_idle"],["aim_idle","crouch_aim"],["crouch_ready","crouch_walk"],["crouch_walk","crouch_ready"],["ready_idle","walk_ready"],["walk_ready","ready_idle"]]:
        actor.play_study_clip(pair[0],0.0);actor.animation_player.advance(.173);actor.skeleton.force_update_all_bone_transforms()
        var before:=joint_frames()
        check(str(pair)+" request accepted",actor.request_armed_state(pair[1],.32))
        check(str(pair)+" no immediate visible-pose teleport",max_jump(before)<.0002)
        var max_gap:=0.0;var max_angle:=0.0;var min_ground:=INF;var max_step:=0.0;var finite:=true
        var frames:=0
        for j in 48:
            var previous:=joint_frames()
            actor.animation_player.advance(1.0/120.0);actor.skeleton.force_update_all_bone_transforms();frames+=1
            max_step=maxf(max_step,max_jump(previous))
            var r:Transform3D=actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist.R"))
            var l:Transform3D=r.affine_inverse()*actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist.L"))
            max_gap=maxf(max_gap,l.origin.distance_to(actor.support_grip.origin))
            max_angle=maxf(max_angle,rad_to_deg(l.basis.get_rotation_quaternion().angle_to(actor.support_grip.basis.get_rotation_quaternion())))
            min_ground=minf(min_ground,ground_minimum("boot",actor.skeleton))
            for i in actor.skeleton.get_bone_count():finite=finite and actor.skeleton.get_bone_global_pose(i).origin.is_finite()
            if not actor.transitioning:break
        print("HOLD_BRIDGE ",pair," samples=",frames," grip_m=",max_gap," grip_deg=",max_angle," ground_m=",min_ground," max_bone_step_m=",max_step," prepare_usec=",actor.last_prepare_usec," solve_error_m=",actor.last_bridge_error_m)
        check(str(pair)+" finite and completes",finite and not actor.transitioning and actor.current_clip==pair[1])
        check(str(pair)+" support hand stays locked between baked keys",max_gap<.003 and max_angle<.5)
        check(str(pair)+" skinned boots above floor",min_ground>=-.006)
        check(str(pair)+" no single-sample skeletal teleport",max_step<.06)
        check(str(pair)+" detached solver target error bounded",actor.last_bridge_error_m<.002)
    actor.play_study_clip("ready_idle",0.0);actor.request_armed_state("aim_idle",.32);actor.animation_player.advance(.11);actor.skeleton.force_update_all_bone_transforms()
    var interrupted:=joint_frames()
    check("mid-transition retarget accepted",actor.request_armed_state("crouch_ready",.32))
    check("retarget snapshots actual visible pose",max_jump(interrupted)<.0002)
    actor.animation_player.advance(.4);actor.skeleton.force_update_all_bone_transforms()
    check("interrupted transition completes latest target",not actor.transitioning and actor.current_clip=="crouch_ready")
    check("bridge resources bounded to one prepared animation",actor.animation_player.get_animation_library("bridge").get_animation_list().size()==1)
    var previous_clip:String=actor.current_clip
    check("unknown target rejected",not actor.request_armed_state("missing"))
    check("nonfinite duration rejected",not actor.request_armed_state("aim_idle",INF))
    check("negative duration rejected",not actor.request_armed_state("aim_idle",-.1))
    check("unarmed transition not falsely advertised",not actor.request_armed_state("cuffed_idle"))
    check("invalid requests keep state",actor.current_clip==previous_clip)
    for clip:String in ["kneel_hands_up","cuffed_idle"]:
        check(clip+" explicit diagnostic cut accepted",actor.play_study_clip(clip,0.0))
        actor.skeleton.force_update_all_bone_transforms()
        check(clip+" hides rifle",not actor.weapon_meshes[0].visible)
    actor.queue_free();await get_tree().process_frame;finish()
func finish() -> void:
    print("HOLD_TRANSITION_DONE checks=%d failures=%d"%[checks,failures])
    get_tree().quit(0 if failures==0 else 1)
