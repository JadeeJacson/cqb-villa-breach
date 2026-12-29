extends "res://scripts/characters/hold/hold_input.gd"
## Isolated M3 study, not a production AI/state adapter.
## AnimationPlayer remains the ONLY visible bone writer. Bridge keys are prepared on a detached solver.
const Perf=preload("res://scripts/characters/locomotion/character_perf.gd")
const PoseSolver=preload("res://scripts/characters/hold/pose_solver.gd")
const HOLD_ROOT="res://assets/characters/hold/"
const DIAGNOSTIC=["kneel_hands_up","cuffed_idle","finger_articulation"]
const ARMED=["ready_idle","aim_idle","walk_ready","crouch_ready","crouch_walk","look_scan","crouch_aim"]
var hold_initialized:=false
var transitioning:=false
var bridge_target:=""
var bridge_serial:=0
var last_prepare_usec:=0
var last_bridge_error_m:=0.0
var pose_cache:Dictionary={}
var support_grip:=Transform3D.IDENTITY
var _bridge_library:AnimationLibrary
func _ready() -> void:
    var tick:=Perf.start()
    super._ready()
    tick=Perf.phase("spawn_modules",tick)
    if not load_failure.is_empty():return
    var definition:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(HOLD_ROOT+"animations.json"))
    if definition.is_empty():_fail("Missing hold animations");return
    var library:=AnimationLibrary.new()
    for clip:String in ARMED+DIAGNOSTIC:
        if not definition.clips.has(clip):_fail("Missing hold clip: "+clip);return
        var path:String=HOLD_ROOT+definition.clips[clip].path
        if FileAccess.get_sha256(path)!=definition.clips[clip].sha256:_fail("Changed hold clip: "+clip);return
        var animation:=load(path) as Animation
        if animation==null:_fail("Invalid hold clip: "+clip);return
        library.add_animation(clip,animation)
    animation_player.add_animation_library("hold",library)
    var contract:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(HOLD_ROOT+"prop-contract.json"))
    support_grip=_matrix(contract.support_in_primary)
    _bridge_library=AnimationLibrary.new()
    animation_player.add_animation_library("bridge",_bridge_library)
    animation_player.animation_finished.connect(_on_animation_finished)
    var scratch:=PoseSolver.clone_skeleton(skeleton)
    add_child(scratch)
    for clip:String in ARMED+DIAGNOSTIC:pose_cache[clip]=_pose_at(animation_player.get_animation("hold/"+clip),0.0,scratch)
    scratch.free()
    hold_initialized=true
    play_study_clip("ready_idle",0.0)
    Perf.phase("spawn_hold",tick)
func _matrix(rows:Array) -> Transform3D:
    return Transform3D(Basis(Vector3(rows[0][0],rows[1][0],rows[2][0]),Vector3(rows[0][1],rows[1][1],rows[2][1]),Vector3(rows[0][2],rows[1][2],rows[2][2])),Vector3(rows[0][3],rows[1][3],rows[2][3]))
func _pose_at(animation:Animation,time:float,scratch:Skeleton3D) -> Array[Transform3D]:
    scratch.reset_bone_poses()
    for t in animation.get_track_count():
        var path:=animation.track_get_path(t)
        if path.get_subname_count()!=1:continue
        var bone:=scratch.find_bone(path.get_subname(0))
        if bone<0:continue
        match animation.track_get_type(t):
            Animation.TYPE_POSITION_3D:scratch.set_bone_pose_position(bone,animation.position_track_interpolate(t,time))
            Animation.TYPE_ROTATION_3D:scratch.set_bone_pose_rotation(bone,animation.rotation_track_interpolate(t,time))
            Animation.TYPE_SCALE_3D:scratch.set_bone_pose_scale(bone,animation.scale_track_interpolate(t,time))
    scratch.force_update_all_bone_transforms()
    return PoseSolver.snapshot(scratch)
func play_study_clip(clip:String,blend_seconds:=0.12) -> bool:
    if not hold_initialized:return super.play_study_clip(clip,blend_seconds)
    if clip not in ARMED:
        # Explicit diagnostic cut; no claimed holster/arrest transition.
        if blend_seconds>0.0 or clip not in DIAGNOSTIC:return false
        transitioning=false;bridge_target="";current_clip=clip
        for mesh:MeshInstance3D in weapon_meshes:mesh.visible=false
        for mesh:MeshInstance3D in cuff_meshes:mesh.visible=clip=="cuffed_idle"
        animation_player.play("hold/"+clip,0.0);animation_player.advance(0.0)
        return true
    if blend_seconds>0.0:return request_armed_state(clip,blend_seconds)
    transitioning=false;bridge_target="";current_clip=clip
    for mesh:MeshInstance3D in weapon_meshes:mesh.visible=true
    for mesh:MeshInstance3D in cuff_meshes:mesh.visible=false
    animation_player.play("hold/"+clip,0.0)
    animation_player.advance(0.0)
    return true
