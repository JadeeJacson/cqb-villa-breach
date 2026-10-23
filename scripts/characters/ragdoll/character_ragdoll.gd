extends Node
## Standalone death-only adapter. No gameplay damage, navigation or SoundBus calls.
## Configuration is versioned separately from the MPFB mesh / future V3 mapping.
signal frozen(reason: String)
const Release=preload("res://scripts/characters/ragdoll/death_release.gd")
var release_choice:Dictionary={}
# 1.0 = stage21, 1.4 = current subtle-plus tuning. Do not change during death.
var release_strength:float=Release.DEFAULT_STRENGTH
var direction_bias_enabled:=true
var direction_strength:float=Release.DEFAULT_DIRECTION_STRENGTH
var staged_support_enabled:=true
var _secondary_release_pending:=false
var _release_pending := false
var support_aware_timeout:=false
const HARD_TIMEOUT_SECONDS:=6.0
var contact_guard_enabled:=true
var equipment_collision_enabled:=true
const Equipment=preload("res://scripts/characters/ragdoll/equipment_collision.gd")
const ContactGuard=preload('res://scripts/characters/ragdoll/self_contact_guard.gd')
const JointDamping=preload("res://scripts/characters/ragdoll/joint_damping.gd")
var _damping_pairs:Array=[]
# Private bit for the isolated death laboratory, not a production layer migration.
const ARM_SELF_LAYER := 1 << 19
const SELF_GROUP := "isolated_v2_death_self_collision"
const PROFILE_PATH := "res://data/characters/ragdoll_v2.json"
const REST_LINEAR := 0.05
const REST_ANGULAR := 0.1
const REST_SECONDS := 0.5
const TIMEOUT_SECONDS := 4.0
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var animation_tree: AnimationTree
var simulator: PhysicalBoneSimulator3D
var bodies: Dictionary = {}
var profile: Dictionary = {}
var state := "unconfigured"
var stop_reason := ""
var elapsed := 0.0
var rest_elapsed := 0.0
var _base_pose: Array[Transform3D] = []
var _bone_names: Array[String] = []
var _rest_signature := ""

static func validate_profile(rig: Skeleton3D, config: Dictionary) -> String:
    if rig == null or not rig.is_inside_tree():
        return "skeleton_not_ready"
    if int(config.get("schema_version", -1)) != 1:
        return "profile_version"
    if rig.get_bone_count() != int(config.get("expected_skeleton_bones", -1)):
        return "bone_count"
    # CharacterBody yaw interpolation accumulates tiny basis drift over long missions.
    # Accept at most 0.1% numerical drift, while rejecting authored/imported scale.
    var world_scale := rig.global_basis.get_scale()
    if not world_scale.is_finite() or absf(world_scale.x-1.0)>0.001 or absf(world_scale.y-1.0)>0.001 or absf(world_scale.z-1.0)>0.001:
        return "scaled_skeleton"
    var rows = config.get("segments", [])
    if not rows is Array or rows.is_empty():
        return "empty_segments"
    var names := {}
    var parts := {}
    var mass := 0.0
    for entry in rows:
        if not entry is Dictionary:
            return "invalid_segment"
        var n := String(entry.get("bone", ""))
        var p := String(entry.get("part", ""))
        if n.is_empty() or rig.find_bone(n) < 0:
            return "missing_bone:" + n
        if names.has(n) or parts.has(p) or p.is_empty():
            return "duplicate_bone_or_part"
        names[n] = true
        parts[p] = true
        var end := String(entry.get("end_bone", ""))
        if not end.is_empty() and rig.find_bone(end) < 0:
            return "missing_end_bone:" + end
        if end.is_empty():
            var tip = entry.get("tip", [])
            if not tip is Array or tip.size() != 3:
                return "invalid_tip"
            for value in tip:
                if not (value is float or value is int) or not is_finite(float(value)):
                    return "invalid_tip"
        var m := float(entry.get("mass", 0.0))
        var radius := float(entry.get("radius", 0.0))
        if not is_finite(m) or m <= 0.0 or not is_finite(radius) or radius <= 0.0:
            return "invalid_mass_or_radius"
        if not String(entry.get("joint", "")) in ["none", "cone", "hinge"]:
            return "invalid_joint"
        for key in ["swing_deg", "twist_deg"]:
            var value = entry.get(key, 0.0)
            if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 180.0:
                return "invalid_joint_angle"
        var origin := rig.get_bone_global_rest(rig.find_bone(n)).origin
        var target: Vector3
        if end.is_empty():
            target = origin + Vector3(float(entry.tip[0]), float(entry.tip[1]), float(entry.tip[2]))
        else:
            target = rig.get_bone_global_rest(rig.find_bone(end)).origin
        if origin.distance_to(target) < 0.001:
            return "zero_length_segment"
        if entry.has("box_size") or entry.has("box_center_offset"):
            for key in ["box_size", "box_center_offset"]:
                var values = entry.get(key, [])
                if not values is Array or values.size() != 3:return "invalid_box_shape"
                for value in values:
                    if not (value is float or value is int) or not is_finite(float(value)):return "invalid_box_shape"
                    if key == "box_size" and float(value) <= 0.0:return "invalid_box_shape"
        var raw_damping = entry.get("joint_damping",0.0)
        if not (raw_damping is float or raw_damping is int):return "invalid_joint_damping"
        var damping:=float(raw_damping)
        if not is_finite(damping) or damping<0.0 or damping>10.0:return "invalid_joint_damping"
        mass += m
    var expected_mass := float(config.get("total_mass", -1.0))
    if not is_finite(expected_mass) or absf(mass - expected_mass) > 0.001:
        return "total_mass"
    return ""

