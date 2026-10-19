extends SceneTree
## Deterministic Godot pose authoring. Writes standard Animation resources, never edits input clips.
const InputActor=preload("res://scripts/characters/hold/hold_input.gd")
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const OUT="res://assets/characters/hold/"
var failures:=0
var report:Dictionary={"clips":[],"failures":0,"fps":30,"production_actor_replaced":false}
func _initialize() -> void:call_deferred("run")
func matrix(rows: Array) -> Transform3D:
    return Transform3D(Basis(Vector3(rows[0][0],rows[1][0],rows[2][0]),Vector3(rows[0][1],rows[1][1],rows[2][1]),Vector3(rows[0][2],rows[1][2],rows[2][2])),Vector3(rows[0][3],rows[1][3],rows[2][3]))
func vector(values: Array) -> Vector3:return Vector3(values[0],values[1],values[2])
func run() -> void:
    var actor:=InputActor.new();root.add_child(actor)
    if not actor.load_failure.is_empty():quit(1);return
    var sk:Skeleton3D=actor.skeleton
    var metadata:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OUT+"prop-contract.json"))
    var wrist:=matrix(metadata.reference_wrist_matrix)
    wrist.origin+=Vector3(.06,.005,-.04)
    var grip:=matrix(metadata.support_in_primary)
    var rest_shoulder:=vector(metadata.reference_shoulder)
    var affected:PackedStringArray=["upperarm01.R","lowerarm01.R","wrist.R","upperarm01.L","lowerarm01.L","wrist.L","neck01","head"]
    var manifest:Dictionary={"schema_version":1,"sample_fps":30,"clips":{},"source_primary_sha256":actor.manifest.modules[0].sha256,"reference_contract_sha256":FileAccess.get_sha256(OUT+"prop-contract.json")}
    for clip:String in ["ready_idle","aim_idle","walk_ready","crouch_ready","crouch_walk","look_scan","crouch_aim"]:
        var original:String="crouch_ready" if clip=="crouch_aim" else clip
        var source:Animation=actor.animation_player.get_animation(original)
        var animation:Animation=source.duplicate(true)
        var tracks:Dictionary={}
        for i in range(animation.get_track_count()-1,-1,-1):
            if animation.track_get_type(i)==Animation.TYPE_ROTATION_3D and String(animation.track_get_path(i).get_subname(0)) in affected:animation.remove_track(i)
        for name:String in affected:
            var t:=animation.add_track(Animation.TYPE_ROTATION_3D)
            animation.track_set_path(t,NodePath("CQB_CharacterRig/Skeleton3D:"+name));tracks[name]=t
        var samples:=roundi(source.length*30)+1
        var max_arm_error:=0.0
        var max_eye_error:=0.0
        var max_wrist_angle:=0.0
        for j in samples:
            var time:=source.length*float(j)/float(samples-1)
            actor.play_study_clip(original,0.0);actor.animation_player.seek(time,true);actor.animation_player.pause();sk.force_update_all_bone_transforms()
            var desired:=wrist
            desired.origin+=S.point(sk,"shoulder01.R")-rest_shoulder
            if clip=="crouch_aim":desired.origin.y+=.014
            var pivot:Vector3=desired*vector(metadata.butt)
            if clip not in ["aim_idle","crouch_aim"]:
                var drop:=Basis(Vector3.RIGHT,deg_to_rad(20.0))
                desired=Transform3D(drop*desired.basis,pivot+drop*(desired.origin-pivot))
            var right_error:=S.arm(sk,"R",desired,S.point(sk,"upperarm01.R")+Vector3(-.35,-.045,-.05))
            var left_error:=S.arm(sk,"L",desired*grip,S.point(sk,"upperarm01.L")+Vector3(.15,-.25,.12))
            max_arm_error=maxf(max_arm_error,maxf(right_error,left_error))
            if clip in ["aim_idle","crouch_aim"]:
                var head:Dictionary=S.fit_head(sk,desired*vector(metadata.sight_rear),matrix(metadata.reference_head_matrix).basis)
                max_eye_error=maxf(max_eye_error,head.eye_axis_error_m)
                if j==0:print("HEAD_DIAG ",clip," fit ",head," eye ",S.point(sk,"eye.R")," sight ",desired*vector(metadata.sight_rear))
            for side:String in ["L","R"]:
                var p:=S.point(sk,"wrist."+side)
                var angle:=rad_to_deg((p-S.point(sk,"lowerarm01."+side)).angle_to(S.point(sk,"finger3-1."+side)-p))
                max_wrist_angle=maxf(max_wrist_angle,angle)
            for name:String in affected:animation.rotation_track_insert_key(tracks[name],time,sk.get_bone_pose_rotation(sk.find_bone(name)))
        animation.resource_name=clip
        var path:=OUT+clip+".tres"
        var saved:=ResourceSaver.save(animation,path)
        var ok:=saved==OK and max_arm_error<0.0005 and max_eye_error<0.006 and max_wrist_angle<95.0
        if not ok:failures+=1
        report.clips.append({"name":clip,"samples":samples,"max_arm_target_error_m":max_arm_error,"max_eye_axis_error_m":max_eye_error,"max_wrist_turn_deg":max_wrist_angle,"passed":ok})
        manifest.clips[clip]={"path":clip+".tres","sha256":FileAccess.get_sha256(path),"source":original}
        print("HOLD_BAKE ",JSON.stringify(report.clips[-1]))
    var file:=FileAccess.open(OUT+"animations.json",FileAccess.WRITE);file.store_string(JSON.stringify(manifest,"  "));file.close()
    report.failures=failures
    file=FileAccess.open(OUT+"bake-report.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"  "));file.close()
    actor.free()
    print("HOLD_BAKE_DONE clips=7 failures=",failures)
    quit(0 if failures==0 else 1)
