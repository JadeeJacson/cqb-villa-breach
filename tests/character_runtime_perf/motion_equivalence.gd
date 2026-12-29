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
    var a:=Enemy.new();var b:=Enemy.new();a.position=Vector3.ZERO;b.position=Vector3.ZERO
    # Identical floor contact; both bodies ignore layer8. No actual-body collision.
    add_child(a);add_child(b)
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
        var max_position:=0.0;var max_angle:=0.0;var max_grip:=0.0;var finite:=true;var worst_bone:=""
        var hitboxes_match := true
        var plant_anchors:Dictionary={};var max_plant_drift:=0.0;var plant_samples:=0
        for frame in 45:
            await get_tree().physics_frame
            for actor in [a,b]:
                actor.state=Enemy.State.COMBAT if row.aim else Enemy.State.PATROL
                actor._crouch_amt=row.crouch;actor._lean_amt=row.lean;actor._aim_pitch=row.pitch
                actor.velocity=row.v+Vector3(0,-.1,0);actor.move_and_slide()
                Solver.batched_limbs=actor==b;Budget.enabled=actor==b
                actor._update_rig(1.0/60.0)
            var boxes_a: Array = a._rig._hit_shapes
            var boxes_b: Array = b._rig._hit_shapes
            if boxes_a.is_empty() or boxes_a.size()!=boxes_b.size():
                hitboxes_match = false
            else:
                for i in boxes_a.size():
                    var x: Transform3D = boxes_a[i].global_transform
                    var y: Transform3D = boxes_b[i].global_transform
                    if x.origin.distance_to(y.origin)>.0001 or x.basis.x.distance_to(y.basis.x)>.001 or x.basis.y.distance_to(y.basis.y)>.001:
                        hitboxes_match = false
            var sk_a:Skeleton3D=a._rig.actor.skeleton;var sk_b:Skeleton3D=b._rig.actor.skeleton
            for i in sk_a.get_bone_count():
                var x:=sk_a.get_bone_global_pose(i);var y:=sk_b.get_bone_global_pose(i)
                finite=finite and x.is_finite() and y.is_finite()
                if x.origin.distance_to(y.origin)>max_position:max_position=x.origin.distance_to(y.origin);worst_bone=sk_a.get_bone_name(i)
                var q:Quaternion=(y.basis.orthonormalized().get_rotation_quaternion()*x.basis.orthonormalized().get_rotation_quaternion().inverse()).normalized()
                max_angle=maxf(max_angle,2.0*atan2(Vector3(q.x,q.y,q.z).length(),absf(q.w)))
            var right:=sk_b.get_bone_global_pose(sk_b.find_bone("wrist.R"));var left:=sk_b.get_bone_global_pose(sk_b.find_bone("wrist.L"))
            max_grip=maxf(max_grip,left.origin.distance_to((right*b._rig.actor.support_grip).origin))
            # Predeclared R3 diagnostic target: <=3cm mid-stance foot-bone drift.
            # Excludes clip blending (first15frames), toe-off/heel-strike margins.
            # It is a new diagnostic, NOT part of the optimization equivalence verdict.
            var movement:String=b._rig.movement
            var player:AnimationPlayer=b._rig.actor.animation_player
            if frame>=15 and row.v.length()>.02 and b._rig.actor.MOTIONS.has(movement):
                var spec:Dictionary=b._rig.actor.MOTIONS[movement]
                var phase:=fposmod(player.current_animation_position/maxf(player.current_animation_length,.001),1.0)
                for side:String in ["L","R"]:
                    var p:=fposmod(phase+(.5 if side=="R" else 0.0),1.0)
                    if p>.10 and p<float(spec.stance)-.05:
                        var foot:Vector3=sk_b.to_global(sk_b.get_bone_global_pose(sk_b.find_bone("foot."+side)).origin)
                        if not plant_anchors.has(side):plant_anchors[side]=foot
                        var anchor:Vector3=plant_anchors[side]
                        max_plant_drift=maxf(max_plant_drift,Vector2(foot.x-anchor.x,foot.z-anchor.z).length());plant_samples+=1
                    else:plant_anchors.erase(side)
            total_frames+=1
        expect(hitboxes_match,row.id+" same-tick collision shapes")
        expect(finite,row.id+" finite local poses")
        expect(max_position<.0001 and max_angle<.001,row.id+" optimized IK matches reference")
        expect(a._rig.movement==b._rig.movement,row.id+" resolves same movement")
        print("MOTION_EQUIVALENCE_CASE ",JSON.stringify({"id":row.id,"worst_bone":worst_bone,"root_a":str(a.global_transform),"root_b":str(b.global_transform),"frames":45,"max_position_error_m":max_position,"max_angle_error_rad":max_angle,"candidate_max_support_error_m":max_grip,"movement":b._rig.movement,"mid_stance_max_drift_m":max_plant_drift,"mid_stance_samples":plant_samples,"diagnostic_target_m":.03,"diagnostic_target_met":plant_samples>0 and max_plant_drift<=.03}))
    Solver.batched_limbs=true;Budget.enabled=true
    print("CHARACTER_MOTION_EQUIVALENCE_DONE checks=%d failures=%d frames=%d"%[checks,failures,total_frames])
    AudioManager.request_quit(failures)
