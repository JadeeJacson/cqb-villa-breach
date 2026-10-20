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
    var source:=Solver.snapshot(sk)
    for amount:float in [-deg_to_rad(35.0),deg_to_rad(35.0)]:
        Solver.apply(sk,source)
        var pivot:=Solver.point(sk,"pelvis");var waist:=Solver.point(sk,"spine01");var head:=Solver.point(sk,"head")
        var pelvis:=Solver.point(sk,"pelvis");var left:=Solver.point(sk,"foot.L");var right:=Solver.point(sk,"foot.R")
        var shoulder:=Solver.point(sk,"upperarm01.R");var hand:=Solver.point(sk,"wrist.R")
        Actor.lean_from_waist(sk,amount)
        var expected:=Basis(Vector3.BACK,amount)
        check(Solver.point(sk,"pelvis").distance_to(pelvis)<.00001,"lean does not move pelvis")
        check(Solver.point(sk,"foot.L").distance_to(left)<.00001 and Solver.point(sk,"foot.R").distance_to(right)<.00001,"lean keeps both feet")
        check(Solver.point(sk,"spine01").distance_to(pivot+expected*(waist-pivot))<.0001,"upper root orbits hip pivot")
        for point:Array in [["head",head],["upperarm01.R",shoulder],["wrist.R",hand]]:
            var target:Vector3=pivot+expected*((point[1] as Vector3)-pivot)
            check(Solver.point(sk,point[0]).distance_to(target)<.0001,"upper subtree rotates together "+point[0])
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
