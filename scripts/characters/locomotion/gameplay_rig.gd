extends HumanoidRig
## Production visual adapter: gameplay keeps its joint ports and state ownership.
## Ordered writers: manual AnimationPlayer, then contact/aim correction, then ports.
const Actor=preload("res://scripts/characters/locomotion/locomotion_study.gd")
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
const TeammateCue=preload("res://scripts/characters/actions/teammate_cue.gd")
const TurnInPlace=preload("res://scripts/characters/actions/turn_in_place.gd")
const WeaponPickup=preload("res://scripts/characters/actions/weapon_pickup.gd")
const Restraint=preload("res://scripts/characters/actions/restraint_timeline.gd")
const RestraintPose=preload("res://scripts/characters/actions/restraint_pose.gd")
const UpperBody=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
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
var restraint=Restraint.new()
var pickup=WeaponPickup.new()
var restraint_pose=RestraintPose.new()
var _toss_rng:=RandomNumberGenerator.new()
var _restraint_entry:Array[Transform3D]=[]
var _restraint_feet:Dictionary={}
var _restraint_hands:Dictionary={}
# --- P5 continuous locomotion blending (visual only; gameplay keeps `movement`) ---
const VIS_HALFLIFE:=.08      ## visual velocity spring (s); hides AI velocity jitter
const MIN_CADENCE:=.22       ## below this playback rate the stride shrinks toward idle instead
const RUN_BLEND:=Vector2(1.55,2.15)
const SPRINT_BLEND:=Vector2(2.75,3.75)
const CROUCH_BLEND_TIME:=.30
const STEP_TIME:=.30
const STEP_LIFT:=.065
const STEP_TRIGGER:=Vector2(.13,.42)  ## metres / radians before an idle foot re-plants
const STEP_SETTLE:=Vector2(.035,.14)
const INERTIA_GAIN:=.016
const INERTIA_LIMIT:=.06
static var _blend_bones:PackedInt32Array=PackedInt32Array()
static var _clip_tracks:Dictionary={}
static var _sector_clips:Array=[]
var _smooth_w:Dictionary={}
var _planted:Dictionary={}
var _planted_ref:=Transform3D.IDENTITY
const REPIN_FADE:=.07
const WEIGHT_TAU:=.09
const CADENCE_COMP_MAX:=1.6
const CADENCE_TAU:=.12
const REVERSAL_DOT:=-.5
const REVERSAL_MIN_SPEED:=.35
var _prev_vel:=Vector2.ZERO
var _cad_vel:=Vector2.ZERO
var blend_weights:Dictionary={}   ## exposed for probes: animation path -> weight
var visual_phase:=0.0
var _phase_total:=0.0
var _vis_vel:=Vector3.ZERO
var _vis_acc:=Vector3.ZERO
var _crouch_mix:=0.0
var _primary:=""
var _inertia:=Vector2.ZERO
var _lock_mix:=0.0
var _locks:Dictionary={}
var _step_side:=""
var _step_u:=0.0
var _step_from:=Transform3D.IDENTITY
var _settle_side:=""
var _last_half:=0
var _gait_w_prev:=0.0
var _raw_speed:=0.0
static var _sole_local:Dictionary={}
static var _leg_length:=0.0
var _stance:Dictionary={}
const STANCE_HEIGHT:=.02     ## sole point closer than this to the floor counts as planted
const STANCE_MAX_OFFSET:=.28
const REPLANT_RATE:=16.0
const REPLANT_LIFT:=.05
func _capture_restraint() -> void:
    _restraint_entry=Solver.snapshot(actor.skeleton)
    for side:String in ["L","R"]:
        _restraint_feet[side]=actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("foot."+side))
        _restraint_hands[side]=actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist."+side))
func begin_surrender(armed:bool) -> void:
    if restraint.begin_surrender(armed):_capture_restraint()
func begin_cuff(armed:bool) -> void:
    if restraint.begin_cuff(armed):_capture_restraint()
func initialize_hostage() -> void:
    restraint.initialize_hostage();_capture_restraint()
func rescue_hostage() -> void:restraint.rescue_hostage()
func cancel_restraint() -> void:restraint.interrupt()
func _apply_restraint(delta:float) -> void:
    restraint.advance(delta)
    if restraint.mode=="surrender" and restraint.clock<=Restraint.RELEASE_TIME:
        restraint_pose.lower_weapon(actor.skeleton,actor.support_grip,_butt_in_hand,_restraint_entry,restraint.sample().lower)
        # Cache the actual release hands so the next frame cannot pop to the
        # original raised/armed grip after the physical prop has detached.
        for side:String in ["L","R"]:_restraint_hands[side]=actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist."+side))
    else:restraint_pose.apply(actor.skeleton,restraint.sample(),_restraint_entry,_restraint_feet,_restraint_hands)
func set_gaze_target(point:Vector3,enabled:bool=true) -> void:
    _gaze_valid=enabled and point.is_finite()
    _gaze_target=point
func gaze_forward() -> Vector3:
    if actor==null:return -global_basis.z
    var sk:Skeleton3D=actor.skeleton
    return (sk.global_basis*sk.get_bone_global_pose(sk.find_bone("head")).basis.z).normalized()
func weapon_aligned(point:Vector3,tolerance_degrees:float=12.0) -> bool:
    if actor==null or restraint.mode!="none" or pickup.active():return false
    var sk:Skeleton3D=actor.skeleton
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    var muzzle:=sk.to_global(hand*_muzzle_in_hand)
    var to:=point-muzzle
    if to.length_squared()<.0001:return false
    var barrel:Vector3=(sk.global_basis*hand.basis.y).normalized()
    return barrel.dot(to.normalized())>=cos(deg_to_rad(tolerance_degrees))
