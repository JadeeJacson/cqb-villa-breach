extends "res://scripts/characters/hold/hold_study.gd"
## Directional movement preview. Generated clips, not a production Enemy/Buddy adapter.
## One AnimationPlayer remains the only visible skeleton writer.
const MOTIONS={
    "walk_forward":{"dir":Vector3(0,0,1),"speed":1.10,"cycle":.88,"stance":.62,"lift":.09,"posture":"ready_idle","width_scale":.58,"knee_out":.005},
    "run_forward":{"dir":Vector3(0,0,1),"speed":2.55,"cycle":.62,"stance":.43,"lift":.15,"posture":"ready_idle","width_scale":.62,"knee_out":.008},
    "sprint_forward":{"dir":Vector3(0,0,1),"speed":3.90,"cycle":.60,"stance":.32,"lift":.17,"posture":"ready_idle","width_scale":.62,"knee_out":.008},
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
        library=AnimationLibrary.new()
        var scratch:=PoseSolver.clone_skeleton(skeleton);add_child(scratch)
        for name:String in MOTIONS:
            library.add_animation(name,author_motion(name,scratch))
        scratch.free()
        _shared_movement=library
    animation_player.add_animation_library("move",library)
    movement_ready=true
    set_movement("idle",0.0)
    print("LOCOMOTION_READY clips=",MOTIONS.size()," max_leg_target_error_m=",authoring_max_leg_error)
func move_global(sk:Skeleton3D,bone:int,delta:Vector3) -> void:
    var parent:=sk.get_bone_parent(bone)
    var basis:=sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
    sk.set_bone_pose_position(bone,sk.get_bone_pose_position(bone)+basis.inverse()*delta)
    sk.force_update_all_bone_transforms()
func author_motion_legacy(name:String,sk:Skeleton3D,spec_override:Dictionary={}) -> Animation:
    var spec:Dictionary=MOTIONS[name] if spec_override.is_empty() else spec_override
    var source:Array[Transform3D]=pose_cache[spec.posture]
    PoseSolver.apply(sk,source)
    var feet:Dictionary={}
    for side:String in ["L","R"]:
        var foot_pose:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
        # Per-motion width: walking need not inherit the broad ready stance.
        foot_pose.origin.x*=float(spec.get("width_scale",1.0))
        feet[side]=foot_pose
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
        var running:bool=name in ["run_forward","sprint_forward"]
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
        move_global(sk,pelvis,Vector3(sway,bob-(.06 if not crouched and not leaning else 0.0),0))
        var hip_yaw:=wave*(.065 if not crouched else .035)
        if leaning:hip_yaw=0.0
        PoseSolver.set_global_basis(sk,pelvis,Basis(Vector3.UP,hip_yaw)*sk.get_bone_global_pose(pelvis).basis)
        var chest_basis:=sk.get_bone_global_pose(chest).basis
        chest_basis=Basis(Vector3.RIGHT,.12 if running else .025)*Basis(Vector3.UP,-hip_yaw*.6)*chest_basis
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
                # Diagonal steps keep separate foot lanes instead of crossing
                # at the narrowest part of the cycle. Preview clamp, not foot lock.
                if absf(spec.dir.x)>.1 and absf(spec.dir.z)>.1:
                    foot.origin.x=maxf(foot.origin.x,.075) if side=="L" else minf(foot.origin.x,-.075)
            var knee_out:float=spec.get("knee_out",.05)
            var knee:=PoseSolver.point(sk,"upperleg01."+side)+Vector3(knee_out if side=="L" else -knee_out,-.35,.45)
            var error:=PoseSolver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,knee)
            authoring_max_leg_error=maxf(authoring_max_leg_error,error)
        for i in sk.get_bone_count():
            var time:=animation.length*phase
            animation.position_track_insert_key(channels[i].x,time,sk.get_bone_pose_position(i))
            animation.rotation_track_insert_key(channels[i].y,time,sk.get_bone_pose_rotation(i))
    return animation
