extends Node3D
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("RESTRAINT_INTEGRATION ",label,": ",value)
func _ready() -> void:run.call_deferred()
func run() -> void:
    seed(20261020);Effects.level_root=self
    # Near-pickup fixtures must have real ground support, just like production.
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(30,.2,30);shape.shape=box;shape.position.y=-.1
    floor_body.add_child(shape);add_child(floor_body)
    await get_tree().physics_frame
    var body:=Enemy.new();add_child(body);body.set_process(false);body.set_physics_process(false)
    var rig=body._rig;var sk:Skeleton3D=rig.actor.skeleton
    for i in 60:body._update_rig(1.0/60)
    var start:=body.global_transform
    body._surrender()
    ok(body.out_of_fight() and body.state==Enemy.State.SURRENDER,"rule protection immediate before animation")
    ok(body._gun.visible,"weapon still held only while lowering")
    for i in 26:body._update_rig(1.0/60)
    ok(body._gun.visible and rig.restraint.clock<.45,"no premature physical drop")
    for i in 4:body._update_rig(1.0/60)
    ok(not body._gun.visible and is_instance_valid(body._gun_world),"actual drop confirmed before raising hands")
    var gun=body._gun_world
    for i in 114:body._update_rig(1.0/60)
    print("RESTRAINT_ONE_METRIC hip=",S.point(sk,"pelvis")," knees=",S.point(sk,"lowerleg01.R")," / ",S.point(sk,"lowerleg01.L"))
    ok(S.point(sk,"lowerleg01.R").y+.08<S.point(sk,"lowerleg01.L").y,"single knee visibly precedes second knee")
    ok(S.point(sk,"lowerleg01.R").y<.16,"single kneeling knee actually near floor, not hovering above it")
    for i in 90:body._update_rig(1.0/60)
    ok(rig.restraint.phase()=="surrender_hold","full kneel reaches hold")
    ok(body._gun_world==gun,"drop generated exactly once")
    for side:String in ["R","L"]:
        ok(S.point(sk,"lowerleg01."+side).y>.04 and S.point(sk,"lowerleg01."+side).y<.17,"both knees near ground not through floor")
        ok(S.point(sk,"wrist."+side).y>S.point(sk,"head").y-.35,"hands visibly raised in kneeling surrender")
    body.arrest()
    ok(body.state==Enemy.State.ARRESTED and rig.restraint.bound,"arrest rule protection immediate")
    var max_step:=0.0;var prev:=S.point(sk,"wrist.R")
    for i in 100:
        body._update_rig(1.0/60);var now:=S.point(sk,"wrist.R");max_step=maxf(max_step,now.distance_to(prev));prev=now
    ok(max_step<.08,"cuff wrists move continuously without teleport")
    ok(S.point(sk,"wrist.R").distance_to(S.point(sk,"wrist.L"))<.17,"wrists together behind")
    ok(S.point(sk,"wrist.R").z<S.point(sk,"pelvis").z-.08,"cuffed hands actually behind native torso")
    ok(body.global_transform==start,"presentation does not move gameplay body")
    body.free();gun.free()
    for early:float in [.0,.25,1.5]:
        var e:=Enemy.new();add_child(e);e.set_process(false);e.set_physics_process(false)
        e._update_rig(.016);e._surrender()
        for i in int(early*60):e._update_rig(1.0/60)
        e.arrest()
        for i in 100:e._update_rig(1.0/60)
        ok(e.state==Enemy.State.ARRESTED and not e._gun.visible and e._rig.restraint.mode=="cuffed","early arrest completes without gun behind back "+str(early))
        var drop=e._gun_world;e.free()
        if is_instance_valid(drop):drop.free()
    var restored:=Enemy.new();add_child(restored);restored.set_process(false);restored.set_physics_process(false)
    restored._update_rig(.016);restored._surrender()
    for i in 180:restored._update_rig(1.0/60)
    restored.state=Enemy.State.COMBAT
    for i in 90:restored._update_rig(1.0/60)
    ok(restored._rig.restraint.mode=="none" and restored._rig.pose_name()=="aim","authoritative combat restore cancels stale surrender writer")
    restored.free()
    for elapsed:float in [.20,.80]:
        var dying:=Enemy.new();add_child(dying);dying.set_process(false);dying.set_physics_process(false)
        dying._update_rig(.016);dying._surrender()
        for i in int(elapsed*60):dying._update_rig(1.0/60)
        var before_props:=Effects.props_alive();var was_held:bool=dying._gun.visible
        dying._die(false)
        for i in 20:dying._update_rig(1.0/60)
        ok(dying._rig.restraint.mode=="none" and not dying._gun.visible,"death cancels lowering/raising timeline "+str(elapsed))
        ok(Effects.props_alive()==before_props+(1 if was_held else 0),"death never duplicates an already released weapon")
        dying.free()
    var rebel:=Enemy.new();add_child(rebel);rebel.set_process(false);rebel.set_physics_process(false)
    rebel._update_rig(.016);rebel._surrender()
    for i in 250:rebel._update_rig(1.0/60)
    var rebel_drop:RigidBody3D=rebel._gun_world
    rebel_drop.freeze=true;rebel_drop.linear_velocity=Vector3.ZERO;rebel_drop.angular_velocity=Vector3.ZERO
    rebel_drop.global_position=rebel.global_position+Vector3(5.5,.1,0)
    rebel._rebel()
    ok(rebel.state==Enemy.State.SURRENDER and not rebel._gun.visible and not rebel._rig.pickup.active(),"rebellion cannot retrieve an out-of-range weapon by teleport")
    rebel_drop.global_position=rebel.global_position+Vector3(.3,.6,0)
    rebel_drop.freeze=false;rebel_drop.sleeping=false
    rebel_drop.linear_velocity=Vector3.ZERO;rebel_drop.angular_velocity=Vector3.ZERO
    for frame in 180:await get_tree().physics_frame
    rebel._rebel();rebel._update_rig(.016)
    ok(rebel.state==Enemy.State.SURRENDER and rebel._rig.pickup.phase=="observe" and not rebel._gun.visible and not rebel_drop.is_queued_for_deletion(),"nearby rebellion starts physical intent instead of instant armed combat")
    rebel._cancel_weapon_pickup("test_cleanup")
    rebel.free()
    var h:=Hostage.new();add_child(h);h.set_process(false);h.set_physics_process(false)
    h._rig.update(.016,0);h._sync_blindfold()
    var eyes:Vector3=(S.point(h._rig.actor.skeleton,"eye.L")+S.point(h._rig.actor.skeleton,"eye.R"))*.5
    ok(h._band.global_position.distance_to(h._rig.actor.skeleton.to_global(eyes))<.001,"blindfold follows actual native eyes, not legacy above-head offset")
    ok(h._rig.actor!=null and h._rig.restraint.mode=="tied","hostage uses native skinned kneeling-bound rig")
    var hsk:Skeleton3D=h._rig.actor.skeleton
    ok(S.point(hsk,"pelvis").y<.5,"hostage starts actually kneeling")
    var hp:=h.hp;h.rescue();h.rescue()
    ok(h.state==Hostage.State.RESCUED and h._rig.restraint.mode=="rise","rescue starts rise once")
    var worst_support:=0.0
    for i in 135:
        h._rig.update(1.0/60,0)
        var minimum:=INF
        for side:String in ["L","R"]:
            minimum=minf(minimum,minf(S.point(hsk,"lowerleg01."+side).y-.15,S.point(hsk,"foot."+side).y-.085))
        worst_support=maxf(worst_support,minimum)
    ok(worst_support<.003,"bound rise always has planted foot or grounded knee, never both boots floating")
    ok(h._rig.restraint.mode=="standing_bound" and h._rig.restraint.bound,"rescued hostage stands without uncuff")
    ok(S.point(hsk,"pelvis").y>.9 and S.point(hsk,"wrist.R").z<S.point(hsk,"pelvis").z-.08,"standing bound visible body and wrist position")
    h.take_damage(999,true,Vector3.ZERO)
    ok(h.hp==hp,"rescued target protection preserved")
    h.velocity=Vector3(0,0,-1.55)
    for i in 40:h._rig.update(1.0/60,1.55)
    ok(h._rig.restraint.bound and S.point(hsk,"wrist.R").distance_to(S.point(hsk,"wrist.L"))<.17,"escort locomotion keeps hands behind together")
    h.free()
    print("[RESTRAINT-INTEGRATION] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