func gaze_origin() -> Vector3:
    if actor==null:return global_position+Vector3.UP*1.55
    var sk:Skeleton3D=actor.skeleton
    var head:=sk.to_global(Solver.point(sk,"head"))
    var eyes:=sk.to_global((Solver.point(sk,"eye.L")+Solver.point(sk,"eye.R"))*.5)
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
    UpperBody.orient_head(actor.skeleton,facing)
func build(materials:Dictionary) -> void:
    super.build(materials)
    _toss_rng.seed=hash(str(get_parent().get_path()))
    joint("Root").visible=false
    # Flatten compatibility ports; their new transforms come from the visible skin.
    for key:String in joints:
        if key!="Root":(joints[key] as Node3D).reparent(self,true)
    for port:String in joints:
        for child:Node in (joints[port] as Node3D).get_children():
            if child is MeshInstance3D:_legacy_meshes.append(child);child.visible=false
    actor=Actor.new();actor.name="SkinnedCharacter";add_child(actor)
    if not actor.movement_ready:
        push_error("Gameplay character could not load: "+actor.load_failure);return
    actor.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    var contract:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/hold/prop-contract.json"))
    var m:Array=contract.muzzle;_muzzle_in_hand=Vector3(m[0],m[1],m[2])
    var butt:Array=contract.butt;_butt_in_hand=Vector3(butt[0],butt[1],butt[2])
    _ready_pose=actor.pose_cache.ready_idle;_aim_pose=actor.pose_cache.aim_idle
    restraint_pose.build(actor.skeleton,actor.pose_cache)
    cue.build(actor.skeleton,actor.pose_cache)
    _tint(materials)
    _sync_ports()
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
func update(delta:float,speed:float) -> void:
    if actor==null or not actor.movement_ready:return
    _planted.clear()
    if _gun==null:
        _gun=joint("Hand_R").get_node_or_null("WeaponMount")
        if _gun!=null:
            for child:Node in _gun.get_children():
                if child is Node3D and not child is MeshInstance3D:_muzzle=child
                elif child is MeshInstance3D:child.visible=false
    var body:=get_parent() as CharacterBody3D
    var local_velocity:=body.global_basis.inverse()*body.velocity if body!=null else Vector3.ZERO
    var crouched:=crouch>.45
    var wanted:=Actor.resolve_direction(Vector2(local_velocity.x,local_velocity.z),crouched,speed>1.85)
    if speed<.08:wanted="crouch_idle" if crouched else "idle"
    # Resolve direction by bearing, not by rounding slow movement metres/second.
    elif Vector2(local_velocity.x,local_velocity.z).length()>.01:
        var d:=Vector2(local_velocity.x,local_velocity.z).normalized()
        wanted=Actor.resolve_direction(d*1.01,crouched,speed>1.85)
    movement=wanted
    var special:=""
    if pickup.active() and pickup.phase!="approach":special="__pickup__"
    elif restraint.mode!="none" and not (restraint.mode=="standing_bound" and speed>.08):special="__restraint__"
    elif pose_name()=="kneel":special="kneel_hands_up"
    elif pose_name()=="cuffed":special="cuffed_idle"
    elif pose_name()=="downed":special="crouch_ready"
    if special!="":
        if special in ["__restraint__","__pickup__"]:
            actor.animation_player.stop();_last_clip=special
        elif _last_clip!=special:actor.play_study_clip(special,0.0);_last_clip=special
        actor.movement_state="__special__"
        actor.animation_player.speed_scale=1.0
    var planar:=Vector3(body.velocity.x,0,body.velocity.z) if body!=null else Vector3.ZERO
    if body!=null and planar.length()<.001 and speed>.08:planar=-body.global_basis.z*speed
    _raw_speed=speed
    _spring_velocity(planar,delta)
    _crouch_mix=move_toward(_crouch_mix,1.0 if crouched else 0.0,delta/CROUCH_BLEND_TIME)
    if special!="":
        actor.animation_player.advance(delta)
        blend_weights={}
    else:
        # Continuous 8-bearing / walk-run / stand-crouch blend over phase-aligned
        # clips (visual only; gameplay keeps `movement`).
        var from_special:=_last_clip!="" and not _last_clip.begins_with("move/") and not _last_clip.begins_with("hold/") and not _last_clip in ["idle","crouch_idle"]
        _advance_locomotion(body,delta,from_special)
    cue.advance(delta,ack_safe and special=="",gesture_safe and speed<.30)
    recoil=move_toward(recoil,0.0,delta*9.0)
    flinch=move_toward(flinch,0.0,delta*6.0)
    var sk:Skeleton3D=actor.skeleton
    _aim_mix=move_toward(_aim_mix,1.0 if pose_name()=="aim" else 0.0,delta*6.0)
    # Exact critically damped response: zero velocity at rest, soft entry/exit,
    # frame-rate-independent and continuous through left/right reversals.
    var lean_target:=clampf(lean,-1.0,1.0)
    var lean_error:=_lean_mix-lean_target
    var lean_step:=(_lean_velocity+18.0*lean_error)*delta
    var lean_decay:=exp(-18.0*delta)
    _lean_velocity=(_lean_velocity-18.0*lean_step)*lean_decay
    _lean_mix=lean_target+(lean_error+lean_step)*lean_decay
    _pitch_mix=lerpf(_pitch_mix,deg_to_rad(clampf(aim_pitch,-45.0,45.0)),1.0-exp(-delta*10.0))
    if special=="":
        # Add ready->aim upper-body local deltas after locomotion, preserving legs.
        var rest_ready:Array=actor.pose_cache.crouch_ready if crouched else _ready_pose
        var rest_aim:Array=actor.pose_cache.crouch_aim if crouched else _aim_pose
        for i in sk.get_bone_count():
            var name:=String(sk.get_bone_name(i))
            if name.begins_with("upperarm") or name.begins_with("lowerarm") or name.begins_with("wrist") or name.begins_with("clavicle") or name=="head":
                var a:Quaternion=rest_ready[i].basis.get_rotation_quaternion()
                var b:Quaternion=rest_aim[i].basis.get_rotation_quaternion()
                var q:=a.inverse()*b
                sk.set_bone_pose_rotation(i,sk.get_bone_pose_rotation(i)*Quaternion.IDENTITY.slerp(q,_aim_mix))
        var chest:=sk.find_bone("spine02")
        sk.set_bone_pose_rotation(chest,sk.get_bone_pose_rotation(chest)*Quaternion(Vector3.RIGHT,_pitch_mix-recoil*.055-flinch*.10)*Quaternion(Vector3.BACK,flinch_roll*flinch*.08))
        sk.force_update_all_bone_transforms()
        # Neutral correction is faded out while moving; crouch/lean/restraint
        # keep their authored paths. Apply BEFORE contact/weapon/turn solvers.
        UpperBody.natural_stand(sk,(1.0-smoothstep(.04,.35,speed))*(1.0-clampf(crouch,0,1)) if not crouched else 0.0)
        Actor.lower_right_elbow(sk)
        var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        Solver.arm(sk,"L",right*actor.support_grip,Solver.point(sk,"lowerarm01.L"))
        _carry_ready=lerpf(_carry_ready,1.0-_aim_mix,1.0-exp(-delta*10.0))
        var run_target:float=(1.0-_aim_mix)*(float(blend_weights.get("move/run_forward",0.0))+float(blend_weights.get("move/sprint_forward",0.0)))
        _run_carry=lerpf(_run_carry,run_target,1.0-exp(-delta*10.0))
        var phase:float=visual_phase
        UpperBody.weapon_carry(sk,actor.support_grip,_carry_ready,_run_carry,phase,-_pitch_mix,_butt_in_hand)
        Actor.lean_from_waist(sk,-_lean_mix*deg_to_rad(35.0))
        _apply_inertia(sk,delta)
        _stance_lock(body,sk,delta)
        _idle_feet(sk,delta)
        turn.apply(sk,body.global_transform if body!=null else global_transform,delta,speed,crouched)
        _contact_feet(body,sk)
        _record_planted(body,sk)
        _apply_gaze(delta)
        UpperBody.aim_head_toward_weapon(sk,_aim_mix)
        cue.apply_arm(sk)
    if special!="":turn.reset()
    if restraint.mode=="standing_bound" and speed>.08:
        restraint_pose.bind_hands(sk)
    elif restraint.mode!="none":_apply_restraint(delta)
    if pickup.active():pickup.apply(self)
    if _gun!=null:
        for mesh:MeshInstance3D in actor.weapon_meshes:mesh.visible=not pickup.active() and _gun.visible and (special=="" or (restraint.mode=="surrender" and not restraint.weapon_released) or (restraint.mode=="cuff" and not restraint.weapon_released))
    if get_parent() is Hostage:
        for mesh:MeshInstance3D in actor.weapon_meshes:mesh.visible=false
    _sync_ports()
    if _muzzle!=null:
        var wrist:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        _muzzle.global_position=sk.to_global(wrist*_muzzle_in_hand)
        var forward:Vector3=(sk.global_basis*wrist.basis*Vector3.UP).normalized()
        if absf(forward.dot(Vector3.UP))<.98:_muzzle.global_basis=Basis.looking_at(forward,Vector3.UP)