func configure(rig: Skeleton3D, player: AnimationPlayer, config: Dictionary = {}) -> String:
    if state != "unconfigured":
        return "already_configured"
    var source: Dictionary = config
    if source.is_empty():
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
        if not parsed is Dictionary:
            return "invalid_profile_json"
        source = parsed
    var failure := validate_profile(rig, source)
    if not failure.is_empty():
        return failure
    if player == null or not player.is_inside_tree():
        return "animation_player_missing"
    skeleton = rig
    animation_player = player
    profile = source.duplicate(true)
    var signature := ""
    for i in skeleton.get_bone_count():
        _bone_names.append(skeleton.get_bone_name(i))
        signature += "%s|%s|%s;" % [skeleton.get_bone_name(i), skeleton.get_bone_parent(i), skeleton.get_bone_rest(i)]
    _rest_signature = signature.sha256_text()
    simulator = PhysicalBoneSimulator3D.new()
    simulator.name = "DeathPhysicalSimulator"
    skeleton.add_child(simulator)
    simulator.active = false
    # Body offsets are in the actual bone's rest frame; no mesh vertex dependency.
    for entry: Dictionary in profile.segments:
        var id := skeleton.find_bone(String(entry.bone))
        var rest := skeleton.get_bone_global_rest(id)
        var target: Vector3
        if String(entry.end_bone).is_empty():
            var tip: Array = entry.tip
            target = rest.origin + Vector3(float(tip[0]), float(tip[1]), float(tip[2]))
        else:
            target = skeleton.get_bone_global_rest(skeleton.find_bone(String(entry.end_bone))).origin
        var axis := target - rest.origin
        if axis.length() < 0.001:
            _discard()
            return "zero_length_segment"
        var frame := Transform3D(Basis(Quaternion(Vector3.UP, axis.normalized())), (rest.origin + target) * 0.5)
        var body := PhysicalBone3D.new()
        body.name = "Body_" + String(entry.part)
        body.set("bone_name", String(entry.bone))
        body.body_offset = rest.affine_inverse() * frame
        body.mass = float(entry.mass)
        body.friction = 0.85
        body.bounce = 0.0
        body.linear_damp = 0.35
        body.angular_damp = 3.0
        body.can_sleep = true
        body.collision_layer = 0
        body.collision_mask = 1 | 4 | ARM_SELF_LAYER
        body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
        var collision := CollisionShape3D.new()
        if entry.has("box_size"):
            var shape := BoxShape3D.new()
            shape.size = Vector3(float(entry.box_size[0]),float(entry.box_size[1]),float(entry.box_size[2]))
            shape.margin = 0.005
            # Moderate per-shape contact correction avoids the late arm/torso
            # chatter; never change the project's global solver or gate slop.
            shape.custom_solver_bias = 0.4
            var center := Vector3(float(entry.box_center_offset[0]),float(entry.box_center_offset[1]),float(entry.box_center_offset[2]))
            collision.shape = shape
            collision.transform = frame.affine_inverse() * Transform3D(Basis.IDENTITY,rest.origin + center)
        else:
            var shape := CapsuleShape3D.new()
            shape.margin = 0.005
            # Moderate per-shape contact correction avoids the late arm/torso
            # chatter; never change the project's global solver or gate slop.
            shape.custom_solver_bias = 0.4
            shape.radius = float(entry.radius)+(Equipment.sleeve_padding(String(entry.part)) if equipment_collision_enabled else 0.0)
            shape.height = maxf(axis.length(), shape.radius * 2.0)
            collision.shape = shape
        collision.set_meta("sleeve_base_height",collision.shape.height if collision.shape is CapsuleShape3D else 0.0)
        if equipment_collision_enabled and String(entry.part).begins_with("upperarm_"):
            collision.shape.height+=.04
            collision.position.y=-.02
        body.add_child(collision)
        simulator.add_child(body)
        PhysicsServer3D.body_set_enable_continuous_collision_detection(body.get_rid(), true)
        bodies[String(entry.part)] = body
        if String(entry.part)=="chest" and equipment_collision_enabled:Equipment.attach(body,frame,rest)
    _bind_joints_current_pose()
    # Only non-adjacent arm/torso and opposite-leg pairs collide. Adjacent joints deliberately
    # overlap and must remain excluded; enabling the full skeleton explodes it.
    for part in bodies:
        for other_part in bodies:
            if part != other_part and not self_collision_pair(part, other_part):
                bodies[part].add_collision_exception_with(bodies[other_part])
    # This private layer must not turn different corpses into colliding piles.
    # Configure-time cross-controller exclusions keep the original isolation.
    for other in get_tree().get_nodes_in_group(SELF_GROUP):
        for body: PhysicalBone3D in bodies.values():
            for foreign: PhysicalBone3D in other.bodies.values():
                body.add_collision_exception_with(foreign)
                foreign.add_collision_exception_with(body)
    add_to_group(SELF_GROUP)
    for entry:Dictionary in profile.segments:
        var child:PhysicalBone3D=bodies[String(entry.part)]
        var parent_id:=skeleton.get_bone_parent(child.get_bone_id())
        while parent_id>=0:
            var found:=false
            for parent:PhysicalBone3D in bodies.values():
                if parent.get_bone_id()==parent_id:
                    _damping_pairs.append([child,parent,float(entry.get("joint_damping",0.0))])
                    found=true
                    break
            if found:break
            parent_id=skeleton.get_bone_parent(parent_id)
    # Adding an inactive PhysicalBone clears its server mask to zero while
    # the Node property still says 5. Prime filters while dormant rather than
    # relying on an activation-time filter change; this delayed floor contacts.
    # Keep STATIC, layer 0 and simulator inactive: no second animation writer.
    for body:PhysicalBone3D in bodies.values():
        PhysicsServer3D.body_set_collision_mask(body.get_rid(),body.collision_mask)
    state = "animated"
    set_physics_process(false)
    return ""

