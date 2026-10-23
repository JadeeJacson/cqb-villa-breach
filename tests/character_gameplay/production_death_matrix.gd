extends Node3D
## Production Enemy state/weapon/death bridge matrix. Controlled pose inputs,
## not a manual mission, natural-settle or visual quality acceptance.
var checks:=0
var failed:=0
func ok(value:bool,label:String)->void:
    checks+=1
    if not value:failed+=1;print("MATRIX_FAIL ",label)
func _ready()->void:run.call_deferred()
func run()->void:
    seed(20261023)
    var case_id:=0
    for pose:String in ["standing","crouched","walking","lowering","raising","one_knee","both_knees","cuffed"]:
        for side:Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK]:
            for kind:String in ["gun","blast"]:
                case_id+=1
                await sample(pose,side,kind,case_id)
    print("[PRODUCTION-DEATH-MATRIX] cases=%d checks=%d failed=%d"%[case_id,checks,failed])
    AudioManager.request_quit(failed)
func sample(pose:String,direction:Vector3,kind:String,id:int)->void:
    var world:=Node3D.new();add_child(world);Effects.level_root=world
    var floor_body:=StaticBody3D.new();world.add_child(floor_body)
    var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(30,.2,30)
    collision.shape=shape;collision.position.y=-.1;floor_body.add_child(collision)
    await get_tree().physics_frame
    var enemy:=Enemy.new();world.add_child(enemy);enemy.set_process(false);enemy.set_physics_process(false)
    var rig=enemy._rig
    for frame in 60:rig.update(1.0/60,0)
    if pose=="crouched":
        rig.crouch=1.0
        for frame in 60:rig.update(1.0/60,0)
    elif pose=="walking":
        enemy.velocity=Vector3(.7,0,-1.1)
        for frame in 60:rig.update(1.0/60,enemy.velocity.length())
    elif pose in ["lowering","raising","one_knee","both_knees","cuffed"]:
        enemy._surrender()
        var frames:int={"lowering":12,"raising":55,"one_knee":108,"both_knees":240,"cuffed":240}[pose]
        for frame in frames:enemy._update_rig(1.0/60)
        if pose=="cuffed":
            enemy.arrest()
            for frame in 100:enemy._update_rig(1.0/60)
    var expected_phase:String={"lowering":"lower_weapon","raising":"raise_hands","one_knee":"one_knee","both_knees":"surrender_hold","cuffed":"cuffed_hold"}.get(pose,"none")
    ok(rig.restraint.phase()==expected_phase,"fixture actually reaches requested phase "+pose)
    print("DEATH_MATRIX_PREP ",id," pose=",pose," phase=",rig.restraint.phase()," clock=",rig.restraint.clock," crouch=",rig.crouch," movement=",rig.movement)
    var sk:Skeleton3D=rig.actor.skeleton
    var before:Dictionary={}
    var profile:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/ragdoll_v2.json"))
    for row:Dictionary in profile.segments:before[row.part]=sk.global_transform*sk.get_bone_global_pose(sk.find_bone(row.bone))
    var held:bool=enemy._gun.visible
    var previous_drop=enemy._gun_world
    var props_before:=Effects.props_alive()
    var root_before:Transform3D=enemy._visual.transform
    var root_velocity:Vector3=enemy.velocity
    var hit:Vector3=rig.point_of("Chest")
    var source:Vector3=hit-direction*2.0
    enemy.take_damage(999,false,source,null,"grenade" if kind=="blast" else "torso",{"position":hit,"direction":direction,"shot_id":200000+id})
    var label:=str([id,pose,direction,kind])
    ok(enemy.state==Enemy.State.DEAD and not enemy._nav_active,label+" gameplay death")
    var presenter=rig.death_presenter
    ok(is_instance_valid(presenter) and presenter.started,label+" presenter owns pose")
    if not is_instance_valid(presenter) or not presenter.started:
        world.free();Effects.level_root=null;return
    ok(rig.death_handoff.consumed() and not rig.actor.animation_player.active,label+" one handoff/writer")
    ok(presenter._context.velocity.is_equal_approx(root_velocity),label+" inherited root velocity")
    ok(presenter._context.impact_audit.kind==kind,label+" actual impact path")
    if kind=="blast":ok(presenter._context.impact_audit.affected_parts>0,label+" radial unoccluded impacts")
    var transition_error:=0.0
    for part:String in rig.death_ragdoll.bodies:
        var body:PhysicalBone3D=rig.death_ragdoll.bodies[part]
        var actual:Transform3D=body.global_transform*body.body_offset.affine_inverse()
        transition_error=maxf(transition_error,actual.origin.distance_to(before[part].origin))
    ok(transition_error<=.002,label+" no transition positional pop")
    ok(Effects.props_alive()==props_before+(1 if held else 0),label+" exactly one held release/no duplicate surrender prop")
    ok(is_instance_valid(presenter.dropped_weapon)==held,label+" presenter weapon ownership")
    if is_instance_valid(previous_drop):ok(enemy._gun_world==previous_drop,label+" prior surrender prop retained")
    var registry=rig.death_registry;var entry:int=rig.death_registry_id
    enemy._die(false)
    ok(registry.entries.size()==1 and rig.death_registry_id==entry,label+" duplicate death idempotent")
    var finite:=true
    for frame in 120:
        await get_tree().physics_frame
        rig.update(1.0/60,0)
        for body:PhysicalBone3D in rig.death_ragdoll.bodies.values():
            finite=finite and body.global_transform.is_finite() and body.linear_velocity.is_finite() and body.angular_velocity.is_finite()
    ok(finite and enemy._visual.transform.is_equal_approx(root_before),label+" finite motion/no legacy root tween")
    registry.clear_all()
    for frame in 2:await get_tree().physics_frame
    ok(is_instance_valid(enemy) and enemy.state==Enemy.State.DEAD and rig.actor==null,label+" corpse cleanup preserves mission actor")
    print("DEATH_MATRIX_CASE ",label," transition_m=",transition_error," held=",held," failed_so_far=",failed)
    world.free();Effects.level_root=null
    await get_tree().process_frame