## Critically damped spring on the world planar velocity (Holden, "Spring-It-On").
## The visual layer reads the smoothed value, so clip weights, cadence and lean
## carry inertia while gameplay velocity stays authoritative.
func _spring_velocity(goal:Vector3,dt:float) -> void:
    var y:=2.0*.69314718/maxf(VIS_HALFLIFE,.0001)
    var j0:=_vis_vel-goal
    var j1:=_vis_acc+j0*y
    var e:=exp(-y*dt)
    _vis_vel=e*(j0+j1*dt)+goal
    _vis_acc=e*(_vis_acc-j1*y*dt)
static func _sector_table() -> Array:
    if _sector_clips.is_empty():
        for crouch_i in 2:
            var row:=[]
            for k in 8:
                var a:=k*PI*.25
                row.append(Actor.resolve_direction(Vector2(sin(a),-cos(a))*1.01,crouch_i==1,false))
            _sector_clips.append(row)
    return _sector_clips
## Target weights per animation path for one posture (0 stand / 1 crouch).
func _posture_weights(local:Vector2,s:float,crouch_i:int,out:Dictionary,scale:float,rate:Array) -> void:
    var idle_path:="move/crouch_idle" if crouch_i==1 else "hold/ready_idle"
    if s<.02:
        out[idle_path]=out.get(idle_path,0.0)+scale;return
    var a:=atan2(local.x,-local.y)
    var k:=a/(PI*.25)
    var i0:=floori(k)
    var t:=k-float(i0)
    # Pure clips within +-9 deg of each authored bearing; blend only in between.
    t=Actor.smooth01((t-.2)/.6)
    var table:Array=_sector_table()[crouch_i]
    var local_w:={}
    local_w["move/"+table[posmod(i0,8)]]=1.0-t
    local_w["move/"+table[posmod(i0+1,8)]]=local_w.get("move/"+table[posmod(i0+1,8)],0.0)+t
    if crouch_i==0 and local_w.has("move/walk_forward"):
        var r:=Actor.smooth01((s-RUN_BLEND.x)/(RUN_BLEND.y-RUN_BLEND.x))
        var wf:float=local_w["move/walk_forward"]
        local_w["move/walk_forward"]=wf*(1.0-r);local_w["move/run_forward"]=wf*r
        # Above the run clip's speed the stride lengthens (sprint clip) instead
        # of the legs spinning ever faster.
        var q:=Actor.smooth01((s-SPRINT_BLEND.x)/(SPRINT_BLEND.y-SPRINT_BLEND.x))
        if q>0.0:local_w["move/run_forward"]=wf*r*(1.0-q);local_w["move/sprint_forward"]=wf*r*q
    var stride:=0.0;var native:=0.0;var wsum:=0.0
    for path:String in local_w:
        var spec:Dictionary=Actor.MOTIONS[path.trim_prefix("move/")]
        stride+=local_w[path]*spec.speed*spec.cycle;native+=local_w[path]*spec.speed;wsum+=local_w[path]
    stride/=wsum;native/=wsum
    var ratio:=s/native
    var idle_w:=0.0
    var travel:=s
    if ratio<MIN_CADENCE:
        idle_w=1.0-ratio/MIN_CADENCE;travel=native*MIN_CADENCE
    for path:String in local_w:out[path]=out.get(path,0.0)+local_w[path]*(1.0-idle_w)*scale
    if idle_w>0.0:out[idle_path]=out.get(idle_path,0.0)+idle_w*scale
    rate[0]+=scale*travel/stride;rate[1]+=scale