static func arm_torso_pair(a: String, b: String) -> bool:
    if a in ["pelvis", "abdomen", "chest"]:
        var swap := a
        a = b
        b = swap
    if not b in ["pelvis", "abdomen", "chest"]:return false
    if a.begins_with("forearm_") or a.begins_with("hand_"):return true
    return a.begins_with("upperarm_") and b != "chest"

static func leg_pair(a: String, b: String) -> bool:
    # Keep each hip/knee/ankle chain excluded. Only opposite legs must separate.
    var left := ["thigh_L", "shin_L", "foot_L"]
    var right := ["thigh_R", "shin_R", "foot_R"]
    return (a in left and b in right) or (b in left and a in right)

static func self_collision_pair(a: String, b: String) -> bool:
    return arm_torso_pair(a, b) or leg_pair(a, b)

func _bind_joints_current_pose() -> void:
    # PhysicalBone stores parent-local joint frames at construction time.
    # Rebind only at death, never while simulation is running.
    for body: PhysicalBone3D in bodies.values():
        body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
    for body: PhysicalBone3D in bodies.values():
        body.global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(body.get_bone_id()) * body.body_offset
    # Bind parents before joints, including skipped twist bones in MPFB's hierarchy.
    for entry: Dictionary in profile.segments:
        var body: PhysicalBone3D = bodies[String(entry.part)]
        var joint := String(entry.joint)
        if joint == "none":
            continue
        # DEFAULT-backend cone+hinge prototype became unstable on contact.
        # Bounded 6DOF uses the same intended angular ranges, with all translations locked.
        var initial_bend := 0.0
        if joint == "hinge":
            var id := skeleton.find_bone(String(entry.bone))
            var parent_id := skeleton.get_bone_parent(id)
            while parent_id >= 0 and not _is_physical_bone(skeleton.get_bone_name(parent_id)):
                parent_id = skeleton.get_bone_parent(parent_id)
            var pose := skeleton.get_bone_global_pose(id)
            var upper := (pose.origin - skeleton.get_bone_global_pose(parent_id).origin).normalized()
            var lower := (skeleton.get_bone_global_pose(skeleton.find_bone(String(entry.end_bone))).origin - pose.origin).normalized()
            var axis := upper.cross(lower).normalized()
            if axis.length_squared() < 0.5:
                axis = Vector3.RIGHT
            initial_bend = rad_to_deg(acos(clampf(upper.dot(lower), -1.0, 1.0)))
            var axis_basis := Basis(Quaternion(Vector3.BACK, axis))
            body.joint_rotation = (body.body_offset.basis.inverse() * pose.basis.inverse() * axis_basis).get_euler()
        body.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
        for axis in ["x", "y", "z"]:
            var prefix: String = "joint_constraints/" + axis + "/"
            body.set(prefix + "linear_limit_enabled", true)
            body.set(prefix + "linear_limit_lower", 0.0)
            body.set(prefix + "linear_limit_upper", 0.0)
            body.set(prefix + "linear_limit_softness", 1.0)
            body.set(prefix + "linear_restitution", 0.8)
            body.set(prefix + "angular_limit_enabled", true)
            var lower := 0.0
            var upper := 0.0
            if joint == "hinge":
                if axis == "z":
                    lower = initial_bend - float(entry.swing_deg)
                    upper = initial_bend
            else:
                # Rectangular swing bounds inscribed in the requested cone.
                upper = float(entry.twist_deg) if axis == "y" else float(entry.swing_deg) / sqrt(2.0)
                lower = -upper
            body.set(prefix + "angular_limit_lower", lower)
            body.set(prefix + "angular_limit_upper", upper)

