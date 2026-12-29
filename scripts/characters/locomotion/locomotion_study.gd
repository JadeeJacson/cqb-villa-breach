extends "res://scripts/characters/hold/hold_study.gd"
## Directional movement preview. Generated clips, not a production Enemy/Buddy adapter.
## One AnimationPlayer remains the only visible skeleton writer.
const MOTIONS={
    "walk_forward":{"dir":Vector3(0,0,1),"speed":1.10,"cycle":.88,"stance":.62,"lift":.09,"posture":"ready_idle","width_scale":.58,"knee_out":.005},
    "run_forward":{"dir":Vector3(0,0,1),"speed":2.55,"cycle":.62,"stance":.43,"lift":.15,"posture":"ready_idle","width_scale":.62,"knee_out":.008},
    "strafe_left":{"dir":Vector3(1,0,0),"speed":.85,"cycle":1.00,"stance":.62,"lift":.075,"posture":"ready_idle"},
    "strafe_right":{"dir":Vector3(-1,0,0),"speed":.85,"cycle":1.00,"stance":.62,"lift":.075,"posture":"ready_idle"},
    "walk_backward":{"dir":Vector3(0,0,-1),"speed":.75,"cycle":.88,"stance":.66,"lift":.065,"posture":"ready_idle","width_scale":.58,"knee_out":.005},
    "crouch_forward":{"dir":Vector3(0,0,1),"speed":.55,"cycle":1.16,"stance":.72,"lift":.075,"posture":"crouch_ready"},
    "walk_forward_left":{"dir":Vector3(.70710678,0,.70710678),"speed":1.10,"cycle":1.04,"stance":.62,"lift":.095,"posture":"ready_idle","width_scale":.88,"knee_out":.025},
    "walk_forward_right":{"dir":Vector3(-.70710678,0,.70710678),"speed":1.10,"cycle":1.04,"stance":.62,"lift":.095,"posture":"ready_idle","width_scale":.88,"knee_out":.025},
    "walk_backward_left":{"dir":Vector3(.70710678,0,-.70710678),"speed":.75,"cycle":1.08,"stance":.66,"lift":.075,"posture":"ready_idle"},
    "walk_backward_right":{"dir":Vector3(-.70710678,0,-.70710678),"speed":.75,"cycle":1.08,"stance":.66,"lift":.075,"posture":"ready_idle"},
    "crouch_left":{"dir":Vector3(1,0,0),"speed":.43,"cycle":1.20,"stance":.72,"lift":.065,"posture":"crouch_ready"},
    "crouch_right":{"dir":Vector3(-1,0,0),"speed":.43,"cycle":1.20,"stance":.72,"lift":.065,"posture":"crouch_ready"},
    "crouch_backward":{"dir":Vector3(0,0,-1),"speed":.40,"cycle":1.20,"stance":.74,"lift":.065,"posture":"crouch_ready"},
    "crouch_forward_left":{"dir":Vector3(.70710678,0,.70710678),"speed":.50,"cycle":1.20,"stance":.72,"lift":.065,"posture":"crouch_ready"},
    "crouch_forward_right":{"dir":Vector3(-.70710678,0,.70710678),"speed":.50,"cycle":1.20,"stance":.72,"lift":.065,"posture":"crouch_ready"},
    "crouch_backward_left":{"dir":Vector3(.70710678,0,-.70710678),"speed":.40,"cycle":1.20,"stance":.74,"lift":.065,"posture":"crouch_ready"},
    "crouch_backward_right":{"dir":Vector3(-.70710678,0,-.70710678),"speed":.40,"cycle":1.20,"stance":.74,"lift":.065,"posture":"crouch_ready"},
    "crouch_idle":{"dir":Vector3.ZERO,"speed":0.0,"cycle":1.2,"stance":1.0,"lift":0.0,"posture":"crouch_ready","stationary":true},
    "crouch_lean_left":{"dir":Vector3.ZERO,"speed":0.0,"cycle":.46,"stance":1.0,"lift":0.0,"posture":"crouch_ready","lean":-1.0},
    "crouch_lean_right":{"dir":Vector3.ZERO,"speed":0.0,"cycle":.46,"stance":1.0,"lift":0.0,"posture":"crouch_ready","lean":1.0},
    "lean_left":{"dir":Vector3.ZERO,"speed":0.0,"cycle":.46,"stance":1.0,"lift":0.0,"posture":"ready_idle","lean":-1.0},
    "lean_right":{"dir":Vector3.ZERO,"speed":0.0,"cycle":.46,"stance":1.0,"lift":0.0,"posture":"ready_idle","lean":1.0}
}
static var _shared_movement:AnimationLibrary
var movement_ready:=false
var movement_state:="idle"
var authoring_max_leg_error:=0.0
func _ready() -> void:
    super._ready()
    if not hold_initialized:return
    var library:=_shared_movement
    if library==null:
        var tick:=Perf.start()
        library=AnimationLibrary.new()
        var scratch:=PoseSolver.clone_skeleton(skeleton);add_child(scratch)
        for name:String in MOTIONS:
            library.add_animation(name,author_motion(name,scratch))
        scratch.free()
        _shared_movement=library
        Perf.phase("spawn_author_motion",tick)
    animation_player.add_animation_library("move",library)
    movement_ready=true
    set_movement("idle",0.0)
    print("LOCOMOTION_READY clips=",MOTIONS.size()," max_leg_target_error_m=",authoring_max_leg_error)