## Phase-based gait authoring (P2). Pure procedural, no external motion data.
## Each foot follows: initial contact -> loading (heel roll) -> mid stance (flat,
## locked in world space) -> heel rise (ball roll, toes stay flat) -> swing
## (minimum-jerk in world space, so the foot leaves and lands with zero world
## velocity). Pelvis bob / sway / list / yaw are phase-locked to those events;
## spine distributes the counter-rotation so chest, head and weapon stay calm.
## ---------------------------------------------------------------------------
const GAIT_STYLE={
    "walk":{"bob":.011,"sway":.012,"list":.055,"yaw":.075,"heel":.24,"rise":.50,"toe_off":.52,"load":.14,"counter":.85,"drop":.06,"reach":.992},
    "run":{"bob":.021,"sway":.007,"list":.045,"yaw":.10,"heel":.10,"rise":.30,"toe_off":.62,"load":.10,"counter":.80,"drop":.075,"reach":.985,"sink_flat":.35},
    "crouch":{"bob":.006,"sway":.014,"list":.035,"yaw":.045,"heel":.14,"rise":.55,"toe_off":.36,"load":.16,"counter":.90,"drop":0.0,"reach":.992},
    "back":{"bob":.008,"sway":.010,"list":.040,"yaw":.055,"heel":.16,"rise":.55,"toe_off":.30,"load":.14,"counter":.85,"drop":.06,"reach":.992},
    "side":{"bob":.007,"sway":0.0,"list":.030,"yaw":.015,"heel":.05,"rise":.55,"toe_off":.22,"load":.14,"counter":.90,"drop":.06,"reach":.992}
}
const MIN_ANKLE_GAP:=.15
static func min_jerk(u:float) -> float:
    u=clampf(u,0.0,1.0);return u*u*u*(10.0+u*(-15.0+6.0*u))
static func smooth01(u:float) -> float:
    u=clampf(u,0.0,1.0);return u*u*(3.0-2.0*u)
func gait_style(name:String,spec:Dictionary) -> Dictionary:
    var style:Dictionary
    if spec.stance<.5:style=GAIT_STYLE.run.duplicate()
    elif spec.posture=="crouch_ready":style=GAIT_STYLE.crouch.duplicate()
    elif absf(spec.dir.z)<.1:style=GAIT_STYLE.side.duplicate()
    elif spec.dir.z<0:style=GAIT_STYLE.back.duplicate()
    else:style=GAIT_STYLE.walk.duplicate()
    for key:String in spec.get("style",{}):style[key]=spec.style[key]
    return style
## Body-frame displacement of one foot along the travel direction, plus swing
## progress (-1 while in stance).
static func foot_track(p:float,spec:Dictionary) -> Vector2:
    var stride:float=spec.speed*spec.cycle
    var half:float=stride*spec.stance*.5
    if p<spec.stance:return Vector2(half*(1.0-2.0*p/spec.stance),-1.0)
    var u:float=(p-spec.stance)/(1.0-spec.stance)
    return Vector2(-half+stride*min_jerk(swing_travel(u))-stride*(1.0-spec.stance)*u,u)
## Horizontal swing progress: the foot peels off (first 6%) and settles (last 8%)
## almost vertically, so it never skates while touching the floor.
static func swing_travel(u:float) -> float:
    return clampf((u-.06)/.86,0.0,1.0)
static func pivot_about(foot:Transform3D,pivot:Vector3,angle:float) -> Transform3D:
    # Positive angle = heel up / toes down (rotation about skeleton +X).
    var r:=Basis(Vector3.RIGHT,angle)
    return Transform3D(r*foot.basis,pivot+r*(foot.origin-pivot))
