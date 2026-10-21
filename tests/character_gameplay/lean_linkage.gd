extends Node3D
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failures:=0
func check(value:bool,label:String) -> void:
    checks+=1
    if not value:failures+=1;push_error(label)
    print("LINKAGE_CHECK ",label,": ",value)
func _ready() -> void:run.call_deferred()
func run() -> void:
    seed(20261020);Effects.level_root=self
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(30,.2,30);cs.shape=box;cs.position.y=-.1;floor_body.add_child(cs)
    var actors:Array[CharacterBody3D]=[Buddy.new(),Enemy.new()]
    for i in actors.size():
        actors[i].position.x=float(i)*2;add_child(actors[i]);actors[i].set_process(false);actors[i].set_physics_process(false)
    for i in 4:await get_tree().physics_frame
    for body in actors:
        body.velocity=Vector3.DOWN;body.move_and_slide()
        # Matched unleaned actor distinguishes base idle foot animation from
        # lean-induced sole roll; same clip time, posture and physics support.
        var control:CharacterBody3D=Buddy.new() if body is Buddy else Enemy.new()
        control.position=body.position+Vector3(5,0,0);add_child(control)
        control.set_process(false);control.set_physics_process(false)
        control.velocity=Vector3.DOWN;control.move_and_slide()
        var reference=control._rig
        var rig=body._rig;var sk:Skeleton3D=rig.actor.skeleton
        var world_start:=body.global_transform
        for crouched:float in [0.0,1.0]:
            rig.crouch=crouched;rig.lean=0.0;rig.set_pose_named("aim")
            reference.crouch=crouched;reference.lean=0.0;reference.set_pose_named("aim")
            for i in 90:
                rig.update(1.0/60,0.0);reference.update(1.0/60,0.0)
            var neutral:=Solver.snapshot(sk)
            var feet:Dictionary={}
            for side:String in ["L","R"]:feet[side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
            var max_offset:=0.0;var max_foot:=0.0;var max_grip:=0.0;var max_step:=0.0;var max_head_step:=0.0;var max_sole:=0.0
            var head_before:=Solver.point(sk,"head")
            var samples:=0
            # Entry, full reversal, neutral return. Fixed 60Hz actual adapter.
            for input:float in [-1.0,1.0,0.0]:
                rig.lean=input
                for frame in 72:
                    var mix_before:float=rig._lean_mix
                    rig.update(1.0/60,0.0);reference.update(1.0/60,0.0);samples+=1
                    max_step=maxf(max_step,absf(rig._lean_mix-mix_before))
                    for bone:String in ["spine05","spine04","spine03","spine02","spine01"]:
                        var index:=sk.find_bone(bone)
                        max_offset=maxf(max_offset,sk.get_bone_pose_position(index).distance_to(neutral[index].origin))
                    for side:String in ["L","R"]:
                        var foot:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
                        max_foot=maxf(max_foot,foot.origin.distance_to((feet[side] as Transform3D).origin))
                        var reference_foot:Transform3D=reference.actor.skeleton.get_bone_global_pose(reference.actor.skeleton.find_bone("foot."+side))
                        max_sole=maxf(max_sole,foot.basis.get_rotation_quaternion().angle_to(reference_foot.basis.get_rotation_quaternion()))
                    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
                    max_grip=maxf(max_grip,(hand*rig.actor.support_grip).origin.distance_to(Solver.point(sk,"wrist.L")))
                    var head:=Solver.point(sk,"head");max_head_step=maxf(max_head_step,head.distance_to(head_before));head_before=head
                check(absf(rig._lean_mix-input)<.00001,"runtime settles requested lean "+str(input))
            var prefix:=str(body.get_class())+" friendly="+str(body is Buddy)+" crouch="+str(crouched)+" "
            check(samples==216,prefix+"all216 transition samples executed")
            check(max_offset<.00001,prefix+"no waist translation throughout transitions")
            check(max_foot<.002,prefix+"feet stay within2mm through reversal")
            check(max_sole<.002,prefix+"no ankle sole roll")
            check(max_grip<.03,prefix+"support hand stays on rifle")
            check(max_step<.23,prefix+"no input snap")
            check(max_head_step<.075,prefix+"no head teleport")
            check(absf(rig._lean_velocity)<.0001,prefix+"return comes to rest")
            check(body.global_transform.is_equal_approx(world_start),prefix+"visual lean does not move gameplay body")
            print("LINKAGE_RUNTIME ",prefix," samples=",samples," spine_translation_m=",max_offset," foot_drift_m=",max_foot," grip_error_m=",max_grip," head_step_m=",max_head_step," sole_rad=",max_sole)
        control.free()
        # Exact damping should agree at30/60/120Hz, independent of frame rate.
        var results:Array[float]=[]
        for hz:float in [30.0,60.0,120.0]:
            rig._lean_mix=0.0;rig._lean_velocity=0.0;rig.lean=1.0
            for i in int(hz*.5):rig.update(1.0/hz,0.0)
            results.append(rig._lean_mix)
        check(absf(results[0]-results[1])<.00001 and absf(results[1]-results[2])<.00001,"lean response agrees30/60/120Hz")
    for body in actors:body.free()
    print("[LEAN-LINKAGE] checks=%d failed=%d"%[checks,failures]);get_tree().quit(failures)