func _advance_locomotion(body:CharacterBody3D,delta:float,from_special:bool) -> void:
    var ap:AnimationPlayer=actor.animation_player
    # Hard reversal (AI flips velocity in one tick): the visual spring would pass
    # through a cancelling mirrored blend. Instead jump straight to the opposite
    # clip at the time-mirrored phase (stance - p), where both feet are exactly
    # where they already are, so nothing slides or pops.
    var reversed:=false
    if body!=null:
        var now_v:=Vector2(body.velocity.x,body.velocity.z)
        if _prev_vel.length()>REVERSAL_MIN_SPEED and now_v.length()>REVERSAL_MIN_SPEED and _prev_vel.normalized().dot(now_v.normalized())<REVERSAL_DOT and _is_gait(_primary):
            _vis_vel=Vector3(now_v.x,0,now_v.y);_vis_acc=Vector3.ZERO
            var lv:=body.global_basis.inverse()*_vis_vel
            _cad_vel=Vector2(lv.x,lv.z)
            reversed=true
        _prev_vel=now_v
    var local3:=body.global_basis.inverse()*_vis_vel if body!=null else Vector3.ZERO
    var local:=Vector2(local3.x,local3.z)
    var s:=local.length()
    var weights:={}
    var rate:=[0.0,0.0]
    var cm:=Actor.smooth01(_crouch_mix)
    if cm<1.0:_posture_weights(local,s,0,weights,1.0-cm,rate)
    if cm>0.0:_posture_weights(local,s,1,weights,cm,rate)
    # Cadence follows the body's actual (unsmoothed) velocity, so the stance
    # foot travels exactly with the body during starts/stops/reversals; only the
    # clip choice is smoothed. Otherwise the lag (v x halflife) piles up in the
    # foot lock and is released as a visible slide.
    var raw3:=body.global_basis.inverse()*Vector3(body.velocity.x,0,body.velocity.z) if body!=null else Vector3.ZERO
    if body!=null and raw3.length()<.001 and _raw_speed>.08:raw3=Vector3(0,0,-_raw_speed)
    var raw_now:=Vector2(raw3.x,raw3.z)
    # Noise-gated filter: genuine velocity changes (starts, stops, reversals)
    # pass almost at once; small per-tick AI jitter is low-passed so it does
    # not modulate cadence (that reads as leg shake at run speeds).
    var jump:=(raw_now-_cad_vel).length()
    var gate:=smoothstep(.06+.05*raw_now.length(),.25+.12*raw_now.length(),jump)
    _cad_vel=_cad_vel.lerp(raw_now,lerpf(1.0-exp(-delta/CADENCE_TAU),.7,gate))
    var raw:=_cad_vel
    var raw_rate:=[0.0,0.0]
    var scratch_w:={}
    if cm<1.0:_posture_weights(raw,raw.length(),0,scratch_w,1.0-cm,raw_rate)
    if cm>0.0:_posture_weights(raw,raw.length(),1,scratch_w,cm,raw_rate)
    var dphase:float=raw_rate[0]/maxf(raw_rate[1],.0001)
    # AI writes velocity instantly (reversals, nav corners). Clip weights follow
    # their targets with a short exponential response so the pose never jumps
    # between mirrored clips in one frame.
    var k:=1.0-exp(-delta/WEIGHT_TAU)
    if reversed:
        var tb:="";var tw:=-1.0
        for path:String in weights:if weights[path]>tw:tb=path;tw=weights[path]
        if _is_gait(tb):
            visual_phase=fposmod(float(Actor.MOTIONS[tb.trim_prefix("move/")].stance)-visual_phase,1.0)
            _smooth_w={};k=1.0;_primary=""
    for path:String in weights:if not _smooth_w.has(path):_smooth_w[path]=0.0
    var total:=0.0
    for path:String in _smooth_w.keys():
        var w:float=lerpf(_smooth_w[path],weights.get(path,0.0),k)
        if w<.002 and not weights.has(path):_smooth_w.erase(path);continue
        _smooth_w[path]=w;total+=w
    weights={}
    for path:String in _smooth_w:weights[path]=_smooth_w[path]/maxf(total,.0001)
    # The smoothed blend (still part idle / a different stride while weights
    # settle) moves the stance foot by sum(w*stride) per cycle; scale cadence so
    # that matches the body's real ground speed (bounded), otherwise starts and
    # speed changes leave the planted foot slower than the body -> slide.
    # Measured along the real travel direction: mirrored clips mid-blend
    # (reversals) cancel, so cadence rises and the feet re-plant quickly.
    var stride_vec:=Vector2.ZERO
    for path:String in weights:
        if _is_gait(path):
            var spec:Dictionary=Actor.MOTIONS[path.trim_prefix("move/")]
            var dir:Vector3=spec.dir
            stride_vec+=Vector2(-dir.x,-dir.z)*(weights[path]*spec.speed*spec.cycle)
    if raw.length()>.02:
        var eff_stride:=stride_vec.dot(raw.normalized())
        if eff_stride>.0001:dphase=minf(raw.length()/eff_stride,maxf(dphase,.0001)*CADENCE_COMP_MAX)
        else:dphase=maxf(dphase,.0001)*CADENCE_COMP_MAX
    # Start from rest at left mid-stance (phase .30): the left foot is
    # already planted under the body and takes the weight, the right one steps.
    var gait_w:=0.0
    for path:String in weights:if _is_gait(path):gait_w+=weights[path]
    if gait_w>.001 and _gait_w_prev<=.001:visual_phase=.30
    _gait_w_prev=gait_w
    var best:="";var best_w:=-1.0
    for path:String in weights:
        if weights[path]>best_w:best=path;best_w=weights[path]
    if best!=_primary or from_special:
        var clip:=best.trim_prefix("move/") if best.begins_with("move/") else "idle"
        actor.set_movement(clip,.16 if from_special else 0.0)
        if best.begins_with("move/") and not Actor.MOTIONS[clip].get("stationary",false):
            ap.seek(visual_phase*ap.current_animation_length,true)
        _primary=best;_last_clip=best
    var primary_gait:=_is_gait(_primary)
    if primary_gait:
        ap.speed_scale=dphase*ap.current_animation_length
        ap.advance(delta)
        var new_phase:=fposmod(ap.current_animation_position/ap.current_animation_length,1.0)
        _phase_total+=fposmod(new_phase-visual_phase,1.0)
        visual_phase=new_phase
    else:
        ap.speed_scale=1.0
        ap.advance(delta)
        visual_phase=fposmod(visual_phase+dphase*delta,1.0);_phase_total+=dphase*delta
    # Half-step events for footstep audio (L contact at phase 0, R at .5).
    var half:=floori(_phase_total*2.0)
    if half!=_last_half and s>.08:step_serial+=clampi(absi(half-_last_half),1,2)
    _last_half=half
    blend_weights=weights
    _overlay(weights,best_w if _primary==best else weights.get(_primary,0.0))
