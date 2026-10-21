extends "res://tests/character_gameplay/weapon_pickup.gd"
var ground:StaticBody3D
func run() -> void:
    Effects.level_root=self
    ground=StaticBody3D.new();ground.collision_layer=1
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);cs.shape=box;cs.position.y=-.1;ground.add_child(cs);add_child(ground)
    await get_tree().physics_frame
    # The original dropped rigid body settles through PhysicsServer; no synthetic
    # contact target, manufactured held mesh or pre-baked landing transform.
    for orientation in 8:
        var e:=make_enemy();var p:RigidBody3D=e._gun_world
        p.global_transform=Transform3D(Basis(Vector3.UP,float(orientation)*TAU/8)*Basis(Vector3.RIGHT,float(orientation%4)*PI/2),Vector3(0,.55,-.48))
        p.freeze=false;p.sleeping=false
        for i in 180:await get_tree().physics_frame
        print("LANDING_SUPPORT index=",orientation," y=",p.global_position.y," roll=",p.global_rotation)
        var settled:=p.linear_velocity.length()<.35 and p.angular_velocity.length()<1
        ok(settled,"real landing settles orientation "+str(orientation))
        e._rebel();var a=e._rig.pickup;var previous:=p.global_position;var root:=e.global_position;var no_jump:=true;var no_fire:=true
        for frame in 1000:
            var was_held:bool=a.held
            tick(e,1.0/60)
            if a.held and not was_held and p.global_position.distance_to(previous)>.005:no_jump=false
            if a.active() and e._rig.weapon_aligned(Vector3(0,1,-5)):no_fire=false
            previous=p.global_position
            if not a.active():break
            if frame%15==0:await get_tree().physics_frame
        ok(e.state==Enemy.State.COMBAT,"original rifle recovered after landing "+str(orientation)+": "+a.reason)
        ok(no_jump and no_fire,"contact ownership continuous and no early fire "+str(orientation))
        ok(e.global_position.distance_to(root)<.04,"near pickup never teleports root "+str(orientation))
        print("ENV_LANDING index=",orientation," error=",a.contact_error," reason=",a.reason)
        clear(e);await get_tree().physics_frame
    # A frozen unsupported rifle must not be claimed then magically reached.
    var floating:=make_enemy();floating._gun_world.position=Vector3(0,.95,-.48);floating._rebel()
    ok(not floating._rig.pickup.active() and not floating._gun_world.has_meta("pickup_owner"),"unsupported airborne prop rejected before ownership")
    clear(floating)
    # Height gaps and steep support must be rejected before animation ownership.
    var high:=make_enemy();high._gun_world.position=Vector3(0,1.8,-.48);high._rebel()
    ok(not high._rig.pickup.active(),"out-of-height prop rejected before ownership")
    clear(high)
    # Slope and low step exercise real ground-query foot fitting. Completing OR
    # explicit safe rejection is allowed, never combat without a physical grip.
    for kind:String in ["slope","step","left_wall","right_wall","narrow","buried"]:
        var obstacle:StaticBody3D
        if kind in ["slope","step"]:
            ground.rotation.z=deg_to_rad(12) if kind=="slope" else 0.0
            ground.position.y=.14 if kind=="step" else 0.0
        else:
            obstacle=StaticBody3D.new();obstacle.collision_layer=1
            var shape:=CollisionShape3D.new();var b:=BoxShape3D.new();b.size=Vector3(.12,1.4,2) if kind!="buried" else Vector3(1,.18,1)
            shape.shape=b;obstacle.add_child(shape);add_child(obstacle)
            obstacle.position=Vector3(-.35 if kind=="right_wall" else .35,.7,-.5)
            if kind=="narrow":obstacle.position=Vector3(0,.7,-.32);b.size=Vector3(2,1.4,.12)
            if kind=="buried":obstacle.position=Vector3(0,.13,-.48)
        for i in 3:await get_tree().physics_frame
        var e:=make_enemy();var p:RigidBody3D=e._gun_world
        e.position.y=ground.position.y;p.position.y=ground.position.y+.12
        e._rebel();var a=e._rig.pickup;var claimed:bool=a.active();var did_grab:=false
        for frame in 1050:
            tick(e,1.0/60)
            if a.held:did_grab=true
            if not a.active():break
            if frame%20==0:await get_tree().physics_frame
        var safe:bool=not a.active() and ((e.state==Enemy.State.COMBAT and did_grab) or (e.state==Enemy.State.SURRENDER and not e._gun.visible and is_instance_valid(p) and not p.has_meta("pickup_owner")))
        ok(safe,"environment terminates with real grip or safe rejection: "+kind+" reason="+a.reason)
        if kind=="slope":
            # Query a production fitted standing foot independently of eventual
            # actor/path suitability, retaining the native sole orientation.
            var sk:Skeleton3D=e._rig.actor.skeleton
            var foot:Transform3D=e._rig.restraint_pose.feet.stand.L
            if a.has_method("fit_support_foot"):
                var fitted:Transform3D=a.fit_support_foot(e._rig,foot)
                ok(fitted.basis.get_rotation_quaternion().angle_to(foot.basis.get_rotation_quaternion())>.10,"support-foot basis follows actual slope normal")
            else:ok(false,"support-foot basis follows actual slope normal")
        print("ENV_CASE kind=",kind," claimed=",claimed," grabbed=",did_grab," state=",e.state," reason=",a.reason)
        clear(e)
        if is_instance_valid(obstacle):obstacle.free()
        ground.rotation=Vector3.ZERO;ground.position=Vector3.ZERO
        await get_tree().physics_frame
    Effects.level_root=null
    print("[PICKUP-ENVIRONMENT] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
