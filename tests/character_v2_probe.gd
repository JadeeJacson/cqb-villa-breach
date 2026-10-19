extends Node
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
var checks := 0
var failures := 0
var actor: Node3D
var ground_samples: Array[Dictionary] = []
func check(label: String, result: bool) -> void:
    checks += 1
    if not result: failures += 1
    print("%s %s" % ["PASS" if result else "FAIL", label])
func _ready() -> void:
    call_deferred("probe")
func descendants(node: Node, type_name: String) -> int:
    var result := 1 if node.is_class(type_name) else 0
    for child in node.get_children(): result += descendants(child, type_name)
    return result
func sample(clip: String, seconds: float) -> void:
    actor.play_study_clip(clip, 0.0)
    actor.animation_player.seek(seconds, true)
    actor.animation_player.pause()
    actor.skeleton.force_update_all_bone_transforms()
func bind_bone(skin: Skin, index: int, sk: Skeleton3D) -> int:
    var name := skin.get_bind_name(index)
    return sk.find_bone(name) if not name.is_empty() else skin.get_bind_bone(index)
func collect_ground_samples(sk: Skeleton3D) -> void:
    for mesh: MeshInstance3D in actor.meshes:
        if not String(mesh.name).begins_with("Equipment_BoneBound"): continue
        for surface in mesh.mesh.get_surface_count():
            var arrays := mesh.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
            var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
            for v in vertices.size():
                var foot_weight := 0.0
                var knee_weight := 0.0
                for j in 4:
                    var k := v*4+j
                    var bone := bind_bone(mesh.skin,binds[k],sk)
                    if bone<0: continue
                    var name := String(sk.get_bone_name(bone))
                    if name.begins_with("foot."): foot_weight += weights[k]
                    if name.begins_with("lowerleg01."): knee_weight += weights[k]
                if foot_weight>0.7 or knee_weight>0.99:
                    ground_samples.append({"vertex":vertices[v],"skin":mesh.skin,
                        "binds":binds.slice(v*4,v*4+4),"weights":weights.slice(v*4,v*4+4),
                        "kind":"boot" if foot_weight>0.7 else "pad"})
func ground_minimum(kind: String, sk: Skeleton3D) -> float:
    var minimum := INF
    var matrices: Dictionary = {}
    for row in ground_samples:
        if row["kind"]!=kind: continue
        var position := Vector3.ZERO
        var skin: Skin = row["skin"]
        for j in 4:
            var influence: float = row["weights"][j]
            if influence<0.00001: continue
            var index: int = row["binds"][j]
            var key := str(skin.get_instance_id())+"/"+str(index)
            if not matrices.has(key):
                matrices[key]=sk.global_transform*sk.get_bone_global_pose(bind_bone(skin,index,sk))*skin.get_bind_pose(index)
            position += (matrices[key]*row["vertex"])*influence
        minimum = minf(minimum,position.y)
    return minimum
func create_actor() -> Node3D:
    return Actor.new()
