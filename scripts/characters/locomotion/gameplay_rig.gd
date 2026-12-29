extends HumanoidRig
## Production visual adapter: gameplay keeps its joint ports and state ownership.
## Ordered writers: manual AnimationPlayer, then contact/aim correction, then ports.
const UpdateBudget=preload("res://scripts/characters/locomotion/character_update_budget.gd")
const GroundCache=preload("res://scripts/characters/locomotion/character_ground_cache.gd")
const Perf=preload("res://scripts/characters/locomotion/character_perf.gd")
const Actor=preload("res://scripts/characters/locomotion/locomotion_study.gd")
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
const TeammateCue=preload("res://scripts/characters/actions/teammate_cue.gd")
const JumpMotion=preload("res://scripts/characters/actions/jump_motion.gd")
const TurnInPlace=preload("res://scripts/characters/actions/turn_in_place.gd")
const WeaponPickup=preload("res://scripts/characters/actions/weapon_pickup.gd")
const Restraint=preload("res://scripts/characters/actions/restraint_timeline.gd")
const RestraintPose=preload("res://scripts/characters/actions/restraint_pose.gd")
const UpperBody=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
const TacticalAction=preload("res://scripts/characters/actions/tactical_action.gd")
const DeathHandoff=preload("res://scripts/characters/actions/death_handoff.gd")
const DeathRagdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
const DeathPresenter=preload("res://scripts/characters/ragdoll/death_presenter.gd")
const DeathAftermath=preload("res://scripts/characters/ragdoll/death_aftermath.gd")
const DeathRegistry=preload("res://scripts/characters/ragdoll/death_registry.gd")
const DeathAudio=preload("res://scripts/characters/ragdoll/production_death_audio.gd")
## 画质与性能设置层：敌人视觉剔除距离（只藏外形，不碰判定与命中框）。
const Gfx=preload("res://scripts/core/graphics_settings.gd")
const PORTS={"Hips":"pelvis","Spine":"spine01","Chest":"spine02","Neck":"neck01","Head":"head", "Shoulder_L":"clavicle.L","Shoulder_R":"clavicle.R", "UpperArm_L":"upperarm01.L","UpperArm_R":"upperarm01.R", "LowerArm_L":"lowerarm01.L","LowerArm_R":"lowerarm01.R", "Hand_L":"wrist.L","Hand_R":"wrist.R", "Thigh_L":"upperleg01.L","Thigh_R":"upperleg01.R", "Shin_L":"lowerleg01.L","Shin_R":"lowerleg01.R", "Foot_L":"foot.L","Foot_R":"foot.R"}
const ENDS={"UpperArm_L":"lowerarm01.L","UpperArm_R":"lowerarm01.R","LowerArm_L":"wrist.L","LowerArm_R":"wrist.R","Thigh_L":"lowerleg01.L","Thigh_R":"lowerleg01.R","Shin_L":"foot.L","Shin_R":"foot.R"}
static var _material_cache:Dictionary={}
var _legacy_meshes:Array[MeshInstance3D]=[]
var actor:Node3D
var movement:="idle"
var _last_clip:=""
var _step_clock:=0.0
var _muzzle:Node3D
var _gun:Node3D
var _muzzle_in_hand:=Vector3.ZERO
var _butt_in_hand:=Vector3.ZERO
var _ready_pose:Array[Transform3D]=[]
var _aim_pose:Array[Transform3D]=[]
var _aim_mix:=0.0
var _lean_mix:=0.0
var _lean_velocity:=0.0
var _pitch_mix:=0.0
var _configured_boxes:=false
var _port_basis_offsets:Dictionary={}
var _bone_indices:Dictionary={}
var _upper_bones:Array[int]=[]
var _upper_ready_deltas:Array[Quaternion]=[]
var _upper_crouch_deltas:Array[Quaternion]=[]
var _hit_areas:Array[Area3D]=[]
var _hit_shapes:Array[CollisionShape3D]=[]
var _update_budget:=UpdateBudget.new()
var _ground_cache:=GroundCache.new()
var _pose_clock:=0.0
var _probe_ttl:=.10
var _probe_stationary:=false
var _probe_exclude:Array[RID]=[]
var ground_contacts:=0
var _gaze_target:=Vector3.ZERO
var _gaze_valid:=false
var _gaze_yaw:=0.0
var _gaze_pitch:=0.0
var _carry_ready:=0.0
var _run_carry:=0.0
var cue=TeammateCue.new()
var ack_safe:=false
var gesture_safe:=false
var turn=TurnInPlace.new()
var jump_motion=JumpMotion.new()
var restraint=Restraint.new()
var pickup=WeaponPickup.new()
var tactical=TacticalAction.new()
var death_handoff=DeathHandoff.new()
## 最后一枪交给布娃娃的冲量（N·s）。躯干原样施加；头/小腿在 death_impact 里
## 各自乘数后仍有质量帽兜底，不会失控。制作人要求从 2.4 加倍到 4.8。
const DEATH_IMPULSE_NS:=4.8
var death_ragdoll:Node
var death_presenter:Node
var death_aftermath:Node3D
var death_registry:Node
var death_audio:Node
var death_registry_id:=-1
var restraint_pose=RestraintPose.new()
var _toss_rng:=RandomNumberGenerator.new()
var _restraint_entry:Array[Transform3D]=[]
var _restraint_feet:Dictionary={}
var _restraint_hands:Dictionary={}
func _capture_restraint() -> void:
    tactical.cancel()
    _restraint_entry=Solver.snapshot(actor.skeleton)
    for side:String in ["L","R"]:
        _restraint_feet[side]=actor.skeleton.get_bone_global_pose(_bone("foot."+side))
        _restraint_hands[side]=actor.skeleton.get_bone_global_pose(_bone("wrist."+side))