func move_global(sk:Skeleton3D,bone:int,delta:Vector3) -> void:
    var parent:=sk.get_bone_parent(bone)
    var basis:=sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
    sk.set_bone_pose_position(bone,sk.get_bone_pose_position(bone)+basis.inverse()*delta)
    sk.force_update_all_bone_transforms()
func author_motion(name:String,sk:Skeleton3D,spec_override:Dictionary={}) -> Animation:
    var spec:Dictionary=MOTIONS[name] if spec_override.is_empty() else spec_override
    var source:Array[Transform3D]=pose_cache[spec.posture]
    PoseSolver.apply(sk,source)
    var feet:Dictionary={}
    for side:String in ["L","R"]:
        var foot_pose:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
        # Per-motion width: walking need not inherit the broad ready stance.
        foot_pose.origin.x*=float(spec.get("width_scale",1.0))
        feet[side]=foot_pose
    if absf(spec.dir.x)>.9 and absf(spec.dir.z)<.1:
        # Side-step double support must leave room for the following boot.
        # Relative ankle excursion is speed*cycle/2; reserve the existing
        # .09m foot-proxy diameter plus .02m clearance. Do not clamp a moving
        # stance foot: widen only this authored lateral clip's neutral span.
        var left:Transform3D=feet.L;var right:Transform3D=feet.R
        var minimum_span:float=spec.speed*spec.cycle*.5+.11
        var expand:=maxf(0.0,(minimum_span-(left.origin.x-right.origin.x))*.5)
        left.origin.x+=expand;right.origin.x-=expand
        feet.L=left;feet.R=right
    var chest:=sk.find_bone("spine02")
    var pelvis:=sk.find_bone("pelvis")
    var base_chest:=sk.get_bone_global_pose(chest)
    var right_local:=base_chest.affine_inverse()*sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    var animation:=Animation.new()
    animation.length=spec.cycle
    animation.loop_mode=Animation.LOOP_NONE if spec.has("lean") else Animation.LOOP_LINEAR
    var channels:Array[Vector3i]=[]
    for i in sk.get_bone_count():
        var path:=NodePath("CQB_CharacterRig/Skeleton3D:"+String(sk.get_bone_name(i)))
        var p:=animation.add_track(Animation.TYPE_POSITION_3D);animation.track_set_path(p,path)
        var r:=animation.add_track(Animation.TYPE_ROTATION_3D);animation.track_set_path(r,path)
        var s:=animation.add_track(Animation.TYPE_SCALE_3D);animation.track_set_path(s,path)
        animation.scale_track_insert_key(s,0.0,source[i].basis.get_scale())
        channels.append(Vector3i(p,r,s))
    var samples:=maxi(15,roundi(animation.length*30.0)+1)
    for j in samples:
        var phase:=float(j)/float(samples-1)
        var wave:=sin(phase*TAU)
        var running:bool=name=="run_forward"
        var crouched:bool=spec.posture=="crouch_ready"
        var leaning:bool=spec.has("lean")
        var stationary:bool=spec.get("stationary",false)
        PoseSolver.apply(sk,source)
        var envelope:=phase*phase*(3.0-2.0*phase) if leaning else 0.0
        var roll:float=spec.get("lean",0.0)*envelope*deg_to_rad(35.0)
        var sway:=.012*wave
        var bob:=-.014*cos(phase*TAU*2.0)
        if running:bob=-.035*cos(phase*TAU*2.0)
        if crouched:bob=-.009*cos(phase*TAU*2.0)
        if stationary:bob=-.003*cos(phase*TAU*2.0);sway=0.0
        if leaning:bob=0.0;sway=0.0
        # Boutique gait layer (P1): weight transfer / overshoot / hysteresis.
        # Pure periodic terms -> seamless loop; idle/lean/stationary untouched.
        # Feet trajectories unchanged: this only shapes pelvis/chest, so foot
        # contact and leg IK error stay within the authored contract.
        var gait_weight:=0.0
        var chest_lag:=0.0
        var chest_over:=0.0
        if not leaning and not stationary:
            var gait_scale:float=(1.5 if running else (.55 if crouched else 1.0))
            # Weight shifts over the stance foot (L stance at phase 0 -> +x).
            gait_weight=.020*gait_scale*cos(phase*TAU)
            # Chest counter-rotation lags the pelvis ~1/8 cycle (organic wind-up).
            chest_lag=wave-0.70710678*sin(phase*TAU+PI*.25)
            # Lean overshoots then settles at each step landing (2/cycle).
            chest_over=.010*gait_scale*sin(phase*TAU*2.0+PI*.35)
        move_global(sk,pelvis,Vector3(sway+gait_weight,bob-(.06 if not crouched and not leaning else 0.0),0))
        var hip_yaw:=wave*(.065 if not crouched else .035)
        if leaning:hip_yaw=0.0
        PoseSolver.set_global_basis(sk,pelvis,Basis(Vector3.UP,hip_yaw)*sk.get_bone_global_pose(pelvis).basis)
        var chest_basis:=sk.get_bone_global_pose(chest).basis
        var chest_pitch:float=(.12 if running else .025)+chest_over
        var chest_yaw:float=-hip_yaw*.6-(.065 if not crouched else .035)*.6*chest_lag
        chest_basis=Basis(Vector3.RIGHT,chest_pitch)*Basis(Vector3.UP,chest_yaw)*chest_basis
        PoseSolver.set_global_basis(sk,chest,chest_basis)
        if leaning:lean_from_waist(sk,roll)
        var right:=sk.get_bone_global_pose(chest)*right_local
        # Shared grip follows torso, rather than independent swinging gun hands.
        for side:String in ["R","L"]:
            var goal:Transform3D=right if side=="R" else right*support_grip
            var pole:=PoseSolver.point(sk,"upperarm01."+side)+Vector3(-.30,-.40,-.05) if side=="R" else PoseSolver.point(sk,"upperarm01."+side)+Vector3(.15,-.25,.12)
            PoseSolver.arm(sk,side,goal,pole)
        for side:String in ["L","R"]:
            var foot:Transform3D=feet[side]
            if not leaning and not stationary:
                var p:=fposmod(phase+(0.5 if side=="R" else 0.0),1.0)
                var stance:float=spec.stance
                var amplitude:float=spec.speed*spec.cycle*stance*.5
                var travel:=0.0
                var lift:=0.0
                var pitch:=0.0
                if p<stance:travel=amplitude*(1.0-2.0*p/stance)
                else:
                    var u:float=(p-stance)/(1.0-stance)
                    var smooth_u:=u*u*(3.0-2.0*u)
                    travel=lerpf(-amplitude,amplitude,smooth_u)
                    lift=spec.lift*sin(PI*u)
                    pitch=-.17*sin(TAU*u)
                foot.origin+=spec.dir*travel+Vector3.UP*lift
                foot.basis=Basis(Vector3.RIGHT,pitch)*foot.basis
                # Keep the complete diagonal stance trajectory linear. An x-only
                # lane clamp pins a foot in body space while the body translates,
                # producing visible world-space sliding. Foot clearance must be
                # validated in 3D (the feet are staggered along z), not by x alone.
            var knee_out:float=spec.get("knee_out",.05)
            var knee:=PoseSolver.point(sk,"upperleg01."+side)+Vector3(knee_out if side=="L" else -knee_out,-.35,.45)
            var error:=PoseSolver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,knee)
            authoring_max_leg_error=maxf(authoring_max_leg_error,error)
        for i in sk.get_bone_count():
            var time:=animation.length*phase
            animation.position_track_insert_key(channels[i].x,time,sk.get_bone_pose_position(i))
            animation.rotation_track_insert_key(channels[i].y,time,sk.get_bone_pose_rotation(i))
    return animation
