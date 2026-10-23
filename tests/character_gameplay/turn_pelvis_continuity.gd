extends Node3D
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("TURN_CHECK ",label,": ",value)
func _ready() -> void:run.call_deferred()
func run() -> void:
    Effects.level_root=self
    for crouched:bool in [false,true]:
        for hz:int in [30,60,120]:
            var spawn_yaw:=PI/2 if "--translated-turn-fixture" in OS.get_cmdline_user_args() else 0.0
            var e:=Buddy.new()
            if spawn_yaw!=0.0:e.position=Vector3(3,0,-4);e.rotation.y=spawn_yaw
            add_child(e);e.set_process(false);e.set_physics_process(false)
            var r=e._rig;var sk:Skeleton3D=r.actor.skeleton;r.crouch=1.0 if crouched else 0.0
            for i in hz:r.update(1.0/hz,0)
            var origin:=e.global_position;var drift:=0.0;var lift:=0.0;var error:=0.0;var last:Dictionary={};var last_swing:="";var max_head:=0.0
            var previous_pelvis:Vector3=sk.to_global(S.point(sk,"pelvis"));var max_pelvis_step:=0.0;var worst_frame:=-1;var worst_delta:=Vector3.ZERO
            for i in hz*6:
                # Smooth turn, reverse, then fast180-degree command.
                if i<hz*2:e.rotation.y=spawn_yaw+deg_to_rad(70)*float(i)/float(hz*2)
                elif i<hz*4:e.rotation.y=spawn_yaw+deg_to_rad(70)-deg_to_rad(125)*float(i-hz*2)/float(hz*2)
                else:e.rotation.y=spawn_yaw+deg_to_rad(125)
                r.update(1.0/hz,0)
                var current_pelvis:Vector3=sk.to_global(S.point(sk,"pelvis"))
                if current_pelvis.distance_to(previous_pelvis)>max_pelvis_step:
                    max_pelvis_step=current_pelvis.distance_to(previous_pelvis);worst_frame=i;worst_delta=current_pelvis-previous_pelvis
                previous_pelvis=current_pelvis
                var swing:String=r.turn.swing
                for side:String in ["L","R"]:
                    var foot:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("foot."+side))
                    if last.has(side) and r.turn.active and swing!="" and swing==last_swing and side!=swing:drift=maxf(drift,foot.origin.distance_to(last[side].origin))
                    lift=maxf(lift,foot.origin.y-.07377);last[side]=foot
                last_swing=swing
                var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
                error=maxf(error,(hand*r.actor.support_grip).origin.distance_to(S.point(sk,"wrist.L")))
                var facing:=Basis(Vector3.UP,r.turn.upper_yaw)*Vector3.FORWARD
                max_head=maxf(max_head,rad_to_deg(facing.angle_to(r.gaze_forward())))
            for i in hz*3:r.update(1.0/hz,0)
            print("TURN_METRIC crouch=",crouched," hz=",hz," drift=",drift," lift=",lift," steps=",r.turn.completed_steps," grip=",error," neck=",max_head)
            print("TURN_PELVIS_METRIC crouch=",crouched," hz=",hz," max_step_m=",max_pelvis_step," frame=",worst_frame," delta=",worst_delta)
            ok(max_pelvis_step<.10,"no more than10cm/frame pelvis jump through180 "+str(hz)+str(crouched))
            ok(drift<.003,"support foot stays world-planted "+str(hz)+str(crouched))
            ok(lift>.018 and lift<.09,"turn has visible bounded swing-foot clearance")
            ok(r.turn.completed_steps>=6,"large reversal requires multiple alternating steps")
            ok(absf(angle_difference(r.turn.hip_yaw,e.rotation.y))<deg_to_rad(4),"hips finish facing commanded direction")
            ok(max_head<66,"fast turn never twists neck beyond anatomical limit")
            ok(error<.03,"turn preserves two-hand weapon contact")
            ok(e.global_position==origin,"turn animation never translates gameplay body")
            e.velocity=Vector3(0,0,-2.55);r.update(1.0/hz,2.55)
            ok(not r.turn.initialized,"moving locomotion releases idle world anchors")
            e.free()
    print("[TURN-PELVIS-CONTINUITY] checks=%d failed=%d"%[checks,failed]);get_tree().quit(failed)