func begin_surrender(armed:bool) -> void:
    if restraint.begin_surrender(armed):_capture_restraint()
func begin_cuff(armed:bool) -> void:
    if restraint.begin_cuff(armed):_capture_restraint()
func initialize_hostage() -> void:
    restraint.initialize_hostage();_capture_restraint()
func initialize_hostage_standing() -> void:
    restraint.initialize_hostage_standing();_capture_restraint()
func rescue_hostage() -> void:restraint.rescue_hostage()
func cancel_restraint() -> void:restraint.interrupt()
func begin_door_transition(side:float) -> bool:return tactical.begin_threshold(side)
func begin_supported_yield(side:float,amount:float=1.0) -> bool:return tactical.begin_yield(side,amount)
func react_to_pressure(side:float,amount:float) -> bool:return tactical.react_to_pressure(side,amount)
func cancel_tactical_action() -> void:tactical.cancel()
func make_death_handoff(hit_position:Vector3,hit_direction:Vector3,impulse_ns:float,part:String,head:bool,seed:int) -> Dictionary:
    var body:=get_parent() as CharacterBody3D
    var velocity:=body.velocity if body!=null else Vector3.ZERO
    return death_handoff.make_context(velocity,hit_position,hit_direction,impulse_ns,part,head,seed)
func mark_death_handoff_presented(serial:int) -> bool:
    var accepted:=death_handoff.mark_presented(serial)
    if accepted:tactical.cancel();cue.kind="none";cue.has_hand=false;turn.reset();jump_motion.cancel()
    return accepted
func _death_world() -> Node3D:
    var scene:=get_tree().current_scene as Node3D
    if scene!=null:return scene
    var cursor:Node=get_parent()
    var highest:Node3D=self
    while cursor!=null:
        if cursor is Node3D:highest=cursor
        cursor=cursor.get_parent()
    return highest
func _ensure_death_registry(world:Node3D) -> Node:
    var existing:=world.get_node_or_null("CharacterDeathRegistry")
    if existing!=null and existing.get_script()==DeathRegistry:return existing
    var registry=DeathRegistry.new()
    registry.name="CharacterDeathRegistry"
    world.add_child(registry)
    registry.configure_policy(12,120.0,6,12)
    return registry
func _death_pool(origin:Vector3) -> void:
    if origin.is_finite():Effects.death_blood(origin)
func _release_death_weapon(_visual:Node3D,_world:Node3D,inherited_velocity:Vector3,_seed:int):
    # Death can arrive on the spawn frame, before update() caches WeaponMount.
    if not is_instance_valid(_gun):_gun=joint("Hand_R").get_node_or_null("WeaponMount")
    if _gun==null or not is_instance_valid(_gun) or not _gun.visible or actor==null or actor.weapon_meshes.is_empty():return null
    var prop_tick:=Perf.start()
    var result:=drop_visual_weapon(_gun)
    Perf.phase("death_prop",prop_tick)
    if is_instance_valid(result):result.linear_velocity+=inherited_velocity
    return result
func _ensure_death_presenter() -> String:
    if is_instance_valid(death_presenter):return ""
    if actor==null or actor.skeleton==null or actor.animation_player==null:return "production_actor_missing"
    var world:=_death_world()
    if world==null:return "production_world_missing"
    death_registry=_ensure_death_registry(world)
    death_ragdoll=DeathRagdoll.new();actor.add_child(death_ragdoll)
    var failure:String=death_ragdoll.configure(actor.skeleton,actor.animation_player)
    if not failure.is_empty():death_ragdoll.queue_free();death_ragdoll=null;return failure
    death_aftermath=DeathAftermath.new();death_aftermath.name="DeathAftermath";world.add_child(death_aftermath);death_aftermath.bind(death_ragdoll)
    death_presenter=DeathPresenter.new();death_presenter.name="DeathPresenter";actor.add_child(death_presenter)
    failure=death_presenter.set_up(death_ragdoll,actor,world,death_registry.budget,death_aftermath,"external",_death_pool)
    if failure.is_empty():failure=death_presenter.bind_weapon_releaser(_release_death_weapon)
    if not failure.is_empty():
        death_presenter.queue_free();death_aftermath.queue_free();death_ragdoll.queue_free()
        death_presenter=null;death_aftermath=null;death_ragdoll=null
    return failure
func _ragdoll_motion(source:Dictionary,root_velocity:Vector3,angular_source:Dictionary={}) -> Dictionary:
    var result:Dictionary={}
    # The configured physics profile is the sole part->bone authority.
    # In V2 abdomen is spine03, not the compatibility Chest port (spine02).
    for segment:Dictionary in death_ragdoll.profile.segments:
        var linear:Vector3=source.get(String(segment.bone),root_velocity)
        var angular:Vector3=angular_source.get(String(segment.bone),Vector3.ZERO)
        result[String(segment.part)]={"linear":linear if linear.is_finite() else root_velocity,"angular":angular if angular.is_finite() else Vector3.ZERO}
    return result
