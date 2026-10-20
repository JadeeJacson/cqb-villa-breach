extends Node3D
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("ACTION_CHECK ",label,": ",value)
func _ready() -> void:run.call_deferred()
func run() -> void:
    seed(20261020);Effects.level_root=self
    for friendly:bool in [false,true]:
        var body:CharacterBody3D=Buddy.new() if friendly else Enemy.new()
        add_child(body);body.set_process(false);body.set_physics_process(false)
        var rig=body._rig;var sk:Skeleton3D=rig.actor.skeleton
        rig.set_pose_named("relaxed")
        for i in 90:rig.update(1.0/60,0)
        var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        var barrel:Vector3=(sk.global_basis*hand.basis.y).normalized()
        var elevation:=rad_to_deg(asin(barrel.y))
        print("ACTION_RELAXED friendly=",friendly," muzzle_elevation=",elevation)
        ok(elevation < -25 and elevation > -55,"relaxed rifle points diagonally down")
        ok((hand*rig.actor.support_grip).origin.distance_to(Solver.point(sk,"wrist.L"))<.03,"relaxed two hand contact")
        ok(rig.has_method("set_gaze_target") and rig.has_method("gaze_forward") and rig.has_method("gaze_origin"),"actual gaze interface")
        if rig.has_method("set_gaze_target"):
            for target:Vector3 in [Vector3(-3,1.85,-5),Vector3(3,1.10,-5),Vector3(0,2.8,-5)]:
                rig.call("set_gaze_target",target,true)
                for i in 90:rig.update(1.0/60,0)
                var origin:Vector3=rig.call("gaze_origin")
                var forward:Vector3=rig.call("gaze_forward")
                var actual:Vector3=sk.global_basis*sk.get_bone_global_pose(sk.find_bone("head")).basis.z
                ok(rad_to_deg(forward.angle_to((target-origin).normalized()))<3.0,"head points at requested visible location")
                ok(rad_to_deg(forward.angle_to(actual))<.1,"gaze readback equals visible head")
                var h:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
                ok((h*rig.actor.support_grip).origin.distance_to(Solver.point(sk,"wrist.L"))<.03,"gaze preserves rifle grip")
            rig.call("set_gaze_target",Vector3(6,1.5,6),true)
            for i in 90:rig.update(1.0/60,0)
            var bounded:Vector3=rig.call("gaze_forward")
            ok(rad_to_deg(Vector3.FORWARD.angle_to(Vector3(bounded.x,0,bounded.z)))<66,"neck does not turn backward through body")
            rig.call("set_gaze_target",Vector3.ZERO,false)
            for i in 90:rig.update(1.0/60,0)
            ok(rad_to_deg((rig.call("gaze_forward") as Vector3).angle_to(Vector3.FORWARD))<1,"gaze smoothly returns to body forward")
        rig.set_pose_named("aim")
        for i in 90:rig.update(1.0/60,0)
        hand=sk.get_bone_global_pose(sk.find_bone("wrist.R"));barrel=(sk.global_basis*hand.basis.y).normalized()
        ok(absf(rad_to_deg(asin(barrel.y)))<10,"aim restores raised rifle")
        rig.set_pose_named("relaxed");body.velocity=Vector3(0,0,-2.55)
        var low:=INF;var high:=-INF;var grip_error:=0.0
        for i in 90:
            rig.update(1.0/60,2.55)
            var chest:=sk.get_bone_global_pose(sk.find_bone("spine02"))
            hand=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
            var local:Vector3=chest.affine_inverse()*hand.origin
            if i>30:low=minf(low,local.y);high=maxf(high,local.y)
            grip_error=maxf(grip_error,(hand*rig.actor.support_grip).origin.distance_to(Solver.point(sk,"wrist.L")))
        print("ACTION_RUN friendly=",friendly," relative_hand_vertical_span=",high-low," grip_error=",grip_error)
        ok(high-low>.015,"running arms absorb gait relative to chest")
        ok(grip_error<.03,"running two hand contact throughout")
        ok(body.global_position==Vector3.ZERO,"upper action never moves gameplay body")
        body.velocity=Vector3.ZERO;rig.set_pose_named("relaxed");rig.aim_pitch=0
        for i in 60:rig.update(1.0/60,0)
        var before_pitch:=sk.get_bone_global_pose(sk.find_bone("wrist.R")).basis.get_rotation_quaternion()
        rig.aim_pitch=-25
        for i in 60:rig.update(1.0/60,0)
        ok(before_pitch.angle_to(sk.get_bone_global_pose(sk.find_bone("wrist.R")).basis.get_rotation_quaternion())>deg_to_rad(15),"explicit pitch still affects relaxed armed skeleton")
        for pitch:float in [-35.0,0.0,35.0]:
            rig.aim_pitch=pitch;body._gun.visible=true
            for i in 60:rig.update(1.0/60,0)
            var drop:RigidBody3D=rig.drop_visual_weapon(body._gun)
            var collision:=drop.get_child(0) as CollisionShape3D
            var box:=collision.shape as BoxShape3D
            ok(box.size.x<=.15 and box.size.z>=.5,"drop collider remains barrel-aligned at pitch"+str(pitch))
            print("ACTION_DROP pitch=",pitch," collider=",box.size)
            drop.free()
        body._gun.visible=true;rig.aim_pitch=0
        if rig.has_method("set_gaze_target"):
            var subject:CharacterBody3D=Enemy.new() if friendly else Buddy.new()
            subject.position=Vector3(3,0,-5);add_child(subject);subject.set_process(false);subject.set_physics_process(false)
            if friendly:body._target=subject
            else:body.target=subject;body.state=Enemy.State.COMBAT
            body._has_los=true
            body._update_rig(1.0/60)
            ok(rig._gaze_valid,"production adapter consumes actual visible target")
            body._has_los=false;subject.position=Vector3(-9,0,9)
            body._update_rig(1.0/60)
            ok(not rig._gaze_valid and rig._gaze_target==Vector3.ZERO,"lost LOS does not track live hidden target")
            subject.free()
            seed(1337);var expected:=randf();seed(1337)
            for i in 30:rig.update(1.0/60,0)
            ok(is_equal_approx(randf(),expected),"action layer never consumes global gameplay RNG")
        body.free()
    print("[ACTIONS-STAGE1] checks=%d failed=%d"%[checks,failed]);get_tree().quit(failed)
