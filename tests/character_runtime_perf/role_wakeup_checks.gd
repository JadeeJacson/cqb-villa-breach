extends Node3D
## Actual role/rig/event contracts; no AI decision or target-device FPS claim.
const Budget=preload("res://scripts/characters/locomotion/character_update_budget.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    print("ROLE_WAKEUP ",label,": ",value)
    if not value:failures+=1;push_error(label)
func tick(actor:CharacterBody3D,n:int=1)->void:
    for i in n:
        if actor is Enemy:
            actor._apply_flinch(1.0/60.0) # Production physics order before rig evaluation.
            actor._update_rig(1.0/60.0)
        elif actor is Buddy:actor._update_rig(1.0/60.0)
        else:actor._rig.update(1.0/60.0,Vector2(actor.velocity.x,actor.velocity.z).length())
func floor_contact(actor:CharacterBody3D)->void:
    for i in 4:
        await get_tree().physics_frame
        actor.velocity=Vector3(0,-.1,0);actor.move_and_slide()
    actor.velocity=Vector3.ZERO
    expect(actor.is_on_floor(),actor.name+" real floor contact")
func ports_committed(actor:CharacterBody3D)->bool:
    var areas:Array=actor.get_meta("hitboxes",[])
    if areas.is_empty():return false
    for area:Area3D in areas:
        if not PhysicsServer3D.area_get_transform(area.get_rid()).is_equal_approx(area.global_transform):return false
    return true
func spawn_role(actor:CharacterBody3D,at:Vector3)->void:
    actor.position=at;add_child(actor);actor.set_process(false);actor.set_physics_process(false)
func _ready()->void:run.call_deferred()
func run()->void:
    seed(20261023);Effects.level_root=self
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(120,.2,120)
    collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision);add_child(floor_body)
    var camera:=Camera3D.new();add_child(camera);camera.position=Vector3(0,2,0);camera.look_at(Vector3(0,2,-1));camera.current=true
    var enemy:=Enemy.new();enemy.name="ActualEnemy";spawn_role(enemy,Vector3(-8,0,40));await floor_contact(enemy)
    tick(enemy,180)
    expect(enemy._rig._update_budget.skipped>0,"offscreen stationary real patrol skips presentation")
    expect(ports_committed(enemy),"real patrol hitboxes committed while throttled")
    var evaluated:int=enemy._rig._update_budget.evaluated
    enemy.rotation.y+=.1;tick(enemy)
    expect(enemy._rig._update_budget.evaluated==evaluated+1,"actual root change evaluates same tick")
    var skips:int=enemy._rig._update_budget.skipped
    enemy.take_damage(1,false,enemy.global_position+Vector3(0,1,2));tick(enemy)
    expect(enemy.state==Enemy.State.COMBAT and enemy._rig._update_budget.evaluated==evaluated+2,"patrol damage wakes actual combat pose immediately")
    tick(enemy,120)
    expect(enemy._rig._update_budget.skipped==skips and enemy._rig.pose_name()=="aim","actual combat never enters idle schedule")
    enemy.state=Enemy.State.PATROL;tick(enemy,120)
    skips=enemy._rig._update_budget.skipped
    camera.position=enemy.global_position+Vector3(0,2,4);camera.look_at(enemy.global_position+Vector3.UP)
    tick(enemy,60)
    expect(enemy._rig._update_budget.skipped==skips,"visible patrol immediately full-rate")
    camera.position=Vector3(0,2,0);camera.look_at(Vector3(0,2,-1))
    enemy._surrender();tick(enemy,260)
    expect(enemy._rig.restraint.phase()=="surrender_hold" and not enemy._gun.visible and is_instance_valid(enemy._gun_world),"actual surrender still completes physical single drop")
    enemy.arrest();tick(enemy,180)
    expect(enemy._rig.restraint.phase()=="cuffed_hold" and enemy._rig._update_budget.skipped>skips,"actual cuffed hold enters stable schedule after transition")
    expect(ports_committed(enemy),"cuffed hitboxes stay committed on skipped frames")
    evaluated=enemy._rig._update_budget.evaluated
    var root_before:=enemy.global_transform
    var hp_before:float=enemy.hp
    enemy.take_damage(1,false,enemy.global_position+Vector3(0,1,2));tick(enemy)
    expect(enemy.hp==hp_before-1 and enemy._stun_timer>0 and enemy._rig.flinch==0,"cuffed damage applies immediately without forbidden second pose writer")
    expect(enemy.state==Enemy.State.ARRESTED and enemy.global_transform.is_equal_approx(root_before),"cuffed damage cannot move protected gameplay root")
    tick(enemy,180)
    enemy._die(false)
    expect(enemy._rig.death_presenter.started and enemy._rig.death_handoff.consumed(),"throttled actual cuffed role enters one-shot death")
    var captures:int=enemy._rig.death_handoff.capture_count
    tick(enemy,30)
    expect(enemy._rig.death_handoff.capture_count==captures,"LOD cannot resume animated capture after death")
    var hostage:=Hostage.new();hostage.name="ActualHostage";spawn_role(hostage,Vector3(0,0,40));await floor_contact(hostage)
    tick(hostage,180)
    expect(hostage._rig._update_budget.skipped>0 and hostage._rig.restraint.mode=="tied","actual tied hostage enters stable schedule")
    expect(ports_committed(hostage),"tied hostage physics areas remain current")
    evaluated=hostage._rig._update_budget.evaluated
    hostage.rescue();tick(hostage)
    expect(hostage.state==Hostage.State.RESCUED and hostage._rig._update_budget.evaluated==evaluated+1,"actual rescue wakes immediately without idle debt")
    expect(hostage._rig.restraint.clock<.04,"rise starts with current tick not deferred bound time")
    tick(hostage,150)
    expect(hostage._rig.restraint.mode=="standing_bound" and hostage._rig.restraint.bound,"rescued hostage completes rise while remaining bound")
    skips=hostage._rig._update_budget.skipped;hostage.velocity=Vector3(0,0,-1.55);tick(hostage,90)
    expect(hostage._rig._update_budget.skipped==skips,"actual moving escort never throttled")
    var buddy:=Buddy.new();buddy.name="ActualBuddy";spawn_role(buddy,Vector3(8,0,40));await floor_contact(buddy)
    tick(buddy,180)
    expect(buddy._rig._update_budget.skipped==0,"actual teammate stationary path remains full-rate")
    buddy._go_down();tick(buddy,90)
    expect(buddy.is_downed and buddy._rig._update_budget.skipped==0,"downed teammate stays full-rate")
    buddy.revive();tick(buddy,90)
    expect(not buddy.is_downed and not buddy.is_dead and buddy._rig._update_budget.skipped==0,"revive keeps responsive real teammate")
    expect(not buddy.has_meta("hitboxes") and buddy.collision_layer==2 and PhysicsServer3D.body_get_state(buddy.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM).is_equal_approx(buddy.global_transform),"revived teammate retains actual body hit collider (not Enemy Area fixtures)")
    buddy._die();tick(buddy)
    expect(buddy._rig.death_presenter.started and buddy._rig.death_handoff.consumed(),"actual teammate bleedout retains production death ownership")
    print("CHARACTER_ROLE_WAKEUP_DONE checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(failures)