func present_death(hit_position:Vector3,hit_direction:Vector3,part:String,is_head:bool,seed:int,blast_origin:Variant=null) -> bool:
    if is_instance_valid(death_presenter) and death_presenter.started:return true
    if not hit_position.is_finite() or not hit_direction.is_finite():return false
    var direction:=hit_direction.normalized() if hit_direction.length_squared()>.000001 else -global_basis.z
    var tick:=Perf.start()
    var handoff:=make_death_handoff(hit_position,direction,DEATH_IMPULSE_NS,part,is_head,seed)
    var body:=get_parent() as CharacterBody3D
    var root_velocity:Vector3=body.velocity if body!=null else Vector3.ZERO
    tick=Perf.phase("death_capture",tick)
    var failure:=_ensure_death_presenter()
    tick=Perf.phase("death_setup",tick)
    if not failure.is_empty():
        var scale_detail:=str(actor.skeleton.global_basis.get_scale()) if is_instance_valid(actor) and is_instance_valid(actor.skeleton) else "unavailable"
        push_warning("Production ragdoll setup rejected: "+failure+" scale="+scale_detail)
        return false
    var context:Dictionary={
        "velocity":root_velocity,"position":hit_position,"impulse":direction*DEATH_IMPULSE_NS,
        "part":"head" if is_head else part,"seed":seed,"variation":true,
        "bone_motion":_ragdoll_motion(handoff.get("bone_motion",{}),root_velocity,handoff.get("bone_angular_motion",{}))}
    if blast_origin is Vector3 and blast_origin.is_finite():
        context.death_effect={"kind":"blast","origin":blast_origin}
        context.part="torso";context.impulse=Vector3.ZERO
    else:
        context.death_effect={"kind":"gun"}
    failure=death_presenter.present(context)
    tick=Perf.phase("death_present",tick)
    if not failure.is_empty():push_warning("Production ragdoll presentation rejected: "+failure);return false
    # The observer belongs to the registry-owned kit, not the surviving gameplay
    # root. Audio failure must never stack a legacy death over live physics.
    death_audio=DeathAudio.new();death_audio.name="DeathContactAudio"
    death_aftermath.add_child(death_audio)
    var audio_failure:String=death_audio.bind(death_ragdoll,death_presenter.dropped_weapon)
    if not audio_failure.is_empty():
        push_warning("Production death audio unavailable: "+audio_failure)
        death_audio.queue_free();death_audio=null
    if not handoff.is_empty():mark_death_handoff_presented(int(handoff.handoff_serial))
    death_registry_id=death_registry.adopt(actor,death_presenter,death_aftermath)
    tactical.cancel();cue.kind="none";cue.has_hand=false;turn.reset();jump_motion.cancel()
    if death_registry_id<0:push_warning("Production corpse was presented but registry adoption failed")
    Perf.phase("death_adopt",tick)
    return true # Physics already started: never stack a legacy fallback now.
func _apply_restraint(delta:float) -> void:
    restraint.advance(delta)
    if restraint.mode=="surrender" and restraint.clock<=Restraint.RELEASE_TIME:
        restraint_pose.lower_weapon(actor.skeleton,actor.support_grip,_butt_in_hand,_restraint_entry,restraint.sample().lower)
        # Cache the actual release hands so the next frame cannot pop to the
        # original raised/armed grip after the physical prop has detached.
        for side:String in ["L","R"]:_restraint_hands[side]=actor.skeleton.get_bone_global_pose(_bone("wrist."+side))
    else:restraint_pose.apply(actor.skeleton,restraint.sample(),_restraint_entry,_restraint_feet,_restraint_hands)
func set_gaze_target(point:Vector3,enabled:bool=true) -> void:
    _gaze_valid=enabled and point.is_finite()
    _gaze_target=point
func gaze_forward() -> Vector3:
    if actor==null:return -global_basis.z
    var sk:Skeleton3D=actor.skeleton
    return (sk.global_basis*sk.get_bone_global_pose(_bone("head")).basis.z).normalized()
func weapon_aligned(point:Vector3,tolerance_degrees:float=12.0) -> bool:
    if actor==null or restraint.mode!="none" or pickup.active():return false
    var sk:Skeleton3D=actor.skeleton
    var hand:=sk.get_bone_global_pose(_bone("wrist.R"))
    var muzzle:=sk.to_global(hand*_muzzle_in_hand)
    var to:=point-muzzle
    if to.length_squared()<.0001:return false
    var barrel:Vector3=(sk.global_basis*hand.basis.y).normalized()
    return barrel.dot(to.normalized())>=cos(deg_to_rad(tolerance_degrees))
func gaze_origin() -> Vector3:
    if actor==null:return global_position+Vector3.UP*1.55
    var sk:Skeleton3D=actor.skeleton
    var head:=sk.to_global(_bone_point("head"))
    var eyes:=sk.to_global((_bone_point("eye.L")+_bone_point("eye.R"))*.5)
    # Preserve skull-axis X/Z: do not start a ray inside a closed door when
    # the face protrudes beyond the collision capsule. Height is actual skin.
    return Vector3(head.x,eyes.y,head.z)
