extends Node
## Imported real mesh + imported Skin bind table; not bone-only contact tests.
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
var actor: Node3D
var checks := 0
var failures := 0
var vertices: Array[Dictionary] = []
var initial: Array[Vector3] = []
var rows: Array[Dictionary] = []

func check(label: String, passed: bool) -> void:
    checks += 1
    if not passed:
        failures += 1
        print("STAND_CROUCH_FAIL ", label)

func _ready() -> void:
    actor = Actor.new()
    actor.asset_root = "res://assets/characters/v2_stand_crouch/"
    actor.initial_clip = "stand_to_crouch"
    add_child(actor)
    await get_tree().process_frame
    check("load succeeded", actor.load_failure.is_empty())
    if not actor.load_failure.is_empty():
        finish()
        return
    check("one skeleton", actor.skeleton.get_bone_count() == 164)
    check("nine modules", actor.manifest["modules"].size() == 9)
    check("only standing clip", actor.manifest["clips"].size()==2 and "stand_to_crouch" in actor.manifest["clips"] and "crouch_to_stand" in actor.manifest["clips"])
    var clip: Animation = actor.animation_player.get_animation("stand_to_crouch")
    check("two second descent", absf(clip.length-2.0) < 0.001)
    check("two second ascent", absf(actor.animation_player.get_animation("crouch_to_stand").length-2.0)<0.001)
    actor.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for name in ["stand_to_crouch","crouch_to_stand"]:
        actor.animation_player.get_animation(name).loop_mode=Animation.LOOP_NONE
    for mesh: MeshInstance3D in actor.meshes:
        if not String(mesh.name).begins_with("Equipment_BoneBound"): continue
        for surface in mesh.mesh.get_surface_count():
            var arrays: Array = mesh.mesh.surface_get_arrays(surface)
            var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
            var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
            var influence_count := bones.size()/points.size()
            for i in points.size():
                if points[i].y > 0.24: continue
                var amount := 0.0
                var side := ""
                var mapping: Array[int] = []
                var binds: Array[Transform3D] = []
                var vertex_weights: Array[float] = []
                for j in influence_count:
                    var bind: int = bones[i*influence_count+j]
                    var name: String = mesh.skin.get_bind_name(bind)
                    var bone: int = actor.skeleton.find_bone(name) if not name.is_empty() else mesh.skin.get_bind_bone(bind)
                    var bone_name: String = actor.skeleton.get_bone_name(bone)
                    var weight: float = weights[i*influence_count+j]
                    if bone_name.begins_with("foot.") or bone_name.begins_with("toe") or bone_name.begins_with("lowerleg"):
                        amount += weight
                        if weight > 0.01: side = "L" if bone_name.ends_with(".L") else "R"
                    mapping.append(bone)
                    binds.append(mesh.skin.get_bind_pose(bind))
                    vertex_weights.append(weight)
                if amount > 0.99:
                    vertices.append({"mesh":mesh,"point":points[i],"bones":mapping,"binds":binds,
                        "weights":vertex_weights,"support":points[i].y <= 0.00201,"side":side})
    var supports := {"L":0,"R":0}
    for vertex in vertices:
        if vertex["support"]: supports[vertex["side"]] += 1
    print("FOOT_IMPORTED_VERTICES ", vertices.size(), " supports=", supports)
    check("actual footwear vertices present", vertices.size() >= 1008)
    check("both full bottom support regions", supports["L"] >= 10 and supports["R"] >= 10)
    if vertices.is_empty():
        finish()
        return
    actor.animation_player.pause()
    var previous: Array[Vector3] = []
    var first_bones: Array[Transform3D] = []
    var start_pelvis := Vector3.ZERO
    var max_drop := 0.0
    var min_x := INF
    var max_x := -INF
    var sample_count := 481
    var sample_rate := 60.0
    var previous_bones: Array[Transform3D]=[]
    var max_hand_step:=0.0
    var max_bone_step:=0.0
    var maximum_join_motion:=0.0
    var low_knees: Dictionary={}
    for sample_index in sample_count:
        var time := sample_index/sample_rate
        var phase:=fmod(time,4.0)
        var name:="stand_to_crouch" if phase<=2.0 else "crouch_to_stand"
        actor.animation_player.play(name,0.0)
        actor.animation_player.pause()
        actor.animation_player.seek(phase if phase<=2.0 else phase-2.0,true)
        actor.skeleton.force_update_all_bone_transforms()
        await get_tree().process_frame
        var points := skinned_points()
        var body: Array[Transform3D]=[]
        for bone in 164:body.append(actor.skeleton.get_bone_global_pose(bone))
        var hand_step:=0.0
        var bone_step:=0.0
        if not previous_bones.is_empty():
            for bone in 164:bone_step=maxf(bone_step,body[bone].origin.distance_to(previous_bones[bone].origin))
            for side in ["L","R"]:
                var index:int=actor.skeleton.find_bone("wrist."+side)
                hand_step=maxf(hand_step,body[index].origin.distance_to(previous_bones[index].origin))
        max_hand_step=maxf(max_hand_step,hand_step)
        max_bone_step=maxf(max_bone_step,bone_step)
        check("sample %d actual wrist path"%sample_index,hand_step<=0.030)
        check("sample %d all bonepoint path"%sample_index,bone_step<=0.030)
        if sample_index%120 in [0,1]:maximum_join_motion=maxf(maximum_join_motion,bone_step)
        if sample_index==120:
            for side in ["L","R"]:
                var hip:Vector3=body[actor.skeleton.find_bone("upperleg01."+side)].origin
                var knee:Vector3=body[actor.skeleton.find_bone("lowerleg01."+side)].origin
                var ankle:Vector3=body[actor.skeleton.find_bone("foot."+side)].origin
                low_knees[side]={"bend_degrees":rad_to_deg((knee-hip).angle_to(ankle-knee)),"height_m":knee.y}
                check("low knee "+side,low_knees[side]["bend_degrees"]>=45 and low_knees[side]["bend_degrees"]<=130 and knee.y>0.15)
        previous_bones.assign(body)
        if sample_index==0:
            initial.assign(points)
            for bone in 164: first_bones.append(actor.skeleton.get_bone_global_pose(bone))
            start_pelvis = actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("pelvis")).origin
        var pelvis: Vector3 = actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("pelvis")).origin
        max_drop = maxf(max_drop,start_pelvis.y-pelvis.y)
        min_x = minf(min_x,pelvis.x)
        max_x = maxf(max_x,pelvis.x)
        var maximum_seam:=0.0
        for side in ["L","R"]:
            var shin:int=actor.skeleton.find_bone("lowerleg02."+side)
            var foot:int=actor.skeleton.find_bone("foot."+side)
            var rest_offset:Vector3=actor.skeleton.get_bone_global_rest(shin).affine_inverse()*actor.skeleton.get_bone_global_rest(foot).origin
            var seam:float=(body[shin]*rest_offset).distance_to(body[foot].origin)
            maximum_seam=maxf(maximum_seam,seam)
            check("sample%d leg seam%s"%[sample_index,side],seam<=0.006)
        var minimum_height := INF
        var gap := -INF
        var drift := 0.0
        var step := 0.0
        for i in points.size():
            minimum_height = minf(minimum_height,points[i].y)
            if vertices[i]["support"]:
                gap = maxf(gap,points[i].y)
                drift = maxf(drift,Vector2(points[i].x-initial[i].x,points[i].z-initial[i].z).length())
            if not previous.is_empty(): step = maxf(step,points[i].distance_to(previous[i]))
        check("sample %d shoe penetration" % sample_index, minimum_height >= -0.001)
        check("sample %d support gap" % sample_index, gap <= 0.002)
        check("sample %d support drift" % sample_index, drift <= 0.002)
        check("sample %d vertex step" % sample_index, step <= 0.020)
        rows.append({"time_s":time,"clip":name,"maximum_leg_seam_m":maximum_seam,"wrist_step_m":hand_step,"bonepoint_step_m":bone_step,"minimum_footwear_height_m":minimum_height,
            "maximum_support_gap_m":gap,"maximum_support_drift_m":drift,"maximum_vertex_step_m":step})
        previous.assign(points)
    check("real crouching pelvis height",max_drop>=0.25 and max_drop<=0.32)
    check("near-join motion <=3mm per1/60s",maximum_join_motion<=0.003)
    for pair in [["stand_to_crouch","crouch_to_stand"],["crouch_to_stand","stand_to_crouch"]]:
        var endpoint:=pose_at(pair[0],2.0)
        var next_start:=pose_at(pair[1],0.0)
        for bone in 164:
            check("join %s bone%d position"%[pair[0],bone],endpoint[bone].origin.distance_to(next_start[bone].origin)<=0.0001)
            check("join %s bone%d rotation"%[pair[0],bone],rotation_distance(endpoint[bone],next_start[bone])<=0.0001)
    # Restore standing start before old loop and geometry adversaries.
    pose_at("stand_to_crouch",0.0)
    var loop_error := 0.0
    for bone in 164:
        var pose: Transform3D = actor.skeleton.get_bone_global_pose(bone)
        loop_error = maxf(loop_error,pose.origin.distance_to(first_bones[bone].origin))
        check("loop bone %d position" % bone, pose.origin.distance_to(first_bones[bone].origin) <= 0.0001)
        # acos(dot(q,q)) can spuriously report ~0.001 rad for the SAME float32
        # quaternion. Chord distance avoids cancellation without loosening angle.
        var q := pose.basis.get_rotation_quaternion().normalized()
        var r := first_bones[bone].basis.get_rotation_quaternion().normalized()
        var qv := Vector4(q.x,q.y,q.z,q.w)
        var rv := Vector4(r.x,r.y,r.z,r.w)
        var chord := minf((qv-rv).length(),(qv+rv).length())
        check("loop bone %d rotation" % bone, 4.0*asin(minf(1.0,chord/2.0)) <= 0.0001)
    # Independent world-space skinned-vertex negatives, not changed report thresholds.
    actor.position.y = -0.010
    var penetrating := skinned_points()
    check("penetration fixture rejected", penetrating.any(func(v: Vector3) -> bool: return v.y < -0.001))
    actor.position = Vector3(0.010,0,0)
    var sliding := skinned_points()
    var negative_drift := 0.0
    for i in sliding.size():
        if vertices[i]["support"]: negative_drift = maxf(negative_drift,Vector2(sliding[i].x-initial[i].x,sliding[i].z-initial[i].z).length())
    check("slide fixture rejected", negative_drift > 0.002)
    actor.position = Vector3.ZERO
    var report_path := OS.get_environment("CQB_CROUCH_REPORT")
    if not report_path.is_empty():
        var file := FileAccess.open(report_path,FileAccess.WRITE)
        file.store_string(JSON.stringify({"checks":checks,"failures":failures,"samples":sample_count,
            "footwear_vertices":vertices.size(),"supports":supports,"maximum_pelvis_drop_m":max_drop,
            "pelvis_lateral_range_m":max_x-min_x,"maximum_loop_position_error_m":loop_error,"max_hand_step_m":max_hand_step,"max_bonepoint_step_m":max_bone_step,"maximum_join_motion_m":maximum_join_motion,"low_knees":low_knees,"rows":rows},"  "))
    finish()

