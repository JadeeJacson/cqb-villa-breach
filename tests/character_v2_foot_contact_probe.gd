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
        print("FOOT_CONTACT_FAIL ", label)

func _ready() -> void:
    actor = Actor.new()
    actor.asset_root = "res://assets/characters/v2_foot_contact/"
    actor.initial_clip = "standing_weight_shift"
    add_child(actor)
    await get_tree().process_frame
    check("load succeeded", actor.load_failure.is_empty())
    if not actor.load_failure.is_empty():
        finish()
        return
    check("one skeleton", actor.skeleton.get_bone_count() == 164)
    check("nine modules", actor.manifest["modules"].size() == 9)
    check("only standing clip", actor.manifest["clips"] == ["standing_weight_shift"])
    var clip: Animation = actor.animation_player.get_animation("standing_weight_shift")
    check("four second duration", absf(clip.length-4.0) < 0.001)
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
    var sample_count := 481 if OS.get_environment("CQB_CONTACT_TWO_CYCLES")=="1" else 193
    var sample_rate := 60.0 if sample_count==481 else 48.0
    for sample_index in sample_count:
        var time := sample_index/sample_rate
        actor.animation_player.seek(time,true)
        actor.skeleton.force_update_all_bone_transforms()
        await get_tree().process_frame
        var points := skinned_points()
        if sample_index==0:
            initial.assign(points)
            for bone in 164: first_bones.append(actor.skeleton.get_bone_global_pose(bone))
            start_pelvis = actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("pelvis")).origin
        var pelvis: Vector3 = actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("pelvis")).origin
        max_drop = maxf(max_drop,start_pelvis.y-pelvis.y)
        min_x = minf(min_x,pelvis.x)
        max_x = maxf(max_x,pelvis.x)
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
        rows.append({"time_s":time,"minimum_footwear_height_m":minimum_height,
            "maximum_support_gap_m":gap,"maximum_support_drift_m":drift,"maximum_vertex_step_m":step})
        previous.assign(points)
    check("real mild knee flexion", max_drop >= 0.04 and max_drop <= 0.05)
    check("real left/right weight shift", max_x-min_x >= 0.045 and max_x-min_x <= 0.055)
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
    var report_path := OS.get_environment("CQB_CONTACT_REPORT")
    if not report_path.is_empty():
        var file := FileAccess.open(report_path,FileAccess.WRITE)
        file.store_string(JSON.stringify({"checks":checks,"failures":failures,"samples":sample_count,
            "footwear_vertices":vertices.size(),"supports":supports,"maximum_pelvis_drop_m":max_drop,
            "pelvis_lateral_range_m":max_x-min_x,"maximum_loop_position_error_m":loop_error,"rows":rows},"  "))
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
    print("CHARACTER_V2_FOOT_CONTACT_DONE checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