func _apply_gaze(delta:float) -> void:
    var root_yaw:=TurnInPlace.yaw_of(global_basis)
    var upper_yaw:float=turn.upper_yaw if turn.initialized and turn.active else root_yaw
    var upper_basis:=Basis(Vector3.UP,upper_yaw)
    var cue_active:bool=cue.kind!="none" and ack_safe and not _gaze_valid
    var gaze_point:Vector3=cue.point if cue_active else _gaze_target
    var direction:Vector3=upper_basis.inverse()*(gaze_point-gaze_origin()) if _gaze_valid or cue_active else upper_basis.inverse()*global_basis*Vector3.FORWARD
    var yaw:=clampf(atan2(-direction.x,-direction.z),-deg_to_rad(65),deg_to_rad(65))
    var pitch:=clampf(atan2(direction.y,Vector2(direction.x,direction.z).length()),-deg_to_rad(40),deg_to_rad(40))
    var blend:=1.0-exp(-delta*12.0)
    _gaze_yaw=lerp_angle(_gaze_yaw,yaw,blend);_gaze_pitch=lerpf(_gaze_pitch,pitch,blend)
    var facing:=upper_basis*Basis(Vector3.UP,_gaze_yaw)*Basis(Vector3.RIGHT,_gaze_pitch-cue.nod_pitch())*Vector3.FORWARD
    UpperBody.orient_head(actor.skeleton,facing,not Solver.batched_limbs)
func build(materials:Dictionary) -> void:
    var tick:=Perf.start()
    super.build(materials)
    _toss_rng.seed=hash(str(get_parent().get_path()))
    joint("Root").visible=false
    # Flatten compatibility ports; their new transforms come from the visible skin.
    for key:String in joints:
        if key!="Root":(joints[key] as Node3D).reparent(self,true)
    for port:String in joints:
        for child:Node in (joints[port] as Node3D).get_children():
            if child is MeshInstance3D:_legacy_meshes.append(child);child.visible=false
    tick=Perf.phase("spawn_ports",tick)
    actor=Actor.new();actor.name="SkinnedCharacter";add_child(actor)
    tick=Perf.phase("spawn_actor",tick)
    actor.tree_exiting.connect(_on_death_visual_removed,CONNECT_ONE_SHOT)
    if not actor.movement_ready:
        push_error("Gameplay character could not load: "+actor.load_failure);return
    # 敌人视觉剔除距离：只改 MeshInstance3D 的可见范围，骨骼/碰撞/命中框一概不动。
    Gfx.apply_actor_visual_range(actor.meshes)
    actor.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    var contract:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/hold/prop-contract.json"))
    var m:Array=contract.muzzle;_muzzle_in_hand=Vector3(m[0],m[1],m[2])
    var butt:Array=contract.butt;_butt_in_hand=Vector3(butt[0],butt[1],butt[2])
    _ready_pose=actor.pose_cache.ready_idle;_aim_pose=actor.pose_cache.aim_idle
    jump_motion.build(actor.skeleton,_ready_pose)
    _cache_skeleton()
    restraint_pose.build(actor.skeleton,actor.pose_cache)
    cue.build(actor.skeleton,actor.pose_cache)
    _tint(materials)
    _sync_ports()
    Perf.phase("spawn_bind",tick)
func _bone(name:String) -> int:
    return int(_bone_indices.get(name,-1))
func _bone_point(name:String) -> Vector3:
    return actor.skeleton.get_bone_global_pose(_bone(name)).origin
func _cache_skeleton() -> void:
    var sk:Skeleton3D=actor.skeleton
    _bone_indices.clear();_upper_bones.clear();_upper_ready_deltas.clear();_upper_crouch_deltas.clear()
    for i in sk.get_bone_count():
        var name:=String(sk.get_bone_name(i))
        _bone_indices[name]=i
        if name.begins_with("upperarm") or name.begins_with("lowerarm") or name.begins_with("wrist") or name.begins_with("clavicle") or name=="head":
            _upper_bones.append(i)
            _upper_ready_deltas.append(_ready_pose[i].basis.get_rotation_quaternion().inverse()*_aim_pose[i].basis.get_rotation_quaternion())
            _upper_crouch_deltas.append(actor.pose_cache.crouch_ready[i].basis.get_rotation_quaternion().inverse()*actor.pose_cache.crouch_aim[i].basis.get_rotation_quaternion())
func _tint(materials:Dictionary) -> void:
    var friendly:=get_parent() is Buddy
    for mesh:MeshInstance3D in actor.meshes:
        for i in mesh.mesh.get_surface_count():
            var source:=mesh.get_active_material(i) as StandardMaterial3D
            if source==null:continue
            var cache_key:=str(friendly)+str((materials.cloth as StandardMaterial3D).albedo_color)+String(mesh.name)+str(i)+OS.get_environment("M3_GAME_SOFTWARE_SAFE")
            if _material_cache.has(cache_key):
                mesh.set_surface_override_material(i,_material_cache[cache_key]);continue
            var mat:=source.duplicate() as StandardMaterial3D
            if source.resource_name in ["Uniform_Slate","Pants_Charcoal"]:
                mat.albedo_color=Color.WHITE if friendly else (materials.cloth as StandardMaterial3D).albedo_color.lightened(.17)
                if not friendly:
                    mat.albedo_texture=null
                    mat.albedo_color=Color(.29,.19,.13) if source.resource_name=="Uniform_Slate" else Color(.17,.14,.115)
            if not friendly and source.resource_name=="Patch_Offwhite":
                # Enemy equipment must not carry the police lettering baked in the sample.
                mat.albedo_color=Color(.07,.065,.06)
            if OS.get_environment("M3_GAME_SOFTWARE_SAFE")=="1":
                mat.normal_enabled=false;mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
            _material_cache[cache_key]=mat
            mesh.set_surface_override_material(i,mat)