func probe() -> void:
    actor = create_actor()
    get_tree().root.add_child(actor)
    await get_tree().process_frame
    check("study loads without fallback", actor.load_failure.is_empty())
    if not actor.load_failure.is_empty(): finish(); return
    var sk: Skeleton3D = actor.skeleton
    check("one shared Skeleton3D after assembling modules", descendants(actor,"Skeleton3D") == 1)
    check("164 deformation bones; no authoring controls exported", sk.get_bone_count() == 164 and sk.find_bone("CTRL_hand_ik.L") == -1)
    check("one AnimationPlayer owns the bone pose", descendants(actor,"AnimationPlayer") == 1)
    var names: Dictionary = {}
    var hierarchy_ok := true
    for i in sk.get_bone_count():
        hierarchy_ok = hierarchy_ok and not names.has(sk.get_bone_name(i)) and sk.get_bone_parent(i) < i
        names[sk.get_bone_name(i)] = true
    check("unique names and parent-first joint hierarchy", hierarchy_ok)
    for n in ["root","pelvis","head","wrist.R","wrist.L","foot.R","foot.L","jaw","eye.L","eye.R"]:
        check("semantic joint preserved: " + n, sk.find_bone(n) >= 0)
    check("30 individually addressable finger joints", count_prefix(names,"finger") == 30)
    var clips_ok: bool = actor.manifest["clips"].size()==9
    for clip: String in actor.manifest["clips"]:
        clips_ok = clips_ok and actor.animation_player.has_animation(clip)
    print("IMPORTED_CLIPS ", actor.animation_player.get_animation_list())
    check("all 9 required study clips imported (RESET is optional)", clips_ok)
    var expected_meshes: int = int(actor.manifest.get("expected_meshes", 11))
    check("%d actual skinned meshes assembled" % expected_meshes, actor.meshes.size()==expected_meshes)
    var weights_ok := true
    var topology_ok := true
    var binding_ok := true
    var vertex_count := 0
    var triangle_count := 0
    var visible_bounds := AABB()
    var first := true
    for mesh: MeshInstance3D in actor.meshes:
        binding_ok = binding_ok and mesh.skin != null and mesh.get_node_or_null(mesh.skeleton) == sk
        if mesh.skin == null: continue
        binding_ok = binding_ok and mesh.skin.get_bind_count()==164
        var bounds: AABB = mesh.global_transform * mesh.get_aabb()
        visible_bounds = bounds if first else visible_bounds.merge(bounds)
        first = false
        for surface in mesh.mesh.get_surface_count():
            var arrays: Array = mesh.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
            var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
            var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            vertex_count += vertices.size()
            triangle_count += int(indices.size()/3)
            topology_ok = topology_ok and not vertices.is_empty() and indices.size()%3==0
            var influences: int = weights.size()/vertices.size() if vertices.size()>0 else 0
            weights_ok = weights_ok and influences in [4,8] and weights.size()==vertices.size()*influences and bones.size()==weights.size()
            if influences not in [4,8]: continue
            for v in vertices.size():
                topology_ok = topology_ok and vertices[v].is_finite()
                var total := 0.0
                for j in influences:
                    var k := v*influences+j
                    total += weights[k]
                    weights_ok = weights_ok and weights[k]>=0.0 and weights[k]<=1.0001 and bones[k]>=0 and bones[k]<164
                weights_ok = weights_ok and absf(total-1.0)<0.001
    print("MEASURE vertices=%d triangles=%d rest_bounds=%s" % [vertex_count,triangle_count,str(visible_bounds)])
    check("every mesh uses shared skeleton and 164 bind entries", binding_ok)
    check("normalized finite four/eight-influence skin weights", weights_ok)
    check("finite vertices and complete indexed triangles", topology_ok)
    check("metre-scale visible body with helmet and ground-origin boots", visible_bounds.size.y>1.80 and visible_bounds.size.y<1.87 and absf(visible_bounds.position.y)<0.008)
    var head_position: Vector3 = sk.global_transform * sk.get_bone_global_rest(sk.find_bone("head")).origin
    var eye_position: Vector3 = sk.global_transform * ((sk.get_bone_global_rest(sk.find_bone("eye.L")).origin + sk.get_bone_global_rest(sk.find_bone("eye.R")).origin)*0.5)
    print("ORIENTATION head=",head_position," eyes=",eye_position)
    # A wrist-bound prop is inverse-transformed into rest pose; its raw AABB
    # cannot establish face direction. Anatomical eyes vs head are authoritative.
    check("anatomical face direction is Godot -Z", eye_position.z < head_position.z-0.035)
    collect_ground_samples(sk)
    check("actual skinned boot/pad samples available", not ground_samples.is_empty())
    for clip in ["ready_idle","aim_idle","crouch_ready","kneel_hands_up","cuffed_idle"]:
        sample(clip,0.0)
        var ground_y := ground_minimum("boot",sk)
        print("GROUND_SAMPLE ",clip," boot_min_y=",ground_y)
        check("deformed boots do not penetrate ground: "+clip,is_finite(ground_y) and ground_y>=-0.006)
    for seconds in [0.25,0.75]:
        sample("walk_ready",seconds)
        var ground_y := ground_minimum("boot",sk)
        check("walking skin ground clearance at %.2f"%seconds,is_finite(ground_y) and ground_y>=-0.006)
    sample("kneel_hands_up",0.0)
    var pad_y := ground_minimum("pad",sk)
    print("GROUND_SAMPLE kneel pad_min_y=",pad_y)
    check("kneeling pads have actual floor contact",is_finite(pad_y) and pad_y>=-0.006 and pad_y<=0.015)
    var pelvis := sk.find_bone("pelvis")
    sample("ready_idle",0.0)
    var standing_y := sk.get_bone_global_pose(pelvis).origin.y
    sample("crouch_ready",0.0)
    check("crouch actually lowers anatomical pelvis", standing_y-sk.get_bone_global_pose(pelvis).origin.y>0.28)
    sample("kneel_hands_up",0.0)
    check("kneel actually lowers anatomical pelvis", standing_y-sk.get_bone_global_pose(pelvis).origin.y>0.49)
    check("kneeling hands-up visibly removes training rifle", actor.weapon_meshes.size()==1 and not actor.weapon_meshes[0].visible)
    sample("cuffed_idle",0.0)
    check("cuffed pose remains unarmed", not actor.weapon_meshes[0].visible)
    check("restrained pose explicitly shows separate cuffs", actor.cuff_meshes.size()==1 and actor.cuff_meshes[0].visible)
    sample("aim_idle",0.0)
    check("aim restores training rifle explicitly", actor.weapon_meshes[0].visible)
    check("armed pose explicitly hides cuffs", not actor.cuff_meshes[0].visible)
    var right_hand := sk.find_bone("wrist.R")
    var left_hand := sk.find_bone("wrist.L")
    var reference_grip: Transform3D = sk.get_bone_global_pose(right_hand).affine_inverse() * sk.get_bone_global_pose(left_hand)
    # Verify actual imported joint poses, not clip names or mesh origins.
    # These sample within individual clips; gameplay cross-fades are separate.
    for clip in ["ready_idle","aim_idle","walk_ready","crouch_ready","crouch_walk","look_scan"]:
        var maximum_grip_drift := 0.0
        var maximum_grip_angle := 0.0
        var maximum_wrist_turn := 0.0
        var duration: float = actor.animation_player.get_animation(clip).length
        for j in range(19):
            sample(clip, duration * float(j) / 18.0)
            var actual_grip: Transform3D = sk.get_bone_global_pose(right_hand).affine_inverse() * sk.get_bone_global_pose(left_hand)
            maximum_grip_drift = maxf(maximum_grip_drift, actual_grip.origin.distance_to(reference_grip.origin))
            maximum_grip_angle = maxf(maximum_grip_angle, actual_grip.basis.get_rotation_quaternion().angle_to(reference_grip.basis.get_rotation_quaternion()))
            for side in ["L","R"]:
                var wrist_position: Vector3 = sk.get_bone_global_pose(sk.find_bone("wrist."+side)).origin
                var forearm: Vector3 = wrist_position - sk.get_bone_global_pose(sk.find_bone("lowerarm01."+side)).origin
                var palm: Vector3 = sk.get_bone_global_pose(sk.find_bone("finger3-1."+side)).origin - wrist_position
                maximum_wrist_turn = maxf(maximum_wrist_turn, rad_to_deg(forearm.angle_to(palm)))
        print("HOLD_SAMPLE ",clip," max_grip_m=",maximum_grip_drift," max_rotation_deg=",rad_to_deg(maximum_grip_angle)," max_wrist_deg=",maximum_wrist_turn)
        check("imported two-hand lock across 19 samples: "+clip, maximum_grip_drift<0.003 and maximum_grip_angle<deg_to_rad(0.5))
        check("imported wrists below 95-degree study limit: "+clip, maximum_wrist_turn<95.0)
    sample("aim_idle",0.0)
    var index_direction: Vector3 = sk.global_basis * (sk.get_bone_global_pose(sk.find_bone("finger2-2.R")).origin - sk.get_bone_global_pose(sk.find_bone("finger2-1.R")).origin)
    check("training index is extended along receiver, outside firing curl", index_direction.normalized().dot(Vector3.FORWARD)>0.98)
    for side in ["L","R"]:
        var foot := sk.find_bone("foot."+side)
        sample("walk_ready",0.25)
        var a: Vector3 = sk.get_bone_global_pose(foot).origin
        sample("walk_ready",0.75)
        check("walking moves foot, not mesh origin: "+side, a.distance_to(sk.get_bone_global_pose(foot).origin)>0.20)
        var finger := sk.find_bone("finger3-2."+side)
        sample("finger_articulation",0.0)
        var q: Quaternion = sk.get_bone_pose_rotation(finger)
        sample("finger_articulation",1.0)
        check("middle phalanx genuinely articulates: "+side,q.angle_to(sk.get_bone_pose_rotation(finger))>0.7)
    sample("look_scan",0.0)
    var neutral_neck: Quaternion = sk.get_bone_pose_rotation(sk.find_bone("neck02"))
    sample("look_scan",0.5)
    check("scan drives neck independently of fixed counter-yaw", neutral_neck.angle_to(sk.get_bone_pose_rotation(sk.find_bone("neck02")))>0.1)
    var attachment: BoneAttachment3D = actor.make_bone_attachment("wrist.R")
    await get_tree().process_frame
    sk.force_update_all_bone_transforms()
    var expected := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    check("bone attachment follows posed hand", attachment!=null and attachment.global_position.distance_to(expected.origin)<0.001)
    check("unknown clip is rejected, not silently substituted", not actor.play_study_clip("missing_required_clip"))
    actor.queue_free()
    await get_tree().process_frame
    finish()
func count_prefix(names: Dictionary,prefix: String) -> int:
    var total := 0
    for n: String in names:
        if n.begins_with(prefix):total += 1
    return total
func finish() -> void:
    print("CHARACTER_V2_PROBE_DONE checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