func _is_physical_bone(bone_name: String) -> bool:
    for entry: Dictionary in profile.segments:
        if String(entry.bone) == bone_name:
            return true
    return false

func bind_animation_tree(source: AnimationTree) -> String:
    if state != "animated": return "not_animated"
    if source == null:
        animation_tree = null
        return ""
    if not source.is_inside_tree() or source.get_node_or_null(source.anim_player) != animation_player:
        return "animation_tree_player_mismatch"
    animation_tree = source
    return ""

func begin_death(velocity: Vector3, part: String, impulse: Vector3, world_hit: Vector3, bone_motion: Dictionary = {}, release_seed: Variant = null, impact_options: Dictionary = {}) -> String:
    if state != "animated":
        return "not_animated"
    if not bodies.has(part) or not velocity.is_finite() or not impulse.is_finite() or not world_hit.is_finite():
        return "invalid_impact"
    # Optional complete WORLD-space motion map, captured before animation stops.
    # Legacy callers retain uniform root velocity and zero spin.
    if not bone_motion.is_empty():
        if bone_motion.size() != bodies.size():return "invalid_motion"
        for key in bodies:
            var row = bone_motion.get(key)
            if not row is Dictionary:return "invalid_motion"
            if not row.get("linear") is Vector3 or not row.get("angular") is Vector3:return "invalid_motion"
            if not row.linear.is_finite() or not row.angular.is_finite():return "invalid_motion"
    if release_seed != null and not release_seed is int:return "invalid_release_seed"
    if release_seed != null and (not is_finite(release_strength) or release_strength < 0.5 or release_strength > 1.6):return "invalid_release_strength"
    if release_seed != null and (not is_finite(direction_strength) or direction_strength<0 or direction_strength>4):return "invalid_direction_strength"
    var extra=impact_options.get("additional_impacts",[])
    if not extra is Array or extra.size()>16:return "invalid_additional_impacts"
    if not impact_options.get("direction_bias",true) is bool:return "invalid_direction_bias"
    for entry in extra:
        if not entry is Dictionary or not entry.get("part") is String or not bodies.has(entry.part):return "invalid_additional_part"
        if not entry.get("impulse") is Vector3 or not entry.impulse.is_finite() or entry.impulse.length()>800:return "invalid_additional_impulse"
        if not entry.get("position") is Vector3 or not entry.position.is_finite():return "invalid_additional_position"
    # Validate before touching either animation writer; failed hits preserve locomotion.
    if animation_tree != null:
        if not is_instance_valid(animation_tree) or not animation_tree.is_inside_tree() or animation_tree.get_node_or_null(animation_tree.anim_player) != animation_player:
            return "animation_tree_player_mismatch"
        animation_tree.active = false
    animation_player.pause()
    animation_player.active = false
    skeleton.force_update_all_bone_transforms()
    _bind_joints_current_pose()
    release_choice = {} if release_seed == null else Release.plan(release_seed,velocity,impulse,release_strength,direction_bias_enabled and bool(impact_options.get("direction_bias",true)),direction_strength,staged_support_enabled)
    Release.apply_limits(self,release_choice)
    _base_pose.clear()
    for i in skeleton.get_bone_count():
        _base_pose.append(skeleton.get_bone_pose(i))
    for body: PhysicalBone3D in bodies.values():
        body.collision_layer = ARM_SELF_LAYER
    simulator.active = true
    simulator.physical_bones_start_simulation()
    for body: PhysicalBone3D in bodies.values():
        var row: Dictionary = bone_motion.get(bodies.find_key(body), {})
        body.linear_velocity = row.get("linear", velocity)
        body.angular_velocity = row.get("angular", Vector3.ZERO)
    var hit: PhysicalBone3D = bodies[part]
    hit.apply_impulse(impulse, world_hit - hit.global_position)
    for entry in extra:
        var target:PhysicalBone3D=bodies[entry.part]
        target.apply_impulse(entry.impulse,entry.position-target.global_position)
    _release_pending = not release_choice.is_empty()
    _secondary_release_pending = _release_pending and staged_support_enabled
    elapsed = 0.0
    rest_elapsed = 0.0
    stop_reason = ""
    state = "simulating"
    set_physics_process(true)
    return ""