func support_hand_on(_weapon:Node3D) -> void:
    # Native skin already shares the authored primary/support grip. No legacy IK writer.
    pass
func update(delta:float,speed:float,pose_full:bool=true) -> void:
    ## pose_full 参数保留（基类签名契约）：enemy 的姿态降频实验证明骨架推进
    ## 降频会通过命中框陈旧改变弹道判定，破坏 hitscan/全局流确定性，已回退。
    ## 当前所有调用方都用默认 true；参数留作接口位，别再当优化杠杆。
    if not is_instance_valid(actor) or not actor.movement_ready:return
    if is_instance_valid(death_presenter) and death_presenter.started:
        jump_motion.cancel()
        _sync_ports() # Follow the physics pose; never advance animation/IK after death.
        return
    var _perf_total:=Perf.start()
    var _perf_phase:=_perf_total
    if _gun==null:
        _gun=joint("Hand_R").get_node_or_null("WeaponMount")
        if _gun!=null:
            for child:Node in _gun.get_children():
                if child is Node3D and not child is MeshInstance3D:_muzzle=child
                elif child is MeshInstance3D:child.visible=false
    var body:=get_parent() as CharacterBody3D
    var tick_delta:=delta
    _pose_clock+=tick_delta
    var special_active:bool=(pickup.active() and pickup.phase!="approach") or restraint.mode not in ["none","standing_bound"] or pose_name() in ["kneel","cuffed","downed"]
    jump_motion.advance(tick_delta,body.is_on_floor() if body!=null else true,body.velocity.y if body!=null else 0.0,special_active or restraint.bound)
    tactical.advance(tick_delta,special_active or restraint.bound or pickup.active())
    cue.advance(tick_delta,ack_safe and not special_active,gesture_safe and speed<.30)
    var tier:=_presentation_tier(body,speed)
    var gameplay_key:=-1
    var gameplay_full:=false
    if body is Enemy:
        gameplay_key=int(body.state)
        gameplay_full=body.state!=Enemy.State.PATROL and restraint.mode not in ["cuffed","tied"]
    elif body is Buddy:gameplay_full=true # Keep teammate responsiveness; never infer its AI state.
    var signature:=hash([gameplay_key,is_instance_valid(_gun) and _gun.visible,pose_name(),restraint.mode,restraint.phase(),pickup.phase,tactical.mode,cue.kind,
        aim_pitch,aim_yaw,aim_weight,crouch,lean,recoil,flinch,flinch_roll,tremble,_gaze_valid,_gaze_target,ack_safe,gesture_safe])
    var eligible:bool=not gameplay_full and pose_name()!="aim" and body!=null and body.is_on_floor() and speed<.02 and absf(body.velocity.y)<.02 \
        and not _gaze_valid and recoil<=.001 and flinch<=.001 and tremble<=.001 \
        and absf(lean)<.001 and not pickup.active() and not tactical.active() and cue.kind=="none" and not turn.active and not jump_motion.active() \
        and restraint.mode in ["none","cuffed","tied"] and not restraint.release_pending
    var evaluate_delta:=_update_budget.step(tick_delta,signature,global_transform,eligible,tier)
    if evaluate_delta<=0.0:
        # No skeleton writer ran; existing ports remain the visible pose. Physics
        # commits are retained so hitscan does not depend on rendering a frame.
        if restraint.mode!="none":restraint.advance(tick_delta)
        _commit_hitboxes()
        Perf.count("skipped_pose_ticks")
        Perf.report_if_due()
        return
    delta=evaluate_delta
    _probe_stationary=speed<.02 and body!=null and absf(body.velocity.y)<.02
    if _probe_exclude.is_empty() and body!=null:_probe_exclude.append(body.get_rid())
    var local_velocity:=body.global_basis.inverse()*body.velocity if body!=null else Vector3.ZERO
    var crouched:bool=crouch>.45 and not restraint.bound
    var wanted:=Actor.resolve_direction(Vector2(local_velocity.x,local_velocity.z),crouched,speed>1.85)
    if speed<.08:wanted="crouch_idle" if crouched else "idle"
    # Resolve direction by bearing, not by rounding slow movement metres/second.
    elif Vector2(local_velocity.x,local_velocity.z).length()>.01:
        var d:=Vector2(local_velocity.x,local_velocity.z).normalized()
        wanted=Actor.resolve_direction(d*1.01,crouched,speed>1.85)
    movement=wanted
    var special:=""
    if pickup.active() and pickup.phase!="approach":special="__pickup__"
    elif restraint.mode not in ["none","standing_bound"]:special="__restraint__"
    elif pose_name()=="kneel":special="kneel_hands_up"
    elif pose_name()=="cuffed":special="cuffed_idle"
    elif pose_name()=="downed":special="crouch_ready"
    if special!="":
        if special in ["__restraint__","__pickup__"]:
            actor.animation_player.stop();_last_clip=special
        elif _last_clip!=special:actor.play_study_clip(special,0.0);_last_clip=special
        actor.movement_state="__special__"
        actor.animation_player.speed_scale=1.0
    else:
        if _last_clip!=wanted:actor.set_movement(wanted,.16);_last_clip=wanted
        var native_speed:float=Actor.MOTIONS.get(wanted,{}).get("speed",0.0)
        actor.animation_player.speed_scale=speed/native_speed if native_speed>.01 else 1.0
    actor.animation_player.advance(delta)
    jump_motion.apply(actor.skeleton)
    _perf_phase=Perf.phase("animation",_perf_phase)
    recoil=move_toward(recoil,0.0,delta*9.0)
    flinch=move_toward(flinch,0.0,delta*6.0)
    var sk:Skeleton3D=actor.skeleton
    _aim_mix=move_toward(_aim_mix,1.0 if pose_name()=="aim" and not restraint.bound else 0.0,delta*6.0)
    # Exact critically damped response: zero velocity at rest, soft entry/exit,
    # frame-rate-independent and continuous through left/right reversals.
    var lean_target:=0.0 if restraint.bound else clampf(lean,-1.0,1.0)
    var lean_error:=_lean_mix-lean_target
    var lean_step:=(_lean_velocity+18.0*lean_error)*delta
    var lean_decay:=exp(-18.0*delta)
    _lean_velocity=(_lean_velocity-18.0*lean_step)*lean_decay
    _lean_mix=lean_target+(lean_error+lean_step)*lean_decay
    _pitch_mix=lerpf(_pitch_mix,0.0 if restraint.bound else deg_to_rad(clampf(aim_pitch,-45.0,45.0)),1.0-exp(-delta*10.0))
    if special=="":
        # Add ready->aim upper-body local deltas after locomotion, preserving legs.
        var deltas:Array[Quaternion]=_upper_crouch_deltas if crouched else _upper_ready_deltas
        for n in _upper_bones.size():
            var i:int=_upper_bones[n]
            sk.set_bone_pose_rotation(i,sk.get_bone_pose_rotation(i)*Quaternion.IDENTITY.slerp(deltas[n],_aim_mix))
        var chest:=_bone("spine02")
        sk.set_bone_pose_rotation(chest,sk.get_bone_pose_rotation(chest)*Quaternion(Vector3.RIGHT,_pitch_mix-recoil*.055-flinch*.10)*Quaternion(Vector3.BACK,flinch_roll*flinch*.08))
        if not Solver.batched_limbs: sk.force_update_all_bone_transforms()
        # Neutral correction is faded out while moving; crouch/lean/restraint
        # keep their authored paths. Apply BEFORE contact/weapon/turn solvers.
        UpperBody.natural_stand(sk,(1.0-smoothstep(.04,.35,speed))*(1.0-(0.0 if restraint.bound else clampf(crouch,0,1))) if not crouched else 0.0,not Solver.batched_limbs)
        Actor.lower_right_elbow(sk)
        var right:=sk.get_bone_global_pose(_bone("wrist.R"))
        Solver.arm(sk,"L",right*actor.support_grip,_bone_point("lowerarm01.L"),not Solver.batched_limbs)
        _carry_ready=lerpf(_carry_ready,1.0-_aim_mix,1.0-exp(-delta*10.0))
        var run_target:float=(1.0-_aim_mix)*clampf((speed-1.85)/.70,0.0,1.0) if wanted=="run_forward" else 0.0
        _run_carry=lerpf(_run_carry,run_target,1.0-exp(-delta*10.0))
        var phase:float=actor.animation_player.current_animation_position/maxf(actor.animation_player.current_animation_length,.001)
        UpperBody.weapon_carry(sk,actor.support_grip,_carry_ready,_run_carry,phase,-_pitch_mix,_butt_in_hand,not Solver.batched_limbs)
        tactical.apply_current(sk,actor.support_grip)
        Actor.lean_from_waist(sk,-_lean_mix*deg_to_rad(35.0))
        if jump_motion.active():turn.reset()
        else:turn.apply(sk,body.global_transform if body!=null else global_transform,delta,speed,crouched)
        _perf_phase=Perf.phase("upper_body",_perf_phase)
        _contact_feet(body,sk)
        _perf_phase=Perf.phase("feet",_perf_phase)
        _apply_gaze(delta)
        UpperBody.aim_head_toward_weapon(sk,_aim_mix,not Solver.batched_limbs)
        cue.apply_arm(sk)
    if special!="":turn.reset()
    if restraint.mode=="standing_bound":
        restraint_pose.bind_hands(sk)
    elif restraint.mode!="none":_apply_restraint(tick_delta)
    if pickup.active():pickup.apply(self)
    if _gun!=null:
        for mesh:MeshInstance3D in actor.weapon_meshes:mesh.visible=not pickup.active() and _gun.visible and (special=="" or (restraint.mode=="surrender" and not restraint.weapon_released) or (restraint.mode=="cuff" and not restraint.weapon_released))
    if get_parent() is Hostage:
        for mesh:MeshInstance3D in actor.weapon_meshes:mesh.visible=false
    _perf_phase=Perf.phase("actions_head",_perf_phase)
    _sync_ports()
    _perf_phase=Perf.phase("ports_hitboxes",_perf_phase)
    death_handoff.capture(sk,body.velocity if body!=null else Vector3.ZERO,delta)
    _perf_phase=Perf.phase("death_capture",_perf_phase)
    if _muzzle!=null:
        var wrist:=sk.get_bone_global_pose(_bone("wrist.R"))
        _muzzle.global_position=sk.to_global(wrist*_muzzle_in_hand)
        var forward:Vector3=(sk.global_basis*wrist.basis*Vector3.UP).normalized()
        if absf(forward.dot(Vector3.UP))<.98:_muzzle.global_basis=Basis.looking_at(forward,Vector3.UP)
    if speed>.08 and special=="" and (body==null or body.is_on_floor()) and not jump_motion.active():
        var duration:float=Actor.MOTIONS[wanted].cycle
        _step_clock+=delta*actor.animation_player.speed_scale/(duration*.5)
        if _step_clock>=1.0:step_serial+=int(_step_clock);_step_clock=fmod(_step_clock,1.0)
    else:_step_clock=0.0
    Perf.phase("attachments_steps",_perf_phase)
    if Perf.enabled:Perf.note("total",Time.get_ticks_usec()-_perf_total)
    Perf.report_if_due()
