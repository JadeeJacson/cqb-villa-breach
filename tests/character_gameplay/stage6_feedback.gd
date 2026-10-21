extends Node3D
const F=preload("res://tests/character_gameplay/refinement_fixture.gd")
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const U=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
const P=preload("res://scripts/characters/actions/restraint_pose.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("FEEDBACK_CHECK ",label,": ",value)
func _ready() -> void:run.call_deferred()
func cant(sk:Skeleton3D) -> float:
    var head:=sk.get_bone_global_pose(sk.find_bone("head"))
    var forward:=head.basis.z.normalized()
    var up:=S.point(sk,"neck01")-S.point(sk,"spine05");up=(up-forward*up.dot(forward)).normalized()
    var side:=S.point(sk,"upperarm01.R")-S.point(sk,"upperarm01.L")
    side=(side-forward*side.dot(forward)-up*side.dot(up)).normalized()
    return atan2(head.basis.y.dot(side),head.basis.y.dot(up))
func run() -> void:
    Effects.level_root=self
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(40,.2,40);shape.shape=box;shape.position.y=-.1;floor_body.add_child(shape)
    var e:=Enemy.new();add_child(e);e.set_process(false);e.set_physics_process(false)
    var b:=Buddy.new();b.position.x=4;add_child(b);b.set_process(false);b.set_physics_process(false)
    var min_cant:=INF;var max_cant:=-INF
    for body:CharacterBody3D in [e,b]:
        var rig=body._rig;var sk:Skeleton3D=rig.actor.skeleton
        for crouched:bool in [false,true]:
            for yaw:float in [0,PI/2,PI]:
                for lean:float in [-1,0,1]:
                    body.rotation.y=yaw;rig.turn.reset();rig.crouch=1 if crouched else 0;rig.lean=lean;rig.set_pose_named("aim")
                    rig.set_gaze_target(body.global_position+body.global_basis*Vector3(.6,1.55,-4))
                    for frame in 60:rig.update(1.0/60,0)
                    var a:=rad_to_deg(cant(sk));min_cant=minf(min_cant,a);max_cant=maxf(max_cant,a)
                    ok(a>5 and a<11,"production aim head tilts to primary gun side "+str([body is Buddy,crouched,yaw,lean]))
                    var direction:Vector3=rig.gaze_forward();var feet:Dictionary={}
                    for side:String in ["L","R"]:feet[side]=S.point(sk,"foot."+side)
                    U.aim_head_toward_weapon(sk,1)
                    ok(direction.dot(rig.gaze_forward())>.99999,"cant preserves gaze ray")
                    ok(feet.L.distance_to(S.point(sk,"foot.L"))<.0001 and feet.R.distance_to(S.point(sk,"foot.R"))<.0001,"cant preserves supported feet")
        rig.crouch=0;rig.lean=0;rig.set_pose_named("relaxed");rig.set_gaze_target(Vector3.ZERO,false)
        for frame in 90:rig.update(1.0/60,0)
        var before:=S.snapshot(sk);U.aim_head_toward_weapon(sk,0)
        var after:=S.snapshot(sk);var same:=true
        for i in before.size():same=same and before[i].is_equal_approx(after[i])
        ok(same,"zero aim weight leaves ready pose untouched")
    print("FEEDBACK_HEAD cant_min_deg=",min_cant," cant_max_deg=",max_cant)
    # Fixed independent seeds exercise variability and orientation without global RNG.
    var velocities:Array[Vector3]=[];var spins:Array[Vector3]=[]
    for i in 24:
        var prop:=RigidBody3D.new();add_child(prop)
        var rng:=RandomNumberGenerator.new();rng.seed=7000+i
        var yaw:=float(i%4)*PI/2;var basis:=Basis(Vector3.UP,yaw)
        seed(9827);var expected:=randf();seed(9827)
        P.toss_released_weapon(prop,basis,rng)
        ok(is_equal_approx(randf(),expected),"toss does not consume gameplay RNG")
        var local:=basis.inverse()*prop.linear_velocity;velocities.append(local);spins.append(basis.inverse()*prop.angular_velocity)
        ok(local.x>1.2 and local.z<-1.2 and local.y>=.49 and local.y<=1.06,"nonvertical bounded actor-relative toss")
        ok(Vector2(local.x,local.z).length()>2.79 and Vector2(local.x,local.z).length()<3.51,"casual toss has visible horizontal travel")
        ok(prop.angular_velocity.length()>=.64 and prop.angular_velocity.length()<1.9,"bounded varied spin without aggressive tumbling")
        prop.free()
    var unique_velocity:=0;var unique_spin:=0
    for i in range(1,24):
        if velocities[i].distance_to(velocities[0])>.15:unique_velocity+=1
        if spins[i].distance_to(spins[0])>.20:unique_spin+=1
    ok(unique_velocity>18 and unique_spin>18,"repeated tosses vary in arc and spin")
    # A real Enemy release, through CPU skin bake + Effects rigid body + timeline ack.
    e.rotation.y=PI/2;e._rig.turn.reset();e._rig.lean=0;e._rig.crouch=0;e._rig.cancel_restraint()
    e._rig.set_pose_named("relaxed");e._rig.set_gaze_target(Vector3.ZERO,false)
    for i in 60:e._rig.update(1.0/60,0)
    e._surrender()
    for i in 32:e._update_rig(1.0/60)
    var gun:RigidBody3D=e._gun_world
    ok(is_instance_valid(gun) and not e._gun.visible and e._rig.restraint.weapon_released,"production surrender acknowledges actual physical release")
    var local:=e.global_basis.inverse()*gun.linear_velocity
    ok(local.x>1.2 and local.z<-1.2,"production adapter forwards right-forward impulse")
    var start:=gun.global_position
    for i in 18:await get_tree().physics_frame
    var moved:=e.global_basis.inverse()*(gun.global_position-start)
    print("FEEDBACK_FLIGHT displacement_0_3s=",moved," local_initial_velocity=",local)
    ok(moved.x>.28 and moved.z<-.28,"real physics moves the rifle outward, not vertically downward")
    for i in 110:e._update_rig(1.0/60)
    ok(e._gun_world==gun,"surrender still creates exactly one prop")
    for i in 220:await get_tree().physics_frame
    print("FEEDBACK_SETTLE y=",gun.global_position.y," linear=",gun.linear_velocity.length()," angular=",gun.angular_velocity.length())
    ok(gun.global_position.y>-.03 and gun.global_position.y<.65 and gun.linear_velocity.length()<.30 and gun.angular_velocity.length()<1.0,"real tossed rifle settles on floor without prolonged spinning")
    if is_instance_valid(gun):gun.free()
    e.free();b.free();Effects.level_root=null
    await get_tree().process_frame
    print("[STAGE6-FEEDBACK] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