func _physics_process(delta: float) -> void:
    if state != "simulating":
        return
    for pair in _damping_pairs:
        var coefficient:float=pair[2]
        if pair[0] in [bodies.chest,bodies.abdomen]:coefficient*=Release.waist_damping(release_choice,elapsed)
        if coefficient>0.0:JointDamping.apply_pair(pair[0],pair[1],coefficient,delta)
    if contact_guard_enabled:ContactGuard.apply(self)
    elapsed += delta
    # PhysicalBone inertia is populated after its first server step.
    if _release_pending and elapsed >= float(release_choice.delay):
        Release.apply_release(self,release_choice)
        _release_pending = false
    if _secondary_release_pending and elapsed >= float(release_choice.second_delay):
        Release.apply_knee(self,release_choice,false)
        _secondary_release_pending=false
    var resting := true
    for body: PhysicalBone3D in bodies.values():
        if body.linear_velocity.length() >= REST_LINEAR or body.angular_velocity.length() >= REST_ANGULAR:
            resting = false
    rest_elapsed = rest_elapsed + delta if resting else 0.0
    if rest_elapsed >= REST_SECONDS:
        freeze("natural")
    elif elapsed >= TIMEOUT_SECONDS:
        # Opt-in complete-death policy: do not cut a still falling/tumbling torso at 4s.
        var moving_tail:bool=support_aware_timeout and (not ContactGuard.Contacts.core_supported(self) or ContactGuard.Contacts.core_speed(self)>.60)
        if not moving_tail or elapsed>=HARD_TIMEOUT_SECONDS:freeze("timeout_forced")