func _presentation_tier(body:CharacterBody3D,speed:float) -> int:
    _probe_ttl=.10
    if body==null:return 0
    # Full-rate for all moving actors, transitions and any actor with a live aim.
    if speed>=.02 or _gaze_valid or pose_name()=="aim":return 0
    if restraint.mode in ["cuffed","tied"]:return 2
    if not UpdateBudget.lod_enabled:return 0
    var camera:=get_viewport().get_camera_3d()
    if camera==null:return 0
    var center:=global_position+Vector3.UP*.9
    if camera.global_position.distance_squared_to(center)<900.0:return 0
    _probe_ttl=.20
    # A complete bounding sphere must be outside at least one frustum plane.
    # Axis/point samples can misclassify partially visible actors at screen corners.
    for plane:Plane in camera.get_frustum():
        if plane.distance_to(center)>1.5:return 1
    return 0
func _contact_feet(body:CharacterBody3D,sk:Skeleton3D) -> void:
    ground_contacts=0
    if body==null or not body.is_on_floor():return
    var space:=body.get_world_3d().direct_space_state
    for side:String in ["L","R"]:
        var index:=_bone("foot."+side)
        var foot:=sk.get_bone_global_pose(index)
        var world:=sk.to_global(foot.origin)
        var hit:Dictionary={}
        if UpdateBudget.enabled:hit=_ground_cache.read(side,world,body.global_transform,_pose_clock,_probe_stationary)
        if hit.is_empty():
            var ray:=PhysicsRayQueryParameters3D.create(world+Vector3.UP*.35,world-Vector3.UP*.55,1,_probe_exclude)
            hit=space.intersect_ray(ray)
            Perf.count("foot_rays")
            if UpdateBudget.enabled and _probe_stationary:
                _ground_cache.store(side,hit,world,body.global_transform,_pose_clock,_probe_ttl)
        else:Perf.count("cached_foot_rays")
        if hit.is_empty():continue
        var ground_y:float=hit.position.y
        var correction:=ground_y-body.global_position.y
        if absf(correction)>.35:continue
        foot.origin=sk.to_local(world+Vector3.UP*correction)
        var knee:=_bone_point("lowerleg01."+side)+Vector3(0,0,.3)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,knee,not Solver.batched_limbs)
        ground_contacts+=1