static func _is_gait(path:String) -> bool:
    return path.begins_with("move/") and Actor.MOTIONS.has(path.trim_prefix("move/")) and not Actor.MOTIONS[path.trim_prefix("move/")].get("stationary",false)
func _tracks_for(path:String) -> PackedInt32Array:
    if _clip_tracks.has(path):return _clip_tracks[path]
    var anim:Animation=actor.animation_player.get_animation(path)
    var sk:Skeleton3D=actor.skeleton
    var tracks:=PackedInt32Array()
    for b:int in _blend_bones:
        var np:=NodePath("CQB_CharacterRig/Skeleton3D:"+String(sk.get_bone_name(b)))
        tracks.append(anim.find_track(np,Animation.TYPE_POSITION_3D) if anim!=null else -1)
        tracks.append(anim.find_track(np,Animation.TYPE_ROTATION_3D) if anim!=null else -1)
    _clip_tracks[path]=tracks
    return tracks
## Bones that differ between any locomotion clip/posture; everything else (fingers,
## face) is identical across clips and is left to the AnimationPlayer.
func _ensure_blend_bones() -> void:
    if not _blend_bones.is_empty():return
    var sk:Skeleton3D=actor.skeleton
    var paths:=["hold/ready_idle","move/crouch_idle"]
    for clip:String in Actor.MOTIONS:
        if not Actor.MOTIONS[clip].has("lean"):paths.append("move/"+clip)
    var ref:Array=actor.pose_cache.ready_idle
    for b in sk.get_bone_count():
        var np:=NodePath("CQB_CharacterRig/Skeleton3D:"+String(sk.get_bone_name(b)))
        var differs:=false
        for path:String in paths:
            var anim:Animation=actor.animation_player.get_animation(path)
            if anim==null:continue
            var pt:int=anim.find_track(np,Animation.TYPE_POSITION_3D)
            var rt:int=anim.find_track(np,Animation.TYPE_ROTATION_3D)
            for k in 6:
                var time:float=anim.length*float(k)/6.0
                if rt>=0 and anim.rotation_track_interpolate(rt,time).angle_to(ref[b].basis.get_rotation_quaternion())>.003:differs=true;break
                if pt>=0 and anim.position_track_interpolate(pt,time).distance_to(ref[b].origin)>.001:differs=true;break
            if differs:break
        if differs:_blend_bones.append(b)
