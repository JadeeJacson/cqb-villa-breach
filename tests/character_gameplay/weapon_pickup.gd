extends Node3D
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1
    print("PICKUP ","OK " if value else "FAIL ",label)
func _ready() -> void:run.call_deferred()
func make_enemy() -> Enemy:
    var e:=Enemy.new();add_child(e);e.set_process(false);e.set_physics_process(false)
    e._update_rig(.016);e._surrender()
    for i in 250:e._update_rig(1.0/60)
    var prop:RigidBody3D=e._gun_world
    prop.freeze=true;prop.linear_velocity=Vector3.ZERO;prop.angular_velocity=Vector3.ZERO
    # Real dropped mesh + real authored grip, lying in front on the test floor.
    prop.global_transform=Transform3D(Basis.IDENTITY,Vector3(0,.12,-.5))
    return e
func tick(e:Enemy,dt:float) -> void:
    e._update_rig(dt)
    if e._rig.pickup.active():e._tick_weapon_pickup(dt)
func clear(e:Enemy) -> void:
    var p=e._gun_world;e.free()
    if is_instance_valid(p):p.free()
func run() -> void:
    seed(73);Effects.level_root=self
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);shape.shape=box
    floor_body.add_child(shape);add_child(floor_body);floor_body.position.y=-.1
    await get_tree().physics_frame
    var e:=make_enemy();var a=e._rig.pickup;var item=e._gun_world
    e._rebel()
    ok(a.active() and a.phase=="observe" and e.state==Enemy.State.SURRENDER,"rebel begins intent, never immediate combat")
    ok(not e._gun.visible and a.prop==item,"original physical weapon is sole visible weapon")
    var phases:Array[String]=[];var grab_step:=INF
    var previous:Transform3D=item.global_transform
    for frame in 900:
        var old_phase:String=a.phase
        tick(e,1.0/60)
        if a.phase not in phases:phases.append(a.phase);print("PICKUP_PHASE ",a.phase," error=",a.contact_error," reason=",a.reason)
        if a.phase=="grasp" and old_phase=="reach":grab_step=item.global_position.distance_to(previous.origin)
        if a.active():
            ok_not_shoot(e)
            previous=item.global_transform
        if not a.active():break
        if a.phase=="reach" and frame%30==0:
            print("REACH_METRIC goal=",e._rig.actor.skeleton.to_local(a.grip_world().origin)," shoulder=",S.point(e._rig.actor.skeleton,"upperarm01.R")," wrist=",S.point(e._rig.actor.skeleton,"wrist.R")," body=",e.global_position)
        if frame%30==0:await get_tree().physics_frame
    ok(e.state==Enemy.State.COMBAT,"full pickup eventually enters combat: "+a.reason)
    ok(phases.has("reach") and phases.has("grasp") and phases.has("lift") and phases.has("support") and phases.has("stand"),"every contact/lift/support/stand phase executed")
    ok(grab_step<.005,"grip ownership transfer has no prop teleport")
    ok(e._gun.visible and e._gun_world==null and item.is_queued_for_deletion(),"single physical prop removed only after complete handoff")
    ok(e.collision_layer==8 and e.collision_mask==15,"combat collision restored")
    ok(is_equal_approx(e._nav.target_desired_distance,1.2),"normal nav tolerances restored")
    ok(not shot_violation,"no shooting alignment permitted throughout pickup")
    e.free();await get_tree().process_frame
    for mode:String in ["arrest","damage","death","moved","removed","claim_lost"]:
        var b:=make_enemy();var p:RigidBody3D=b._gun_world;b._rebel()
        for i in 30:tick(b,1.0/60)
        match mode:
            "arrest":b.arrest()
            "damage":b.take_damage(1,false,Vector3.ZERO)
            "death":b._die(false)
            "moved":p.position.x+=1;tick(b,.016)
            "removed":p.free();tick(b,.016)
            "claim_lost":p.set_meta("pickup_owner",-1);tick(b,.016)
        ok(not b._rig.pickup.active() and not b._gun.visible,"interrupt "+mode+" leaves no phantom armed mesh")
        ok(b.state!=Enemy.State.COMBAT,"interrupt "+mode+" cannot resume combat")
        if is_instance_valid(p) and mode!="claim_lost":ok(not p.has_meta("pickup_owner"),"interrupt "+mode+" releases claim")
        clear(b);await get_tree().process_frame
    var c:=make_enemy();var p=c._gun_world;c._rebel()
    ok(not c._rig.pickup.begin(c,p,c._rig),"duplicate pickup cannot claim twice")
    c._cancel_weapon_pickup("test");p.remove_meta("pickup_grip");c._rebel()
    ok(not c._rig.pickup.active(),"unidentified props cannot create a rifle")
    clear(c)
    var missing:=make_enemy();missing._gun_world.free();missing._rebel()
    ok(not missing._rig.pickup.active() and missing.state==Enemy.State.SURRENDER,"freed prop rejected before typed begin call")
    clear(missing)
    var queued:=make_enemy();queued._gun_world.queue_free();queued._rebel()
    ok(not queued._rig.pickup.active() and queued.state==Enemy.State.SURRENDER,"queued-for-deletion prop rejected before begin")
    clear(queued);await get_tree().physics_frame
    for interrupt:String in ["arrest","damage","death"]:
        var actor:=make_enemy();var rifle:RigidBody3D=actor._gun_world;actor._rebel()
        for i in 600:
            tick(actor,1.0/60)
            if actor._rig.pickup.phase=="lift" or not actor._rig.pickup.active():break
        ok(actor._rig.pickup.held,"late interruption occurs after real grab "+interrupt)
        var count_before:=Effects.props_alive()
        match interrupt:
            "arrest":actor.arrest()
            "damage":actor.take_damage(1,false,Vector3.ZERO)
            "death":actor._die(false)
        ok(not actor._rig.pickup.active() and not actor._gun.visible,"post-grab interrupt "+interrupt+" remains unarmed")
        ok(is_instance_valid(rifle) and not rifle.freeze and not rifle.has_meta("pickup_owner"),"post-grab interrupt "+interrupt+" releases same physical rifle")
        ok(Effects.props_alive()==count_before,"post-grab interrupt "+interrupt+" creates no duplicate")
        clear(actor);await get_tree().physics_frame
    # Real navigation server, actual CharacterBody motor, no root teleport.
    var region:=NavigationRegion3D.new();var navmesh:=NavigationMesh.new()
    navmesh.vertices=PackedVector3Array([Vector3(-7,0,-7),Vector3(-7,0,7),Vector3(7,0,7),Vector3(7,0,-7)])
    navmesh.add_polygon(PackedInt32Array([0,1,2,3]));region.navigation_mesh=navmesh;add_child(region)
    for i in 4:await get_tree().physics_frame
    NavigationServer3D.map_force_update(get_world_3d().navigation_map)
    var walking:=make_enemy();walking._gun_world.position=Vector3(0,.12,-3.0)
    walking._rebel();var biggest_step:=0.0;var last:=walking.global_position;var walked:=0.0
    for i in 1000:
        tick(walking,1.0/60)
        var step:=walking.global_position.distance_to(last);biggest_step=maxf(biggest_step,step);walked+=step;last=walking.global_position
        if not walking._rig.pickup.active():break
        await get_tree().physics_frame
    ok(walking.state==Enemy.State.COMBAT,"distant rifle reached using actual nav/motor: "+walking._rig.pickup.reason)
    ok(walked>2.2 and biggest_step<.04,"approach travels physically without root teleport")
    clear(walking);await get_tree().physics_frame
    var barrier:=StaticBody3D.new();barrier.collision_layer=1
    var barrier_shape:=CollisionShape3D.new();var wall:=BoxShape3D.new();wall.size=Vector3(2,1.3,.015);barrier_shape.shape=wall
    barrier.add_child(barrier_shape);add_child(barrier);barrier.position=Vector3(0,.65,-.37)
    await get_tree().physics_frame
    var blocked:=make_enemy();blocked._rebel()
    for i in 600:
        tick(blocked,1.0/60)
        if not blocked._rig.pickup.active():break
        if i%30==0:await get_tree().physics_frame
    ok(not blocked._rig.pickup.active() and blocked.state==Enemy.State.SURRENDER,"solid barrier prevents grab through wall")
    ok(blocked._rig.pickup.reason in ["occluded","grip_occluded"],"barrier rejection is explicit LOS failure: "+blocked._rig.pickup.reason)
    clear(blocked);barrier.queue_free()
    for i in 2:await get_tree().physics_frame
    # No navigation region: a far prop is explicitly unreachable, not reclaimed.
    region.queue_free()
    for i in 4:await get_tree().physics_frame
    var stranded:=make_enemy();stranded._gun_world.position=Vector3(0,.12,-3)
    stranded._rebel()
    for i in 400:
        tick(stranded,1.0/60)
        if not stranded._rig.pickup.active():break
        await get_tree().physics_frame
    ok(stranded.state==Enemy.State.SURRENDER and not stranded._gun.visible,"unreachable weapon cannot rearm actor")
    ok(not stranded._rig.pickup.active(),"unreachable path exits bounded action")
    clear(stranded)
    Effects.level_root=null
    for i in 4:await get_tree().process_frame
    print("[WEAPON-PICKUP] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
var shot_violation:=false
func ok_not_shoot(e:Enemy) -> void:
    if e._rig.weapon_aligned(Vector3(0,1,-5)):shot_violation=true
