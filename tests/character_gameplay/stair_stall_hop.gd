extends Node3D
## Physical treads, actual production motors and actual operator input.
class FixtureOperator:
    extends "res://tests/villa_round2/play_full_mission.gd"
    func _ready()->void:pass
    func tick()->void:
        await super.tick()
        if frames>=480:result={"fixture_budget":true}
var checks:=0
var failed:=0
func ok(v:bool,label:String)->void:
    checks+=1
    if not v:failed+=1
    print("STAIR_OK " if v else "STAIR_FAIL ",label)
func box(at:Vector3,size:Vector3)->StaticBody3D:
    var body:=StaticBody3D.new();var c:=CollisionShape3D.new();var s:=BoxShape3D.new();s.size=size;c.shape=s;body.position=at;body.add_child(c);add_child(body);return body
func _ready()->void:run.call_deferred()
func run()->void:
    seed(20261023);Effects.level_root=self
    box(Vector3(0,-.1,0),Vector3(20,.2,30))
    for role in 3:
        var z:=float(role)*6.0
        for step in 3:
            var h:=.18*(step+1);box(Vector3(.16+.32*step,h*.5,z),Vector3(.32,h,1.2))
        box(Vector3(1.65,.27,z),Vector3(1.4,.54,1.2))
        for side in [-1,1]:box(Vector3(.6,1,z+side*.72),Vector3(5,2,.2))
        var nav:=NavigationRegion3D.new()
        preload("res://scripts/world/level_sample_builder.gd").configure_navigation_region(nav)
        var mesh:=NavigationMesh.new();mesh.set_vertices(PackedVector3Array([Vector3(-1.5,.01,z-.5),Vector3(-1.5,.01,z+.5),Vector3(2.3,.55,z+.5),Vector3(2.3,.55,z-.5)]));mesh.add_polygon(PackedInt32Array([0,1,2,3]));nav.navigation_mesh=mesh;add_child(nav)
        var ready:=false
        var nav_deadline:=Time.get_ticks_msec()+10000
        for frame in 6000:
            if Time.get_ticks_msec()>nav_deadline:break
            await get_tree().physics_frame
            if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)>0 and NavigationServer3D.region_get_iteration_id(nav.get_rid())>0 and NavigationServer3D.map_get_closest_point_owner(get_world_3d().navigation_map,Vector3(.4,.25,z))==nav.get_rid():ready=true;break
        ok(ready,"navigation owns lane "+str(role))
        if not ready:continue
        var actor:CharacterBody3D=Enemy.new() if role==0 else (Buddy.new() if role==1 else Player.new())
        actor.position=Vector3(-.8,.005,z);add_child(actor)
        actor.set_process(false);actor.set_physics_process(false)
        for frame in 4:
            await get_tree().physics_frame
            actor.velocity=Vector3(0,-.1,0);actor.move_and_slide()
        var initial:=actor.global_position;var max_step:=0.0;var max_vy:=0.0;var previous:=initial;var reached:=false
        if role<2:
            actor._nav.avoidance_enabled=false;actor._nav.path_desired_distance=.22;actor._nav.target_desired_distance=.1;actor._nav.path_height_offset=0.0;actor._nav.target_position=Vector3(1.8,.55,z)
            await get_tree().physics_frame
            actor._nav.get_next_path_position()
            print("STAIR_NAV ",actor._nav.get_current_navigation_path())
            if actor is Enemy:actor._nav_active=true
            for frame in 480:
                await get_tree().physics_frame
                if actor is Enemy:actor._move(1.8,1.0/60.0)
                else:actor._move_nav(1.8,1.0/60.0)
                max_vy=maxf(max_vy,actor.velocity.y)
                max_step=maxf(max_step,(Vector2(actor.global_position.x,actor.global_position.z)-Vector2(previous.x,previous.z)).length());previous=actor.global_position
                if actor.global_position.x>1.5 and actor.global_position.y>.5:reached=true;break
        else:
            var op:=FixtureOperator.new();add_child(op);op.scene=self;op.actor=actor;op.previous=actor.global_position;actor.set_physics_process(true)
            reached=await op.move_to(Vector3(1.8,.55,z),.18)
            max_step=op.max_step;max_vy=actor.velocity.y
            actor.set_physics_process(false);op.stop();op.queue_free()
        if role<2:ok(actor._stair_hop.launches>0 and actor._stair_hop.launches<=2,"bounded actual AI hop role "+str(role))
        print("STAIR_CASE ",JSON.stringify({"role":role,"from":str(initial),"to":str(actor.global_position),"reached":reached,"max_horizontal_step":max_step,"max_vertical_velocity":max_vy}))
        ok(reached,"actual motor reaches stair landing role "+str(role))
        ok(max_step<.12,"no horizontal teleport role "+str(role))
        ok(actor.is_on_floor() and actor.global_position.y<.7,"grounded on real landing role "+str(role))
        actor.queue_free();await get_tree().physics_frame
    await guards()
    print("[STAIR-STALL-HOP] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)

func guards()->void:
    for kind in ["stairs", "wall", "crate", "ceiling", "door", "narrow", "flat", "descending", "actor"]:
        var z:=40.0+checks*4.0
        box(Vector3(0,-.64 if kind=="descending" else -.1,z),Vector3(8,.2,3))
        if kind=="descending":
            box(Vector3(-.8,-.27,z),Vector3(1.6,.54,1.2))
            for index in 3:
                var top:float=-.18*(index+1)
                if top>-.54:box(Vector3(.16+.32*index,(-.54+top)*.5,z),Vector3(.32,top+.54,1.2))
        var obstacle:StaticBody3D
        if kind not in ["flat","descending"]:
            for index in (1 if kind in ["wall","crate"] else 3):
                var h:float=(2.5 if kind=="wall" else .18*(index+1))
                obstacle=box(Vector3(.16+.32*index,h*.5,z),Vector3(.32,h,.2 if kind=="narrow" else 1.2))
                if kind=="door":obstacle.set_meta("door",true)
            if kind=="ceiling":box(Vector3(.2,2.05,z),Vector3(3,.2,2))
            if kind=="actor":
                var blocker:=CharacterBody3D.new();var shape:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.height=1.8;capsule.radius=.32;shape.shape=capsule;shape.position.y=.9;blocker.add_child(shape);blocker.collision_layer=8;blocker.position=Vector3(.65,.4,z);add_child(blocker)
        var body:=CharacterBody3D.new();var c:=CollisionShape3D.new();var cap:=CapsuleShape3D.new();cap.height=1.75;cap.radius=.32;c.shape=cap;c.position.y=.875;body.add_child(c);body.position=Vector3(-.5,.005,z);body.collision_layer=2;body.collision_mask=1|4|8;add_child(body)
        for frame in 25:
            await get_tree().physics_frame
            body.velocity=Vector3(1.8,-.3,0);body.move_and_slide()
        var helper:=preload("res://scripts/ai/stair_stall_hop.gd").new()
        ok(helper.can_hop(body,Vector3.RIGHT)==(kind=="stairs"),"geometry guard "+kind)
        if kind=="stairs":
            ok(not helper.step(body,Vector3.RIGHT,1.8,1.0,false).launch,"protected actor cannot launch")
            ok(not helper.step(body,Vector3.RIGHT,0.0,1.0).launch,"stopped actor cannot launch")
            ok(not helper.step(body,Vector3.RIGHT,1.8,.1).launch,"short stall cannot launch")
            var first:=helper.step(body,Vector3.RIGHT,1.8,.5)
            ok(first.launch,"sustained stall launches once")
            ok(not helper.step(body,Vector3.RIGHT,1.8,.1).launch,"airborne phase cannot relaunch")
            helper.pause()
            ok(not helper.step(body,Vector3.RIGHT,1.8,.7).launch,"pause does not erase cooldown")
            helper.pause();helper.step(body,Vector3.RIGHT,1.8,1.0)
            helper.pause()
            for frame in 300:helper.step(body,Vector3.RIGHT,1.8,1.0/60.0)
            ok(helper.launches==2,"stationary anchor has at most two attempts")
            helper.pause()
            ok(helper.attempts==2,"pause cannot erase retry budget")
        body.queue_free();await get_tree().physics_frame
