extends Node3D
const Actor=preload("res://scripts/characters/locomotion/locomotion_study.gd")
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failures:=0
func check(value:bool,label:String):
    checks+=1
    if not value:failures+=1;push_error(label)
    print("POSE_CHECK ",label,": ",value)
func _ready():run.call_deferred()
func run():
    var enemy:=Enemy.new();add_child(enemy);enemy.set_process(false);enemy.set_physics_process(false)
    var rig=enemy._rig;var actor=rig.actor;var sk:Skeleton3D=actor.skeleton
    var old_specs={"walk_forward":{"cycle":1.04,"lift":.105,"width_scale":.78,"knee_out":.02},"walk_backward":{"cycle":1.02,"lift":.075,"width_scale":1.0,"knee_out":.05},"run_forward":{"cycle":.72,"lift":.18,"width_scale":1.0,"knee_out":.05}}
    var baseline:=AnimationLibrary.new()
    var scratch:=Solver.clone_skeleton(sk);add_child(scratch)
    for motion:String in old_specs:
        var spec:Dictionary=Actor.MOTIONS[motion].duplicate(true)
        spec.merge(old_specs[motion],true)
        baseline.add_animation(motion,actor.author_motion(motion,scratch,spec))
    scratch.free();actor.animation_player.add_animation_library("pose_baseline",baseline)
    for motion:String in old_specs:
        var before:=measure(actor,"pose_baseline/"+motion);var after:=measure(actor,"move/"+motion)
        print("GAIT ",motion," before=",before," after=",after)
        check(after.width<before.width*.85,motion+" narrower foot lanes")
        check(after.thigh_angle<before.thigh_angle*.95,motion+" smaller thigh opening")
    actor.animation_player.stop();rig._last_clip=""
    for pose:String in ["relaxed","aim"]:
        rig.set_pose_named(pose)
        for i in 60:rig.update(1.0/60,0)
        var upper:=Solver.point(sk,"lowerarm01.R")-Solver.point(sk,"upperarm01.R")
        var degrees:=rad_to_deg(upper.angle_to(Vector3.DOWN))
        print("ELBOW ",pose," degrees=",degrees)
        check(degrees>=32 and degrees<=52,"right elbow near45 "+pose)
        var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        var support:Transform3D=hand*actor.support_grip
        check(support.origin.distance_to(Solver.point(sk,"wrist.L"))<.03,"support grip retained "+pose)
    for posture:String in ["ready_idle","crouch_ready"]:
        var source:Array[Transform3D]=actor.pose_cache[posture]
        var scratch_body:=Solver.clone_skeleton(sk);add_child(scratch_body)
        for amount:float in [-deg_to_rad(35.0),0.0,deg_to_rad(35.0)]:
            Solver.apply(scratch_body,source)
            var feet:Dictionary={}
            for side:String in ["L","R"]:feet[side]=scratch_body.get_bone_global_pose(scratch_body.find_bone("foot."+side))
            var head:=Solver.point(scratch_body,"head")
            var hip:=Solver.point(scratch_body,"pelvis")
            var hip_basis:=scratch_body.get_bone_global_pose(scratch_body.find_bone("pelvis")).basis
            var head_basis:=scratch_body.get_bone_global_pose(scratch_body.find_bone("head")).basis
            Actor.lean_from_waist(scratch_body,amount)
            var prefix:=posture+" "+str(rad_to_deg(amount))+" "
            var translation_error:=0.0;var scale_error:=0.0
            for i in scratch_body.get_bone_count():
                if String(scratch_body.get_bone_name(i))!="pelvis":translation_error=maxf(translation_error,scratch_body.get_bone_pose_position(i).distance_to(source[i].origin))
                scale_error=maxf(scale_error,scratch_body.get_bone_pose_scale(i).distance_to(source[i].basis.get_scale()))
            check(translation_error<.00001,prefix+"no joint translation or waist stretch")
            check(scale_error<.00001,prefix+"no bone scaling")
            for side:String in ["L","R"]:
                var foot:=scratch_body.get_bone_global_pose(scratch_body.find_bone("foot."+side))
                check(foot.origin.distance_to((feet[side] as Transform3D).origin)<.002,prefix+"planted foot "+side)
                check(foot.basis.get_rotation_quaternion().angle_to((feet[side] as Transform3D).basis.get_rotation_quaternion())<.001,prefix+"sole orientation "+side)
            if is_zero_approx(amount):
                check(Solver.point(scratch_body,"head").distance_to(head)<.00001,prefix+"zero input is identity")
                continue
            var hip_angle:=hip_basis.get_rotation_quaternion().angle_to(scratch_body.get_bone_global_pose(scratch_body.find_bone("pelvis")).basis.get_rotation_quaternion())
            check(hip_angle>deg_to_rad(3) and hip_angle<deg_to_rad(12),prefix+"pelvis shares lean")
            var least_spine_angle:=100.0;var most_spine_angle:=0.0
            for bone:String in ["spine05","spine04","spine03","spine02","spine01"]:
                var i:=scratch_body.find_bone(bone)
                var angle:=source[i].basis.get_rotation_quaternion().angle_to(scratch_body.get_bone_pose_rotation(i))
                least_spine_angle=minf(least_spine_angle,angle);most_spine_angle=maxf(most_spine_angle,angle)
            check(least_spine_angle>deg_to_rad(2) and most_spine_angle<deg_to_rad(10),prefix+"all five spine joints distribute bend")
            var head_delta:=Solver.point(scratch_body,"head")-head
            check(head_delta.x*amount<0 and absf(head_delta.x)>.16,prefix+"head peeks visibly to requested side")
            check(Solver.point(scratch_body,"pelvis").y<hip.y-.01,prefix+"hips settle into knee support")
            var head_rotation:=scratch_body.get_bone_global_pose(scratch_body.find_bone("head")).basis*head_basis.inverse()
            check(head_rotation.get_rotation_quaternion().angle_to(Basis(Vector3.BACK,amount).get_rotation_quaternion())<.001,prefix+"total upper body lean remains35 degrees")
            print("LINKED_METRICS ",prefix," head_delta=",head_delta," pelvis_delta=",Solver.point(scratch_body,"pelvis")-hip," max_spine_deg=",rad_to_deg(most_spine_angle)," hip_deg=",rad_to_deg(hip_angle))
        scratch_body.free()
    enemy.free()
    print("[POSE-FEEDBACK] checks=%d failed=%d"%[checks,failures]);get_tree().quit(failures)
func measure(actor:Node3D,path:String)->Dictionary:
    var sk:Skeleton3D=actor.skeleton
    var anim:Animation=actor.animation_player.get_animation(path)
    var width:=0.0;var opening:=0.0
    actor.animation_player.play(path,0)
    for i in 49:
        actor.animation_player.seek(anim.length*float(i)/48,true);actor.animation_player.advance(0)
        width=maxf(width,absf(Solver.point(sk,"foot.L").x-Solver.point(sk,"foot.R").x))
        var left:=Solver.point(sk,"lowerleg01.L")-Solver.point(sk,"upperleg01.L")
        var right:=Solver.point(sk,"lowerleg01.R")-Solver.point(sk,"upperleg01.R")
        opening=maxf(opening,rad_to_deg(left.angle_to(right)))
    return {"width":width,"thigh_angle":opening}
