extends "res://tests/character_gameplay/stair_stall_hop.gd"
## Controlled pre-aged stall, NOT a claim that the normal Player route stalls.
## Contact is established by real move_and_slide. Only the helper timer is aged;
## actual launch must come from the inherited operator's Input jump action.
class JumpOperator:
    extends "res://tests/villa_round2/play_full_mission.gd"
    var max_vy:=0.0
    var saw_input:=false
    func _ready()->void:pass
    func tick()->void:
        saw_input=saw_input or Input.is_action_pressed("jump")
        await super.tick()
        max_vy=maxf(max_vy,actor.velocity.y)
        if frames>=300:result={"fixture_budget":true}
func run()->void:
    seed(20261023);Effects.level_root=self
    box(Vector3(0,-.1,0),Vector3(8,.2,4))
    for index in 3:
        var h:=.18*(index+1);box(Vector3(.16+.32*index,h*.5,0),Vector3(.32,h,1.2))
    box(Vector3(1.65,.27,0),Vector3(1.4,.54,1.2))
    var region:=NavigationRegion3D.new()
    preload("res://scripts/world/level_sample_builder.gd").configure_navigation_region(region)
    var mesh:=NavigationMesh.new();mesh.set_vertices(PackedVector3Array([Vector3(-1.5,.01,-.5),Vector3(-1.5,.01,.5),Vector3(2.3,.55,.5),Vector3(2.3,.55,-.5)]));mesh.add_polygon(PackedInt32Array([0,1,2,3]));region.navigation_mesh=mesh;add_child(region)
    var ready:=false
    var nav_deadline:=Time.get_ticks_msec()+10000
    for frame in 6000:
        if Time.get_ticks_msec()>nav_deadline:break
        await get_tree().physics_frame
        if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)>0 and NavigationServer3D.region_get_iteration_id(region.get_rid())>0:ready=true;break
    ok(ready,"navigation synchronized")
    var actor:=Player.new();actor.position=Vector3(-.8,.005,0);add_child(actor);actor.set_physics_process(false)
    for frame in 30:
        await get_tree().physics_frame
        actor.velocity=Vector3(1.8,-.3,0);actor.move_and_slide()
    ok(actor.is_on_floor() and actor.is_on_wall(),"real grounded stair contact")
    var op:=JumpOperator.new();add_child(op);op.scene=self;op.actor=actor;op.previous=actor.global_position
    ok(op.stair_hop.can_hop(actor,Vector3.RIGHT,actor.JUMP_SPEED),"Player capsule passes shared guard")
    var prime:Dictionary=op.stair_hop.step(actor,Vector3.RIGHT,2.8,.549,true,actor.JUMP_SPEED)
    ok(not prime.launch,"timer setup does not launch or move Player")
    actor.set_physics_process(true)
    var reached:=await op.move_to(Vector3(1.8,.55,0),.18)
    op.stop()
    for frame in 90:
        if actor.is_on_floor():break
        await op.tick()
    ok(op.saw_input,"operator sends existing jump Input action")
    ok(op.max_vy>4.0,"production Player motor gives real upward velocity")
    ok(op.stair_hop.launches==1,"one bounded jump launch")
    ok(reached and actor.global_position.x>1.5 and actor.is_on_floor(),"actual input reaches and lands on platform")
    ok(op.max_step<.12,"no horizontal teleport")
    ok(not Input.is_action_pressed("jump"),"jump input released after pulse and stop")
    print("OPERATOR_STAIR_CASE ",JSON.stringify({"launches":op.stair_hop.launches,"max_vy":op.max_vy,"max_step":op.max_step,"position":str(actor.global_position)}))
    actor.set_physics_process(false);op.queue_free();actor.queue_free()
    print("[OPERATOR-STAIR-INPUT] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