func skinned_points() -> Array[Vector3]:
    var points: Array[Vector3] = []
    var poses: Array[Transform3D] = []
    for bone in actor.skeleton.get_bone_count(): poses.append(actor.skeleton.get_bone_global_pose(bone))
    for vertex in vertices:
        var point := Vector3.ZERO
        for j in vertex["bones"].size():
            point += (poses[vertex["bones"][j]] * vertex["binds"][j] * vertex["point"]) * vertex["weights"][j]
        points.append(vertex["mesh"].global_transform * point)
    return points

func finish() -> void:
    print("CHARACTER_V2_STAND_CROUCH_DONE checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)

func pose_at(name:String,time:float)->Array[Transform3D]:
    actor.animation_player.play(name,0.0)
    actor.animation_player.pause()
    actor.animation_player.seek(time,true)
    actor.skeleton.force_update_all_bone_transforms()
    var result:Array[Transform3D]=[]
    for bone in 164:result.append(actor.skeleton.get_bone_global_pose(bone))
    return result

func rotation_distance(a:Transform3D,b:Transform3D)->float:
    var q:=a.basis.get_rotation_quaternion().normalized()
    var r:=b.basis.get_rotation_quaternion().normalized()
    var u:=Vector4(q.x,q.y,q.z,q.w)
    var v:=Vector4(r.x,r.y,r.z,r.w)
    return 4.0*asin(minf(1.0,minf((u-v).length(),(u+v).length())/2.0))