## Normalised incremental blend of the non-primary clips over the primary pose the
## AnimationPlayer just wrote. All gait clips share phase (L contact at 0).
func _overlay(weights:Dictionary,primary_w:float) -> void:
    _ensure_blend_bones()
    var sk:Skeleton3D=actor.skeleton
    var acc:=maxf(primary_w,0.0)
    for path:String in weights:
        if path==_primary:continue
        var w:float=weights[path]
        if w<.002:continue
        acc+=w
        var alpha:=w/acc
        var anim:Animation=actor.animation_player.get_animation(path)
        if anim==null:continue
        var time:float=visual_phase*anim.length if _is_gait(path) else 0.0
        var tracks:=_tracks_for(path)
        for n in _blend_bones.size():
            var b:int=_blend_bones[n]
            var pt:int=tracks[2*n];var rt:int=tracks[2*n+1]
            if pt>=0:sk.set_bone_pose_position(b,sk.get_bone_pose_position(b).lerp(anim.position_track_interpolate(pt,time),alpha))
            if rt>=0:sk.set_bone_pose_rotation(b,sk.get_bone_pose_rotation(b).slerp(anim.rotation_track_interpolate(rt,time),alpha))
    sk.force_update_all_bone_transforms()
## Upper body leans into the smoothed acceleration (start, stop, turn): a few
## degrees, low-passed, applied at the lowest spine joint above the pelvis.
func _apply_inertia(sk:Skeleton3D,delta:float) -> void:
    var a:=sk.global_basis.inverse()*_vis_acc
    var goal:=Vector2(clampf(a.z*INERTIA_GAIN,-INERTIA_LIMIT,INERTIA_LIMIT),clampf(-a.x*INERTIA_GAIN,-INERTIA_LIMIT,INERTIA_LIMIT))
    _inertia=_inertia.lerp(goal,1.0-exp(-delta*9.0))
    if _inertia.length()<.0005:return
    var bone:=sk.find_bone("spine05")
    if bone<0:return
    Solver.set_global_basis(sk,bone,Basis(Vector3.RIGHT,_inertia.x)*Basis(Vector3.BACK,_inertia.y)*sk.get_bone_global_pose(bone).basis)
## Moving-foot planting: while a sole point (heel or ball) of the animated foot is
## on the floor, it is pinned where it touched down, absorbing the residual slide
## from clip blending, cadence clamping and velocity smoothing. The correction
## fades out in the air (swing), where it is invisible.
func _stance_lock(body:CharacterBody3D,sk:Skeleton3D,delta:float) -> void:
    if _sole_local.is_empty():
        var scratch:=Solver.clone_skeleton(sk);add_child(scratch);Solver.apply(scratch,actor.pose_cache.ready_idle)
        for side:String in ["L","R"]:
            var ft:=scratch.get_bone_global_pose(scratch.find_bone("foot."+side))
            var ball:=scratch.get_bone_global_pose(scratch.find_bone("toe2-1."+side)).origin
            _sole_local[side]=[ft.affine_inverse()*Vector3(ft.origin.x,0,ft.origin.z-.06),ft.affine_inverse()*Vector3(ball.x,0,ball.z)]
        _leg_length=Solver.point(scratch,"upperleg01.L").distance_to(Solver.point(scratch,"lowerleg01.L"))+Solver.point(scratch,"lowerleg01.L").distance_to(Solver.point(scratch,"foot.L"))
        scratch.free()
    # Fully idle: the idle planter owns the feet. Otherwise the stance lock applies
    # in full so the hand-off from/to the idle plant keeps the feet in place.
    var weight:=0.0 if _lock_mix>=1.0 else 1.0
    if weight==0.0:
        _stance.clear();return
    var floor_y:=body.global_position.y if body!=null else sk.global_position.y
    for side:String in ["L","R"]:
        var bone:=sk.find_bone("foot."+side)
        var anim:=sk.global_transform*sk.get_bone_global_pose(bone)
        var st:Dictionary=_stance.get(side,{"locked":false,"anchor":Vector3.ZERO,"pivot":-1,"offset":Vector3.ZERO,"hop":0.0})
        var pts:=[anim*(_sole_local[side][0] as Vector3),anim*(_sole_local[side][1] as Vector3)]
        var pivot:=0 if pts[0].y<=pts[1].y else 1
        var pw:Vector3=pts[pivot]
        var offset:Vector3=st.offset
        var lift:=0.0
        if float(st.get("hop",0.0))>0.0:
            # Over-stretched plant: the foot is re-placed with a quick low step
            # (offset decays while it lifts) instead of skating along the floor.
            offset=offset*exp(-delta*REPLANT_RATE)
            var u:=1.0-clampf(offset.length()/float(st.hop),0.0,1.0)
            lift=REPLANT_LIFT*sin(PI*u)*clampf(float(st.hop)/.08,0.0,1.0)
            if offset.length()<.012:st.hop=0.0;offset=Vector3.ZERO
            st.locked=false
        elif weight>0.0 and pw.y-floor_y<STANCE_HEIGHT:
            if not st.locked and _locks.has(side):
                # Hand-off from the idle plant: keep the foot exactly where it stands.
                offset=(_locks[side] as Transform3D).origin-anim.origin;offset.y=0.0
                offset=offset.limit_length(STANCE_MAX_OFFSET)
            if not st.locked or st.pivot!=pivot:
                st.anchor=pw+offset;st.locked=true;st.pivot=pivot
            var want:Vector3=st.anchor-pw;want.y=0.0
            if want.length()>STANCE_MAX_OFFSET:
                st.locked=false;st.hop=offset.length();offset=offset*exp(-delta*REPLANT_RATE)
            else:offset=want
        else:
            st.locked=false;offset=offset*exp(-delta*14.0)
        st.offset=offset
        _stance[side]=st
        if offset.length()*weight<.0005 and lift<.0005:continue
        # Never pin a foot beyond the leg's reach: a straight knee makes the
        # two-bone solve degenerate (shin roll flips frame to frame).
        var hip:=sk.to_global(Solver.point(sk,"upperleg01."+side))
        var o:=offset*weight
        var a:=anim.origin-hip
        var reach:=maxf(_leg_length*.998,a.length())
        var cc:=a.length_squared()-reach*reach
        if cc>0.0:o=Vector3.ZERO
        elif (a+o).length()>reach:
            var aa:=o.length_squared();var bb:=2.0*a.dot(o)
            o*=clampf((-bb+sqrt(maxf(0.0,bb*bb-4.0*aa*cc)))/(2.0*aa),0.0,1.0)
        if o.length()<offset.length()*weight-.0001 and st.locked:
            st.anchor-=offset*weight-o;st.offset=o/maxf(weight,.001);_stance[side]=st
        anim.origin+=o+Vector3.UP*lift
        var local:=sk.global_transform.affine_inverse()*anim
        var knee:=Solver.point(sk,"lowerleg01."+side)+Vector3(0,0,.3)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,local,knee)