func _resolved_pose() -> Array[Transform3D]:
    var result: Array[Transform3D] = []
    var global_poses: Array[Transform3D] = []
    var physical := {}
    if state == "simulating":
        for body: PhysicalBone3D in bodies.values():
            physical[body.get_bone_id()] = skeleton.global_transform.affine_inverse() * body.global_transform * body.body_offset.affine_inverse()
    for i in skeleton.get_bone_count():
        var parent := skeleton.get_bone_parent(i)
        var parent_global := Transform3D.IDENTITY if parent < 0 else global_poses[parent]
        var local := skeleton.get_bone_pose(i) if _base_pose.is_empty() else _base_pose[i]
        var whole := parent_global * local
        if physical.has(i):
            whole = physical[i]
            local = parent_global.affine_inverse() * whole
        result.append(local)
        global_poses.append(whole)
    return result

func freeze(reason: String = "manual") -> bool:
    if state != "simulating":
        return false
    _release_pending = false
    _secondary_release_pending=false
    var poses := _resolved_pose()
    simulator.active = false
    simulator.physical_bones_stop_simulation()
    for body: PhysicalBone3D in bodies.values():
        body.linear_velocity = Vector3.ZERO
        body.angular_velocity = Vector3.ZERO
        body.collision_layer = 0
        body.collision_mask = 0
    for i in poses.size():
        skeleton.set_bone_pose(i, poses[i])
    skeleton.force_update_all_bone_transforms()
    _base_pose = poses
    state = "frozen"
    stop_reason = reason
    set_physics_process(false)
    frozen.emit(reason)
    return true

func capture_pose() -> Dictionary:
    if state not in ["simulating", "frozen"]:
        return {}
    var transforms: Array = []
    for pose: Transform3D in _resolved_pose():
        var q := pose.basis.orthonormalized().get_rotation_quaternion()
        transforms.append([pose.origin.x, pose.origin.y, pose.origin.z, q.x, q.y, q.z, q.w])
    return {"version": 1, "rig_signature": _rest_signature, "names": _bone_names.duplicate(), "poses": transforms, "reason": stop_reason}

static func apply_pose(rig: Skeleton3D, snapshot: Dictionary) -> String:
    if rig == null or int(snapshot.get("version", -1)) != 1:
        return "snapshot_version"
    var names = snapshot.get("names", [])
    var poses = snapshot.get("poses", [])
    if not names is Array or not poses is Array or names.size() != rig.get_bone_count() or poses.size() != names.size():
        return "snapshot_size"
    var signature := ""
    for i in names.size():
        if String(names[i]) != rig.get_bone_name(i):
            return "snapshot_bones"
        signature += "%s|%s|%s;" % [rig.get_bone_name(i), rig.get_bone_parent(i), rig.get_bone_rest(i)]
        if not poses[i] is Array or poses[i].size() != 7:
            return "snapshot_transform"
        for value in poses[i]:
            if not (value is float or value is int) or not is_finite(float(value)):
                return "snapshot_nonfinite"
        var row: Array = poses[i]
        if absf(Quaternion(row[3], row[4], row[5], row[6]).length() - 1.0) > 0.001:
            return "snapshot_rotation"
    if signature.sha256_text() != String(snapshot.get("rig_signature", "")):
        return "snapshot_rest"
    for child in rig.get_children():
        if child is PhysicalBoneSimulator3D and child.is_simulating_physics():
            return "snapshot_live_simulator"
    for i in poses.size():
        var row: Array = poses[i]
        rig.set_bone_pose(i, Transform3D(Basis(Quaternion(row[3], row[4], row[5], row[6])), Vector3(row[0], row[1], row[2])))
    rig.force_update_all_bone_transforms()
    return ""

func _discard() -> void:
    if is_instance_valid(simulator):
        simulator.free()
    bodies.clear()

func _exit_tree() -> void:
    if is_instance_valid(simulator):
        simulator.active = false
        simulator.physical_bones_stop_simulation()
        simulator.queue_free()