func request_armed_state(clip:String,duration:=0.32) -> bool:
    if not hold_initialized or clip not in ARMED or current_clip not in ARMED or not is_finite(duration) or duration<=0.0:return false
    if clip==current_clip:return true
    var began:=Time.get_ticks_usec()
    skeleton.force_update_all_bone_transforms()
    var source:Array[Transform3D]=PoseSolver.snapshot(skeleton)
    var target:Array[Transform3D]=pose_cache[clip]
    var scratch:=PoseSolver.clone_skeleton(skeleton)
    add_child(scratch)
    var source_frames:=_limb_frames(scratch)
    PoseSolver.apply(scratch,target)
    var target_frames:=_limb_frames(scratch)
    var bridge:=Animation.new()
    bridge.length=clampf(duration,0.18,0.65)
    var tracks:Array[Vector2i]=[]
    for i in skeleton.get_bone_count():
        var path:=NodePath("CQB_CharacterRig/Skeleton3D:"+String(skeleton.get_bone_name(i)))
        var p:=bridge.add_track(Animation.TYPE_POSITION_3D);bridge.track_set_path(p,path)
        var r:=bridge.add_track(Animation.TYPE_ROTATION_3D);bridge.track_set_path(r,path)
        tracks.append(Vector2i(p,r))
    var samples:=ceili(bridge.length*60.0)+1
    last_bridge_error_m=0.0
    for j in samples:
        var fraction:=float(j)/float(samples-1)
        var weight:=fraction*fraction*(3.0-2.0*fraction)
        var pose:Array[Transform3D]=[]
        for i in source.size():pose.append(source[i].interpolate_with(target[i],weight))
        PoseSolver.apply(scratch,pose)
        var hand:Transform3D=source_frames.right.interpolate_with(target_frames.right,weight)
        for side:String in ["L","R"]:
            var goal:Transform3D=hand*support_grip if side=="L" else hand
            var pole:Vector3=source_frames["elbow"+side].lerp(target_frames["elbow"+side],weight)
            last_bridge_error_m=maxf(last_bridge_error_m,PoseSolver.arm(scratch,side,goal,pole))
            var foot:Transform3D=source_frames["foot"+side].interpolate_with(target_frames["foot"+side],weight)
            var knee:Vector3=source_frames["knee"+side].lerp(target_frames["knee"+side],weight)
            last_bridge_error_m=maxf(last_bridge_error_m,PoseSolver.limb(scratch,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,knee))
        for i in skeleton.get_bone_count():
            var time:=bridge.length*fraction
            bridge.position_track_insert_key(tracks[i].x,time,scratch.get_bone_pose_position(i))
            bridge.rotation_track_insert_key(tracks[i].y,time,scratch.get_bone_pose_rotation(i))
    scratch.free()
    if last_bridge_error_m>0.002:
        # Do not publish an unreachable bridge or silently change the visible state.
        return false
    animation_player.stop(true)
    for old:StringName in _bridge_library.get_animation_list():_bridge_library.remove_animation(old)
    bridge_serial+=1
    var name:="prepared_"+str(bridge_serial)
    _bridge_library.add_animation(name,bridge)
    bridge_target=clip;current_clip=clip;transitioning=true
    animation_player.play("bridge/"+name,0.0)
    animation_player.advance(0.0)
    last_prepare_usec=Time.get_ticks_usec()-began
    return true
func _limb_frames(sk:Skeleton3D) -> Dictionary:
    var frames:Dictionary={"right":sk.get_bone_global_pose(sk.find_bone("wrist.R"))}
    for side:String in ["L","R"]:
        frames["elbow"+side]=PoseSolver.point(sk,"lowerarm01."+side)
        frames["knee"+side]=PoseSolver.point(sk,"lowerleg01."+side)
        frames["foot"+side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
    return frames
func _on_animation_finished(name:StringName) -> void:
    if transitioning and String(name).begins_with("bridge/"):
        var target:=bridge_target
        play_study_clip(target,0.0)