static func lower_right_elbow(sk:Skeleton3D) -> void:
    # Lower the primary grip and bend plane together; keep rifle orientation.
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    var shoulder:=PoseSolver.point(sk,"upperarm01.R")
    # The old wrist was above shoulder height; bend-plane change alone cannot
    # reach a low elbow. Bring the entire grip slightly down/back, keeping basis.
    hand.origin+=Vector3(0,-.08,-.025)
    PoseSolver.arm(sk,"R",hand,shoulder+Vector3(-.16,-.40,-.05))
static func lean_from_waist(sk:Skeleton3D,roll:float) -> void:
    # Compatibility entry point: this is now a whole-body supported lean.
    # Imported anatomical order is pelvis -> spine05 -> ... -> spine01.
    # NEVER orbit/translate spine01: it is upper chest, not the waist root.
    if absf(roll)<.000001:return
    var feet:Dictionary={}
    var knees:Dictionary={}
    for side:String in ["L","R"]:
        feet[side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
        knees[side]=PoseSolver.point(sk,"lowerleg01."+side)+Vector3(0,0,.30)
    var pelvis:=sk.find_bone("pelvis")
    var weight:=clampf(roll/deg_to_rad(35.0),-1.0,1.0)
    # Small counterbalance and soft knees keep mass over the support area.
    # Only the pelvis translates. Every spine local offset/scale is untouched.
    var parent:=sk.get_bone_parent(pelvis)
    var parent_basis:=sk.get_bone_global_pose(parent).basis
    var settle:=Vector3(.025*weight,-.025*absf(weight),-.012*absf(weight))
    sk.set_bone_pose_position(pelvis,sk.get_bone_pose_position(pelvis)+parent_basis.inverse()*settle)
    sk.force_update_all_bone_transforms()
    # 7 degrees at hips, then 5/6/6/6/5 through lumbar/thoracic chain = 35.
    # Incremental global-space rotations preserve bone lengths and continuous
    # skin deformation rather than separating chest from abdomen.
    var chain:=["pelvis","spine05","spine04","spine03","spine02","spine01"]
    var shares:=[7.0,5.0,6.0,6.0,6.0,5.0]
    for i in chain.size():
        var bone:=sk.find_bone(chain[i])
        PoseSolver.set_global_basis(sk,bone,Basis(Vector3.BACK,roll*shares[i]/35.0)*sk.get_bone_global_pose(bone).basis)
    # Re-articulate hips/knees/ankles under the shifted pelvis, preserving
    # both complete foot frames. No root-motion/world-velocity side effects.
    for side:String in ["L","R"]:
        PoseSolver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,feet[side],knees[side])