func _sync_ports() -> void:
    var sk:Skeleton3D=actor.skeleton
    sk.force_update_all_bone_transforms()
    for port:String in PORTS:
        var index:=_bone(PORTS[port])
        if index<0:continue
        var frame:=sk.global_transform*sk.get_bone_global_pose(index)
        if ENDS.has(port):
            var endpoint:=sk.to_global(_bone_point(ENDS[port]))
            var y:Vector3=(frame.origin-endpoint).normalized()
            var z:=global_basis.z;var x:=y.cross(z).normalized();z=x.cross(y).normalized()
            frame.basis=Basis(x,y,z)
        else:
            if not _port_basis_offsets.has(port):_port_basis_offsets[port]=frame.basis.inverse()*global_basis
            frame.basis=frame.basis*_port_basis_offsets[port]
        (joints[port] as Node3D).global_transform=frame
    if not _configured_boxes and get_parent().has_meta("hitboxes"):
        for area:Area3D in get_parent().get_meta("hitboxes"):
            var port:=String(area.get_parent().name)
            var cs:=area.get_child(0) as CollisionShape3D
            if cs==null:continue
            if ENDS.has(port):
                var a:=sk.to_global(_bone_point(PORTS[port]));var b:=sk.to_global(_bone_point(ENDS[port]))
                cs.position.y=-a.distance_to(b)*.5
                var shape:=cs.shape.duplicate() as BoxShape3D;shape.size.y=a.distance_to(b)+.035;cs.shape=shape
            elif port=="Head":cs.position.y=.04
            _hit_areas.append(area)
            _hit_shapes.append(cs)
        for port:String in PORTS:
            for child:Node in (joints[port] as Node3D).get_children():
                if child is MeshInstance3D and String(child.name).begins_with("Eye_"):child.visible=false
        _configured_boxes=true
    _commit_hitboxes()
func _commit_hitboxes() -> void:
    # Node3D notifications are deferred; hitscan can run later in THIS physics
    # step. Commit native joint/Area/shape transforms before exposing the pose.
    # Do not wait for a render frame or ask PhysicsServer to move the actor.
    for area:Area3D in _hit_areas:
        if is_instance_valid(area):area.force_update_transform()
    for shape:CollisionShape3D in _hit_shapes:
        if is_instance_valid(shape):shape.force_update_transform()
func _on_death_visual_removed() -> void:
    # Registry owns the disposable skin, not the gameplay CharacterBody.
    # Keep dead actors available to mission accounting, but hide legacy attachments.
    if is_instance_valid(actor) and is_instance_valid(actor.animation_player):
        actor.animation_player.stop()
        actor.animation_player.clear_caches()
    actor=null
    visible=false