## Idle feet stay planted in the world. When the body turns or drifts far enough,
## one foot re-plants with a short arc (then the other settles), instead of the
## whole stance rotating rigidly under the character.
func _idle_feet(sk:Skeleton3D,delta:float) -> void:
    var idle_w:float=blend_weights.get("hold/ready_idle",0.0)+blend_weights.get("move/crouch_idle",0.0)
    # Plant as soon as gameplay has stopped (not when the smoothed visual speed
    # finally reaches zero): the feet freeze where they are and settle by stepping.
    var stopped:=idle_w>.9 or _raw_speed<.08
    _lock_mix=move_toward(_lock_mix,1.0 if stopped else 0.0,delta/(.08 if stopped else .15))
    if _lock_mix<=0.0:
        _locks.clear();_step_side="";_settle_side="";return
    if turn.active:
        # Planted step turns (turn_in_place) own the feet while the root yaws.
        _locks.clear();_step_side="";_settle_side="";return
    var anim:={}
    for side:String in ["L","R"]:
        anim[side]=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("foot."+side))
        if not _locks.has(side):_locks[side]=anim[side]
    if _step_side=="":
        var worst:="";var worst_e:=0.0
        for side:String in ["L","R"]:
            var e:=_foot_error(_locks[side],anim[side],side==_settle_side)
            if e>worst_e:worst=side;worst_e=e
        if worst_e>=1.0:
            _step_side=worst;_step_u=0.0;_step_from=_locks[worst];step_serial+=1
            _settle_side="R" if worst=="L" else "L"
    var targets:={}
    for side:String in ["L","R"]:
        var goal:Transform3D=_locks[side]
        if side==_step_side:
            _step_u=minf(1.0,_step_u+delta/STEP_TIME)
            var u:=Actor.min_jerk(_step_u)
            goal=_step_from.interpolate_with(anim[side],u)
            goal.origin.y+=STEP_LIFT*pow(sin(PI*_step_u),2.0)
            if _step_u>=1.0:
                _locks[side]=anim[side];_step_side=""
                turn.reset() # re-anchor future turn steps on the re-planted feet
        targets[side]=(anim[side] as Transform3D).interpolate_with(goal,_lock_mix)
    for side:String in ["L","R"]:
        var local:Transform3D=sk.global_transform.affine_inverse()*targets[side]
        var knee:=Solver.point(sk,"lowerleg01."+side)+Vector3(0,0,.3)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,local,knee)
func _foot_error(lock:Transform3D,anim:Transform3D,settling:bool) -> float:
    var d:=Vector2(lock.origin.x-anim.origin.x,lock.origin.z-anim.origin.z).length()
    var fl:=Vector2(lock.basis.z.x,lock.basis.z.z);var fa:=Vector2(anim.basis.z.x,anim.basis.z.z)
    var yaw:=absf(fl.angle_to(fa)) if fl.length()>.01 and fa.length()>.01 else 0.0
    var lim:=STEP_SETTLE if settling else STEP_TRIGGER
    # Yaw is handled by turn_in_place; only a large residual triggers a settle.
    return maxf(d/lim.x,yaw/(lim.y*2.5))
## Gameplay moves/turns the body AFTER the rig update in the same physics tick
## (Enemy/Buddy: _update_rig, then velocity/yaw, then move_and_slide). A foot
## that is on the floor would therefore be drawn displaced by that tick's body
## motion. Record the grounded feet in world space and re-pin them right before
## drawing, so planted feet stay put regardless of caller order or velocity noise.
func _record_planted(body:CharacterBody3D,sk:Skeleton3D) -> void:
    if _sole_local.is_empty():return
    var floor_y:=body.global_position.y if body!=null else sk.global_position.y
    for side:String in ["L","R"]:
        var foot:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("foot."+side))
        var low:=minf((foot*(_sole_local[side][0] as Vector3)).y,(foot*(_sole_local[side][1] as Vector3)).y)
        # Full pin on the floor, fading out over the first centimetres of
        # lift so contact changes never pop the leg by a whole tick of motion.
        var w:=1.0-smoothstep(STANCE_HEIGHT*.5,REPIN_FADE,low-floor_y)
        if w>.001:_planted[side]=[foot,w]
    _planted_ref=sk.global_transform
