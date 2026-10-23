extends Node3D
## Two actual Enemy skins, same real floor/motor and controlled input sequence.
## Measures candidate/reference local pose equivalence; not animation art acceptance.
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
const Budget=preload("res://scripts/characters/locomotion/character_update_budget.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error(label)
func _ready()->void:run.call_deferred()
func run()->void:
    Effects.level_root=self
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(100,.2,100)
    collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision);add_child(floor_body)
    var camera:=Camera3D.new();camera.position=Vector3(0,5,15);add_child(camera);camera.look_at(Vector3(0,1,0));camera.current=true
    var a:=Enemy.new();var b:=Enemy.new();a.position.x=-3;b.position.x=3;add_child(a);add_child(b)
    for actor in [a,b]:actor.set_process(false);actor.set_physics_process(false);actor.collision_mask=1
    for frame in 4:
        await get_tree().physics_frame
        for actor in [a,b]:actor.velocity=Vector3(0,-.1,0);actor.move_and_slide()
    var cases:Array[Dictionary]=[{"id":"idle","v":Vector3.ZERO,"crouch":0.0,"aim":false,"lean":0.0,"pitch":0.0}]
    for low in [false,true]:
        for i in 8:
            var v:=Vector3(sin(i*PI/4),0,-cos(i*PI/4))*(.8 if low else 1.55)
            cases.append({"id":("crouch_" if low else "walk_")+str(i),"v":v,"crouch":1.0 if low else 0.0,"aim":true,"lean":0.0,"pitch":-20.0 if i%2==0 else 20.0})
    cases.append({"id":"run","v":Vector3(0,0,-2.6),"crouch":0.0,"aim":false,"lean":0.0,"pitch":0.0})
    for side in [-1,1]:cases.append({"id":"lean_"+str(side),"v":Vector3.ZERO,"crouch":0.0,"aim":true,"lean":side*.7,"pitch":15.0})
    cases.append({"id":"stop","v":Vector3.ZERO,"crouch":0.0,"aim":false,"lean":0.0,"pitch":0.0})
    var total_frames:=0
    for row in cases:
        var max_position:=0.0;var max_angle:=0.0;var max_grip:=0.0;var finite:=true
        for frame in 45:
            await get_tree().physics_frame
            for actor in [a,b]:
                actor.state=Enemy.State.COMBAT if row.aim else Enemy.State.PATROL
                actor._crouch_amt=row.crouch;actor._lean_amt=row.lean;actor._aim_pitch=row.pitch
                actor.velocity=row.v+Vector3(0,-.1,0);actor.move_and_slide()
                Solver.batched_limbs=actor==b;Budget.enabled=actor==b
                actor._update_rig(1.0/60.0)
            var sk_a:Skeleton3D=a._rig.actor.skeleton;var sk_b:Skeleton3D=b._rig.actor.skeleton
            for i in sk_a.get_bone_count():
                var x:=sk_a.get_bone_global_pose(i);var y:=sk_b.get_bone_global_pose(i)
                finite=finite and x.is_finite() and y.is_finite()
                max_position=maxf(max_position,x.origin.distance_to(y.origin))
                max_angle=maxf(max_angle,x.basis.get_rotation_quaternion().angle_to(y.basis.get_rotation_quaternion()))
            var right:=sk_b.get_bone_global_pose(sk_b.find_bone("wrist.R"));var left:=sk_b.get_bone_global_pose(sk_b.find_bone("wrist.L"))
            max_grip=maxf(max_grip,left.origin.distance_to((right*b._rig.actor.support_grip).origin))
            total_frames+=1
        expect(finite,row.id+" finite local poses")
        expect(max_position<.0001 and max_angle<.001,row.id+" optimized IK matches reference")
        expect(a._rig.movement==b._rig.movement,row.id+" resolves same movement")
        print("MOTION_EQUIVALENCE_CASE ",JSON.stringify({"id":row.id,"frames":45,"max_position_error_m":max_position,"max_angle_error_rad":max_angle,"candidate_max_support_error_m":max_grip,"movement":b._rig.movement}))
    Solver.batched_limbs=true;Budget.enabled=true
    print("CHARACTER_MOTION_EQUIVALENCE_DONE checks=%d failures=%d frames=%d"%[checks,failures,total_frames])
    AudioManager.request_quit(failures)