func set_movement(name:String,blend:=.18) -> bool:
    if not movement_ready or (name!="idle" and not MOTIONS.has(name)):return false
    if name==movement_state and animation_player.is_playing():return true
    var phase:=0.0
    if animation_player.is_playing() and animation_player.current_animation_length>0.0:
        phase=fposmod(animation_player.current_animation_position/animation_player.current_animation_length,1.0)
    movement_state=name
    current_clip="ready_idle" if name=="idle" else name
    animation_player.speed_scale=1.0
    var path:="hold/ready_idle" if name=="idle" else "move/"+name
    animation_player.play(path,blend)
    if name!="idle" and not MOTIONS[name].has("lean"):
        animation_player.seek(phase*animation_player.get_animation(path).length,true)
    animation_player.advance(0.0)
    return true
func motion_velocity(name:String) -> Vector3:
    if name=="idle" or not MOTIONS.has(name):return Vector3.ZERO
    # Imported skeleton faces local +Z, its actor world facing is -Z.
    return Vector3(-MOTIONS[name].dir.x,0,-MOTIONS[name].dir.z)*MOTIONS[name].speed

static func resolve_direction(intent:Vector2,crouched:bool,running:bool) -> String:
    # Same convention as screen/game input: x right, y backward; normalize diagonals in clips.
    var x:=signi(roundi(intent.x))
    var y:=signi(roundi(intent.y))
    if x==0 and y==0:return "crouch_idle" if crouched else "idle"
    var prefix:="crouch_" if crouched else "walk_"
    if y==0:
        return (prefix if crouched else "strafe_")+("left" if x<0 else "right")
    var direction:="forward" if y<0 else "backward"
    if x!=0:return prefix+direction+("_left" if x<0 else "_right")
    if running and not crouched and y<0:return "run_forward"
    return prefix+direction