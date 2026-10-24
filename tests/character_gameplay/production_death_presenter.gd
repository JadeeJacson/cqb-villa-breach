extends Node3D
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error("FAIL "+label)
func floor_fixture(world:Node3D)->void:
    var floor:=StaticBody3D.new();floor.collision_layer=1
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20)
    collision.shape=box;collision.position.y=-.1;floor.add_child(collision);world.add_child(floor)
func warm(rig:Node,frames:int=4)->void:
    for i in frames:rig.update(1.0/60.0,0.0)
func _ready()->void:call_deferred("run")
func run()->void:
    var world:=Node3D.new();world.name="ProductionDeathFixture";add_child(world);Effects.level_root=world
    floor_fixture(world);await get_tree().physics_frame
    var enemy:=Enemy.new();world.add_child(enemy);enemy.set_process(false);enemy.set_physics_process(false)
    warm(enemy._rig)
    var hit:=enemy._rig.point_of("Head")
    enemy.take_damage(999.0,true,hit+Vector3(0,0,2),null,"head",{"position":hit,"direction":Vector3(0,0,-1),"shot_id":91021})
    expect(enemy.state==Enemy.State.DEAD,"authoritative Enemy death remains gameplay-owned")
    expect(is_instance_valid(enemy._rig.death_presenter) and enemy._rig.death_presenter.started,"Enemy uses production death presenter")
    expect(enemy._rig.death_ragdoll.state=="simulating","physics owns final production pose")
    expect(enemy._rig.death_handoff.consumed(),"P5 handoff serial consumed once")
    expect(enemy._rig.death_registry_id>0 and enemy._rig.death_registry.entries.size()==1,"scene registry adopts complete corpse kit")
    expect(not enemy._gun.visible and is_instance_valid(enemy._rig.death_presenter.dropped_weapon),"held production rifle released exactly once")
    var registry_size:int=enemy._rig.death_registry.entries.size()
    var gun=enemy._rig.death_presenter.dropped_weapon
    enemy._die(false)
    expect(enemy._rig.death_registry.entries.size()==registry_size and enemy._rig.death_presenter.dropped_weapon==gun,"duplicate lethal callback is idempotent")
    expect(is_zero_approx(enemy._visual.rotation.x),"legacy root-tween fallback is not stacked on ragdoll")
    var hostage:=Hostage.new();world.add_child(hostage);hostage.set_process(false);hostage.set_physics_process(false)
    warm(hostage._rig)
    var chest:=hostage._rig.point_of("Chest")
    hostage.take_damage(999.0,false,chest+Vector3(1,0,0),null,"torso",{"position":chest,"direction":Vector3(-1,0,0),"shot_id":91022})
    expect(hostage.state==Hostage.State.DEAD,"Hostage gameplay death rule preserved")
    expect(is_instance_valid(hostage._rig.death_presenter) and hostage._rig.death_presenter.started,"unarmed Hostage uses same presenter contract")
    expect(hostage._rig.death_presenter.dropped_weapon==null,"unarmed role does not manufacture a weapon")
    expect(hostage._rig.death_registry==enemy._rig.death_registry and hostage._rig.death_registry.entries.size()==2,"roles share one scene-owned death registry")
    var buddy:=Buddy.new();world.add_child(buddy);buddy.set_process(false);buddy.set_physics_process(false)
    warm(buddy._rig)
    buddy._fall() # A lethal hit may arrive before the nonlethal fall tween ends.
    var death_root_pose:Transform3D=buddy._visual.transform
    buddy.velocity=Vector3(.7,0,-.2);buddy._die()
    expect(buddy.is_dead and is_instance_valid(buddy._rig.death_presenter) and buddy._rig.death_presenter.started,"Buddy bleed-out enters the same production presenter")
    expect(buddy._rig.death_registry==enemy._rig.death_registry and buddy._rig.death_registry.entries.size()==3,"Buddy corpse joins the scene-owned lifecycle")
    expect(is_instance_valid(buddy._rig.death_presenter.dropped_weapon),"Buddy production weapon releases through the shared callback")
    expect(buddy._rig.death_presenter._context.velocity.is_equal_approx(Vector3(.7,0,-.2)),"presenter receives velocity before gameplay clears it")
    var motion:Dictionary=enemy._rig._ragdoll_motion({"spine03":Vector3(1,2,3)},Vector3.ZERO)
    expect(motion.abdomen.linear==Vector3(1,2,3),"abdomen motion comes from profile spine03, not compatibility spine02")
    expect(motion.size()==enemy._rig.death_ragdoll.profile.segments.size(),"handoff covers exactly configured physics parts")
    for i in 40:await get_tree().physics_frame
    expect(buddy._visual.transform.is_equal_approx(death_root_pose),"pre-death downed tween cannot move the physics root")
    enemy._rig.update(1.0/60.0,0.0)
    var sk:Skeleton3D=enemy._rig.actor.skeleton
    var head_world:Vector3=sk.to_global(sk.get_bone_global_pose(sk.find_bone("head")).origin)
    expect(enemy._rig.point_of("Head").distance_to(head_world)<.001,"compatibility attachments follow the physical skeleton")
    expect(enemy._rig.death_ragdoll.state in ["simulating","frozen"] and hostage._rig.death_ragdoll.state in ["simulating","frozen"] and buddy._rig.death_ragdoll.state in ["simulating","frozen"],"all production ragdolls remain finite and active")
    var cold:=Enemy.new();world.add_child(cold);cold.set_process(false);cold.set_physics_process(false)
    cold.take_damage(999.0,false,Vector3(0,1,2),null,"torso")
    expect(is_instance_valid(cold._rig.death_presenter) and cold._rig.death_presenter.started,"spawn-frame death does not require a warmed handoff")
    expect(is_instance_valid(cold._rig.death_presenter.dropped_weapon),"spawn-frame held weapon still releases")
    var registry=enemy._rig.death_registry
    expect(registry.retire(enemy._rig.death_registry_id),"explicit registry retirement accepted")
    expect(registry.retire(hostage._rig.death_registry_id),"Hostage registry retirement accepted")
    for i in 2:await get_tree().physics_frame
    expect(enemy._rig.actor==null and not enemy._rig.visible,"retired skin clears adapter reference and hides compatibility visuals")
    expect(hostage._rig.actor==null and not hostage._rig.visible,"unarmed attachments retire with the skin")
    enemy._physics_process(1.0/60.0)
    hostage._physics_process(1.0/60.0)
    expect(is_instance_valid(enemy) and enemy.state==Enemy.State.DEAD,"corpse cleanup preserves authoritative mission actor")
    expect(is_instance_valid(hostage) and hostage.state==Hostage.State.DEAD,"cleanup does not change Hostage gameplay death")
    print("[PRODUCTION-DEATH-PRESENTER] checks=%d failed=%d"%[checks,failures])
    world.free();AudioManager.request_quit(failures)