func _process(_delta:float) -> void:
    if _planted.is_empty() or actor==null:return
    var sk:Skeleton3D=actor.skeleton
    var now:=sk.global_transform
    if now.is_equal_approx(_planted_ref):return
    for side:String in _planted:
        var entry:Array=_planted[side]
        var current:=now*sk.get_bone_global_pose(sk.find_bone("foot."+side))
        var local:=now.affine_inverse()*current.interpolate_with(entry[0] as Transform3D,entry[1])
        var hip:=Solver.point(sk,"upperleg01."+side)
        # Same reach guard as the stance lock: never over-extend a straight knee.
        if local.origin.distance_to(hip)>_leg_length*.998:continue
        var knee:=Solver.point(sk,"lowerleg01."+side)+Vector3(0,0,.3)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,local,knee)
    _planted_ref=now
func _contact_feet(body:CharacterBody3D,sk:Skeleton3D) -> void:
    ground_contacts=0
    if body==null or not body.is_on_floor():return
    var space:=body.get_world_3d().direct_space_state
    for side:String in ["L","R"]:
        var index:=sk.find_bone("foot."+side)
        var foot:=sk.get_bone_global_pose(index)
        var world:=sk.to_global(foot.origin)
        var ray:=PhysicsRayQueryParameters3D.create(world+Vector3.UP*.35,world-Vector3.UP*.55,1,[body.get_rid()])
        var hit:=space.intersect_ray(ray)
        if hit.is_empty():continue
        var ground_y:float=hit.position.y
        var correction:=ground_y-body.global_position.y
        if absf(correction)>.35:continue
        foot.origin=sk.to_local(world+Vector3.UP*correction)
        var knee:=Solver.point(sk,"lowerleg01."+side)+Vector3(0,0,.3)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,knee)
        ground_contacts+=1
func _sync_ports() -> void:
    var sk:Skeleton3D=actor.skeleton
    sk.force_update_all_bone_transforms()
    for port:String in PORTS:
        var index:=sk.find_bone(PORTS[port])
        if index<0:continue
        var frame:=sk.global_transform*sk.get_bone_global_pose(index)
        if ENDS.has(port):
            var endpoint:=sk.to_global(Solver.point(sk,ENDS[port]))
            var y:Vector3=(frame.origin-endpoint).normalized()
            var z:=global_basis.z;var x:=y.cross(z).normalized();z=x.cross(y).normalized()
            frame.basis=Basis(x,y,z)
        else:
            if not _port_basis_offsets.has(port):_port_basis_offsets[port]=frame.basis.inverse()*global_basis
            frame.basis=frame.basis*_port_basis_offsets[port]
        (joints[port] as Node3D).global_transform=frame
        # Hide old glowing eye boxes, but preserve later white flags/cuffs.
        for child:Node in (joints[port] as Node3D).get_children():
            if child is MeshInstance3D and String(child.name).begins_with("Eye_"):child.visible=false
    if not _configured_boxes and get_parent().has_meta("hitboxes"):
        for area:Area3D in get_parent().get_meta("hitboxes"):
            var port:=String(area.get_parent().name)
            var cs:=area.get_child(0) as CollisionShape3D
            if cs==null:continue
            if ENDS.has(port):
                var a:=sk.to_global(Solver.point(sk,PORTS[port]));var b:=sk.to_global(Solver.point(sk,ENDS[port]))
                cs.position.y=-a.distance_to(b)*.5
                var shape:=cs.shape.duplicate() as BoxShape3D;shape.size.y=a.distance_to(b)+.035;cs.shape=shape
            elif port=="Head":cs.position.y=.04
        _configured_boxes=true
func _exit_tree() -> void:
    if pickup.active():pickup.abort("owner_removed")
    if actor!=null and actor.animation_player!=null:
        # The primary head's imported RESET tracks must release their targets
        # before native MeshInstance3D materials are disposed (Dummy renderer too).
        actor.animation_player.stop()
        actor.animation_player.clear_caches()

func drop_visual_weapon(legacy:Node3D) -> RigidBody3D:
    # Snapshot the actual skinned prop, so discarded weapons match the held one.
    var source:=Node3D.new();add_child(source)
    # Bound the snapshot in barrel-aligned coordinates, not compatibility-hand
    # coordinates: the imported rifle points along native wrist +Y.
    var hand:Transform3D=actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone("wrist.R"))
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
    for surface in mesh.mesh.get_surface_count():
        var arrays:=mesh.mesh.surface_get_arrays(surface)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
        var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
        var influences:=bones.size()/vertices.size()
        for v in vertices.size():
            var point:=Vector3.ZERO;var normal:=Vector3.ZERO
            for k in int(influences):
                var index:int=v*int(influences)+k;var weight:=weights[index]
                if weight<=0.0:continue
                var bind:=bones[index]
                var bone:=mesh.skin.get_bind_bone(bind)
                if bone<0:bone=sk.find_bone(mesh.skin.get_bind_name(bind))
                var transform:=sk.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(bind)
                point+=(transform*vertices[v])*weight
                if not normals.is_empty():normal+=transform.basis*normals[v]*weight
            vertices[v]=bake_space*point
            if not normals.is_empty():normals[v]=(bake_space.basis*normal).normalized()
        arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_BONES]=null;arrays[Mesh.ARRAY_WEIGHTS]=null;arrays[Mesh.ARRAY_TANGENT]=null
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result
