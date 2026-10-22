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
    buddy.velocity=Vector3(.7,0,-.2);buddy._die()
    expect(buddy.is_dead and is_instance_valid(buddy._rig.death_presenter) and buddy._rig.death_presenter.started,"Buddy bleed-out enters the same production presenter")
    expect(buddy._rig.death_registry==enemy._rig.death_registry and buddy._rig.death_registry.entries.size()==3,"Buddy corpse joins the scene-owned lifecycle")
    expect(is_instance_valid(buddy._rig.death_presenter.dropped_weapon),"Buddy production weapon releases through the shared callback")
    for i in 8:await get_tree().physics_frame
    expect(enemy._rig.death_ragdoll.state in ["simulating","frozen"] and hostage._rig.death_ragdoll.state in ["simulating","frozen"] and buddy._rig.death_ragdoll.state in ["simulating","frozen"],"all production ragdolls remain finite and active")
    print("[PRODUCTION-DEATH-PRESENTER] checks=%d failed=%d"%[checks,failures])
    world.free();AudioManager.request_quit(failures)