func author_motion(name:String,sk:Skeleton3D,spec_override:Dictionary={}) -> Animation:
    var spec:Dictionary=MOTIONS[name] if spec_override.is_empty() else spec_override
    if spec.has("lean") or spec.get("stationary",false) or spec.get("legacy",false):return author_motion_legacy(name,sk,spec_override)
    var style:=gait_style(name,spec)
    var source:Array[Transform3D]=pose_cache[spec.posture]
    PoseSolver.apply(sk,source)
    var dir:Vector3=spec.dir
    var stance:float=spec.stance
    # Forward-ness decides heel-first (forward), ball-first (backward) or edge-ish (side).
    var fz:=dir.z
    var roll_sign:=1.0 if fz>-.1 else -1.0
    var roll_scale:=lerpf(.35,1.0,absf(fz))
    var feet:Dictionary={}
    var heel_off:Dictionary={}
    var ball_off:Dictionary={}
    for side:String in ["L","R"]:
        var foot_pose:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
        foot_pose.origin.x*=float(spec.get("width_scale",1.0))
        feet[side]=foot_pose
        var ball:=sk.get_bone_global_pose(sk.find_bone("toe2-1."+side)).origin
        heel_off[side]=Vector3(0,-foot_pose.origin.y,-.06)
        ball_off[side]=Vector3(0,-foot_pose.origin.y,ball.z-foot_pose.origin.z)
    # Lane keeping: widen the stance until ankles never pass closer than MIN_ANKLE_GAP.
    var gap:=INF
    for k in 120:
        var ph:=float(k)/120.0
        var sep:Vector3=feet.L.origin-feet.R.origin+dir*(foot_track(ph,spec).x-foot_track(fposmod(ph+.5,1.0),spec).x)
        gap=minf(gap,Vector2(sep.x,sep.z).length())
    if OS.get_environment("GAIT_DEBUG")=="1":print("GAIT_GAP ",name," gap_cm=",snappedf(gap*100.0,.1))
    var widen:=maxf(0.0,float(spec.get("min_ankle_gap",MIN_ANKLE_GAP))-gap)
    if widen>0.0:
        feet.L.origin.x+=widen*.5;feet.R.origin.x-=widen*.5
    var chest:=sk.find_bone("spine02")
    var pelvis:=sk.find_bone("pelvis")
    var head:=sk.find_bone("head")
    var spine_chain:=[sk.find_bone("spine04"),sk.find_bone("spine03"),chest]
    var spine_share:=[.3,.3,.4]
    var base_chest:=sk.get_bone_global_pose(chest)
    var base_head_basis:=sk.get_bone_global_pose(head).basis
    var right_local:=base_chest.affine_inverse()*sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    # Soft knee limit: a leg never reaches more than this fraction of its length,
    # so the knee keeps a few degrees of flex instead of locking / missing the goal.
    var leg_reach:=(PoseSolver.point(sk,"upperleg01.L").distance_to(PoseSolver.point(sk,"lowerleg01.L"))+PoseSolver.point(sk,"lowerleg01.L").distance_to(PoseSolver.point(sk,"foot.L")))*float(style.reach)
    var toe_roots:Dictionary={"L":[],"R":[]}
    for side:String in ["L","R"]:
        for t in 5:toe_roots[side].append(sk.find_bone("toe%d-1.%s"%[t+1,side]))
    var animation:=Animation.new()
    animation.length=spec.cycle
    animation.loop_mode=Animation.LOOP_LINEAR
    var channels:Array[Vector3i]=[]
    for i in sk.get_bone_count():
        var path:=NodePath("CQB_CharacterRig/Skeleton3D:"+String(sk.get_bone_name(i)))
        var p:=animation.add_track(Animation.TYPE_POSITION_3D);animation.track_set_path(p,path)
        var r:=animation.add_track(Animation.TYPE_ROTATION_3D);animation.track_set_path(r,path)
        var s:=animation.add_track(Animation.TYPE_SCALE_3D);animation.track_set_path(s,path)
        # Cubic keys: C1-continuous joint curves instead of 30 Hz linear facets.
        animation.track_set_interpolation_type(p,Animation.INTERPOLATION_CUBIC)
        animation.track_set_interpolation_type(r,Animation.INTERPOLATION_CUBIC)
        animation.scale_track_insert_key(s,0.0,source[i].basis.get_scale())
        channels.append(Vector3i(p,r,s))
    var running:=stance<.5
    var samples:=maxi(15,roundi(animation.length*30.0)+1)
    var lateral_weight:=absf(fz)
    # Pass 0 measures how far the pelvis must sink so no leg over-reaches; the
    # result is dilated and low-passed (periodic) so the sink reads as smooth
    # knee softening, not a kink. Pass 1 authors the keys.
    var sink:=PackedFloat32Array();sink.resize(samples)
    for pass_i in 2:
        if pass_i==1:
            var n:=samples-1
            var raw:=sink.duplicate()
            for j in n:
                var m:=0.0
                for k in range(-2,3):m=maxf(m,raw[posmod(j+k,n)])
                sink[j]=m
            raw=sink.duplicate()
            for j in n:
                var acc:=0.0
                var wsum:=0.0
                for k in range(-4,5):
                    var wk:=exp(-float(k*k)/8.0);acc+=wk*raw[posmod(j+k,n)];wsum+=wk
                sink[j]=acc/wsum
            sink[n]=sink[0]
            # Flatten part of the sink into a constant crouch so over-reaching
            # clips (diagonals) do not bob more than their straight versions.
            var peak:=0.0
            for j in n:peak=maxf(peak,sink[j])
            for j in samples:sink[j]=lerpf(sink[j],peak,float(style.get("sink_flat",.6)))
            if OS.get_environment("GAIT_DEBUG")=="1":print("GAIT_SINK ",name," peak_cm=",snappedf(peak*100.0,.01))
        for j in samples:
            var phase:=float(j)/float(samples-1)
            PoseSolver.apply(sk,source)
            # --- foot goals (world-locked in stance, independent of the upper body) ---
            var goals:={}
            var flexes:={}
            for side:String in ["L","R"]:
                var p:=fposmod(phase+(0.5 if side=="R" else 0.0),1.0)
                var track:=foot_track(p,spec)
                var flat:Transform3D=feet[side]
                flat.origin+=dir*track.x
                var heel_pt:Vector3=flat.origin+heel_off[side]
                var ball_pt:Vector3=flat.origin+ball_off[side]
                var first_pt:=heel_pt if roll_sign>0 else ball_pt
                var last_pt:=ball_pt if roll_sign>0 else heel_pt
                var strike:float=-style.heel*roll_scale*roll_sign  # toe-up at heel strike
                var push:float=style.toe_off*roll_scale*roll_sign   # heel-up at toe-off
                var foot:Transform3D
                var toe_flex:=0.0
                if track.y<0.0:
                    var q:=p/stance
                    if q<style.load:
                        foot=pivot_about(flat,first_pt,strike*(1.0-smooth01(q/style.load)))
                        if roll_sign<0:toe_flex=-strike*(1.0-smooth01(q/style.load))
                    elif q<style.rise:
                        foot=flat
                    else:
                        var a:=push*smooth01((q-style.rise)/(1.0-style.rise))
                        foot=pivot_about(flat,last_pt,a)
                        if roll_sign>0:toe_flex=a
                else:
                    var u:=track.y
                    var w:=min_jerk(swing_travel(u))
                    var off:=pivot_about(flat,last_pt,push)
                    var on:=pivot_about(flat,first_pt,strike)
                    var lift:float=spec.lift*pow(sin(PI*pow(u,.8)),2.0)
                    foot=Transform3D(Basis(Vector3.RIGHT,lerpf(push,strike,w))*flat.basis,flat.origin+(off.origin-flat.origin).lerp(on.origin-flat.origin,w)+Vector3.UP*lift)
                    if roll_sign>0:toe_flex=push*(1.0-smooth01(u/.35))
                    else:toe_flex=strike*-smooth01((u-.65)/.35)
                goals[side]=foot;flexes[side]=toe_flex
            # --- pelvis: phase-locked to foot events (L contact at phase 0, R at .5) ---
            var mid:=stance*.5
            var bob:float=style.bob*cos(TAU*2.0*(phase-mid))
            if running:bob=-bob # running: lowest at mid stance (compression), highest in flight
            var sway:float=style.sway*lateral_weight*cos(TAU*(phase-mid))
            var list:float=style.list*cos(TAU*(phase-stance*.25))
            var yaw:float=-style.yaw*cos(TAU*phase)*fz
            move_global(sk,pelvis,Vector3(sway,bob-style.drop,0))
            PoseSolver.set_global_basis(sk,pelvis,Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,list)*sk.get_bone_global_pose(pelvis).basis)
            var extra:=0.0
            for side:String in ["L","R"]:
                var d:Vector3=PoseSolver.point(sk,"upperleg01."+side)-goals[side].origin
                if d.length()>leg_reach:
                    var h:=Vector2(d.x,d.z).length()
                    extra=maxf(extra,d.y-sqrt(maxf(0.0,leg_reach*leg_reach-h*h)))
            if pass_i==0:
                sink[j]=extra
                continue
            if sink[j]>0.0:move_global(sk,pelvis,Vector3(0,-sink[j],0))
            # --- spine: distribute counter-rotation over three joints ---
            var lean:=.12 if running else .025
            for c in spine_chain.size():
                var bone:int=spine_chain[c]
                if bone<0:continue
                var f:float=spine_share[c]
                var rot:=Basis(Vector3.UP,-yaw*style.counter*f)*Basis(Vector3.BACK,-list*.9*f)*Basis(Vector3.RIGHT,lean*f)
                PoseSolver.set_global_basis(sk,bone,rot*sk.get_bone_global_pose(bone).basis)
            # Head keeps the authored gaze orientation (vestibular stabilisation).
            PoseSolver.set_global_basis(sk,head,base_head_basis)
            # Weapon keeps its authored aim (muzzle on target) and only rides the
            # chest translation; torso lean / counter-twist no longer tilt the gun.
            var right:=Transform3D(base_chest.basis,sk.get_bone_global_pose(chest).origin)*right_local
            for side:String in ["R","L"]:
                var goal:Transform3D=right if side=="R" else right*support_grip
                var pole:=PoseSolver.point(sk,"upperarm01."+side)+Vector3(-.30,-.40,-.05) if side=="R" else PoseSolver.point(sk,"upperarm01."+side)+Vector3(.15,-.25,.12)
                PoseSolver.arm(sk,side,goal,pole)
            # --- legs ---
            for side:String in ["L","R"]:
                var knee_out:float=spec.get("knee_out",.05)
                var knee:=PoseSolver.point(sk,"upperleg01."+side)+Vector3(knee_out if side=="L" else -knee_out,-.35,.45)
                var error:=PoseSolver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,goals[side],knee)
                authoring_max_leg_error=maxf(authoring_max_leg_error,error)
                var toe_flex:float=flexes[side]
                if absf(toe_flex)>.0001:
                    for bone:int in toe_roots[side]:
                        if bone>=0:PoseSolver.set_global_basis(sk,bone,Basis(Vector3.RIGHT,-toe_flex)*sk.get_bone_global_pose(bone).basis)
            if j==samples-1:continue # loop wraps to key 0; a duplicate end key distorts cubic tangents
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