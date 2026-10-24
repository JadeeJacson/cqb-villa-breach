extends "res://tests/character_gameplay/stair_stall_hop.gd"
## Continuous six-riser stair, matching the steeper production stair profile.
func run()->void:
    seed(20261023);Effects.level_root=self
    box(Vector3(0,-.1,0),Vector3(20,.2,30))
    for role in 3:
        var z:=float(role)*6.0
        for step in 6:
            var h:=.18*(step+1);box(Vector3(.125+.25*step,h*.5,z),Vector3(.25,h,1.2))
        box(Vector3(2.2,.54,z),Vector3(1.4,1.08,1.2))
        for side in [-1,1]:box(Vector3(.6,1,z+side*.72),Vector3(5,2,.2))
        var nav:=NavigationRegion3D.new()
        preload("res://scripts/world/level_sample_builder.gd").configure_navigation_region(nav)
        var mesh:=NavigationMesh.new();mesh.set_vertices(PackedVector3Array([Vector3(-1.5,.01,z-.5),Vector3(-1.5,.01,z+.5),Vector3(2.9,1.09,z+.5),Vector3(2.9,1.09,z-.5)]));mesh.add_polygon(PackedInt32Array([0,1,2,3]));nav.navigation_mesh=mesh;add_child(nav)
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
            actor._nav.avoidance_enabled=false;actor._nav.path_desired_distance=.35;actor._nav.target_desired_distance=.1;actor._nav.path_height_offset=0.0;actor._nav.target_position=Vector3(2.4,1.09,z)
            await get_tree().physics_frame
            actor._nav.get_next_path_position()
            print("STAIR_NAV ",actor._nav.get_current_navigation_path())
            if actor is Enemy:actor._nav_active=true
            for frame in 900:
                await get_tree().physics_frame
                if actor is Enemy:actor._move(1.8,1.0/60.0)
                else:actor._move_nav(1.8,1.0/60.0)
                max_vy=maxf(max_vy,actor.velocity.y)
                max_step=maxf(max_step,(Vector2(actor.global_position.x,actor.global_position.z)-Vector2(previous.x,previous.z)).length());previous=actor.global_position
                if actor.global_position.x>2.1 and actor.global_position.y>1.0:reached=true;break
        else:
            var op:=FixtureOperator.new();add_child(op);op.scene=self;op.actor=actor;op.previous=actor.global_position;actor.set_physics_process(true)
            reached=await op.move_to(Vector3(2.4,1.09,z),.18)
            max_step=op.max_step;max_vy=actor.velocity.y
            actor.set_physics_process(false);op.stop();op.queue_free()
        if role<2:ok(actor._stair_hop.launches>0 and actor._stair_hop.launches<=4,"bounded actual AI hop role "+str(role))
        print("STAIR_CASE ",JSON.stringify({"role":role,"from":str(initial),"to":str(actor.global_position),"reached":reached,"max_horizontal_step":max_step,"max_vertical_velocity":max_vy}))
        ok(reached,"actual motor reaches stair landing role "+str(role))
        ok(max_step<.12,"no horizontal teleport role "+str(role))
        ok(actor.is_on_floor() and actor.global_position.y<1.25,"grounded on real landing role "+str(role))
        actor.queue_free();await get_tree().physics_frame
    print("[STAIR-CONTINUOUS-HOP] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