func _exit_tree() -> void:
    tactical.cancel();death_handoff.reset()
    if pickup.active():pickup.abort("owner_removed")
    if is_instance_valid(actor) and is_instance_valid(actor.animation_player):
        # The primary head's imported RESET tracks must release their targets
        # before native MeshInstance3D materials are disposed (Dummy renderer too).
        actor.animation_player.stop()
        actor.animation_player.clear_caches()

func drop_visual_weapon(legacy:Node3D) -> RigidBody3D:
    # Snapshot the actual skinned prop, so discarded weapons match the held one.
    var source:=Node3D.new();add_child(source)
    # Bound the snapshot in barrel-aligned coordinates, not compatibility-hand
    # coordinates: the imported rifle points along native wrist +Y.
    var hand:Transform3D=actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(_bone("wrist.R"))
    source.global_transform=Transform3D(Basis.looking_at(hand.basis.y.normalized(),hand.basis.z.normalized()),legacy.global_position)
    var to_source:Transform3D=source.global_transform.affine_inverse()*actor.skeleton.global_transform
    for mesh:MeshInstance3D in actor.weapon_meshes:
        var baked:=_bake_prop_cpu(mesh,to_source)
        var copy:=MeshInstance3D.new();copy.mesh=baked;source.add_child(copy)
        # Vertices are already in the barrel-aligned source frame. Bounding
        # a tilted skeleton-space AABB first would enlarge the dropped collider.
        copy.transform=Transform3D.IDENTITY
        for i in mesh.mesh.get_surface_count():copy.set_surface_override_material(i,mesh.get_active_material(i))
    var result:=Effects.drop_prop(source)
    result.set_meta("pickup_grip",result.global_transform.affine_inverse()*hand)
    # Dropped rifles live on their own layer (bit 128): nothing collides with it,
    # only the player's bullet ray queries it — shooting a gun kicks it away.
    # Loot scanning also uses the group; eviction by Effects frees it out cleanly.
    result.collision_layer=128
    result.add_to_group("dropped_weapons")
    # Surrender rifles are gameplay objects, not a nine-second cosmetic effect.
    # Keep their normal ground physics; only pause cosmetic expiry while owned.
    if get_parent() is Enemy and restraint.mode=="surrender":
        for child:Node in result.get_children():
            if child is Timer and is_equal_approx(child.wait_time,Effects.PROP_LIFE):child.stop()
        var prop_weak:WeakRef=weakref(result)
        get_parent().tree_exiting.connect(func():
            var remaining=prop_weak.get_ref()
            if is_instance_valid(remaining):remaining.queue_free(), CONNECT_ONE_SHOT)
    source.free()
    if restraint.mode=="surrender":RestraintPose.toss_released_weapon(result,global_basis,_toss_rng)
    legacy.visible=false
    for mesh:MeshInstance3D in actor.weapon_meshes:mesh.visible=false
    return result

func _bake_prop_cpu(mesh:MeshInstance3D,bake_space:Transform3D=Transform3D.IDENTITY) -> ArrayMesh:
    # CPU skinning also works before rendering / on headless servers.
    var sk:Skeleton3D=actor.skeleton
    var result:=ArrayMesh.new()
    # Snapshot once per bind, not once per weighted vertex. This cache is local
    # to this bake: no stale pose can leak across surrender/death/other actors.
    var bind_frames:Array[Transform3D]=[]
    for bind in mesh.skin.get_bind_count():
        var bone:=mesh.skin.get_bind_bone(bind)
        if bone<0:bone=sk.find_bone(mesh.skin.get_bind_name(bind))
        bind_frames.append(sk.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(bind))
    for surface in mesh.mesh.get_surface_count():
        var arrays:=mesh.mesh.surface_get_arrays(surface)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
        var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
        var influences:=bones.size()/vertices.size()
        # A rigid surface can use packed vector transforms. Validate every
        # influence first, and keep bind and bake operations in reference order.
        var rigid:=_rigid_bind(bones,weights,vertices.size())
        if rigid>=0:
            var frame:Transform3D=bind_frames[rigid]
            vertices=bake_space*(frame*vertices)
            if not normals.is_empty():
                normals=Transform3D(bake_space.basis,Vector3.ZERO)*(Transform3D(frame.basis,Vector3.ZERO)*normals)
                for v in normals.size():normals[v]=normals[v].normalized()
        else:
            for v in vertices.size():
                var point:=Vector3.ZERO;var normal:=Vector3.ZERO
                for k in int(influences):
                    var index:int=v*int(influences)+k;var weight:=weights[index]
                    if weight<=0.0:continue
                    var bind:=bones[index]
                    var transform:Transform3D=bind_frames[bind]
                    point+=(transform*vertices[v])*weight
                    if not normals.is_empty():normal+=transform.basis*normals[v]*weight
                vertices[v]=bake_space*point
                if not normals.is_empty():normals[v]=(bake_space.basis*normal).normalized()
        arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_BONES]=null;arrays[Mesh.ARRAY_WEIGHTS]=null;arrays[Mesh.ARRAY_TANGENT]=null
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

static func _rigid_bind(bones:PackedInt32Array,weights:PackedFloat32Array,count:int) -> int:
    if count==0 or bones.size()!=4*count or weights.size()!=bones.size():return -1
    var first:=bones[0]
    for i in range(0,bones.size(),4):
        if bones[i]!=first or weights[i]!=1.0 or weights[i+1]!=0.0 or weights[i+2]!=0.0 or weights[i+3]!=0.0:return -1
    return first
