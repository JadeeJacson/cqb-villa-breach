extends "res://tests/character_gameplay/stair_stall_hop.gd"
## Kill actual airborne recovery actors: no injected launch velocity/position.
func run()->void:
    seed(20261023);Effects.level_root=self
    box(Vector3(0,-.1,0),Vector3(12,.2,16))
    for role in 2:
        var z:=float(role)*6.0
        for index in 3:
            var h:=.18*(index+1);box(Vector3(.16+.32*index,h*.5,z),Vector3(.32,h,1.2))
        box(Vector3(1.65,.27,z),Vector3(1.4,.54,1.2))
        for side in [-1,1]:box(Vector3(.6,1,z+side*.72),Vector3(5,2,.2))
        var region:=NavigationRegion3D.new();preload("res://scripts/world/level_sample_builder.gd").configure_navigation_region(region)
        var mesh:=NavigationMesh.new();mesh.set_vertices(PackedVector3Array([Vector3(-1.5,.01,z-.5),Vector3(-1.5,.01,z+.5),Vector3(2.3,.55,z+.5),Vector3(2.3,.55,z-.5)]));mesh.add_polygon(PackedInt32Array([0,1,2,3]));region.navigation_mesh=mesh;add_child(region)
        var ready:=false
        var nav_deadline:=Time.get_ticks_msec()+10000
        for frame in 6000:
            if Time.get_ticks_msec()>nav_deadline:break
            await get_tree().physics_frame
            if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)>0 and NavigationServer3D.region_get_iteration_id(region.get_rid())>0 and NavigationServer3D.map_get_closest_point_owner(get_world_3d().navigation_map,Vector3(.4,.25,z))==region.get_rid():ready=true;break
        ok(ready,"navigation owns airborne lane "+str(role))
        var actor:CharacterBody3D=Enemy.new() if role==0 else Buddy.new();actor.position=Vector3(-.8,.005,z);add_child(actor);actor.set_process(false);actor.set_physics_process(false)
        for frame in 4:
            await get_tree().physics_frame
            actor.velocity=Vector3(0,-.1,0);actor.move_and_slide();actor._update_rig(1.0/60.0)
        actor._nav.avoidance_enabled=false;actor._nav.path_desired_distance=.22;actor._nav.target_desired_distance=.1;actor._nav.path_height_offset=0.0;actor._nav.target_position=Vector3(1.8,.55,z)
        await get_tree().physics_frame
        actor._nav.get_next_path_position()
        if actor is Enemy:actor._nav_active=true
        var airborne:=false
        for frame in 240:
            await get_tree().physics_frame
            if actor is Enemy:actor._move(1.8,1.0/60.0)
            else:actor._move_nav(1.8,1.0/60.0)
            actor._update_rig(1.0/60.0)
            if actor._stair_hop.launches>0 and not actor.is_on_floor() and actor.velocity.y>3.0:airborne=true;break
        ok(airborne,"production recovery makes actor airborne "+str(role))
        var launch_velocity:=actor.velocity
        var anchor:=actor.global_position
        if actor is Enemy:actor.take_damage(999.0,false,anchor+Vector3(0,1,2),null,"torso")
        else:actor._die()
        var rig:Node=actor._rig
        ok(actor.is_dead,"authoritative death "+str(role))
        ok(not rig.jump_motion.active(),"death immediately cancels airborne visual writer "+str(role))
        ok(is_instance_valid(rig.death_presenter) and rig.death_presenter.started,"production presenter accepts airborne actor "+str(role))
        ok(rig.death_presenter._context.velocity.is_equal_approx(launch_velocity),"upward and forward velocity captured before clearing "+str(role))
        ok(rig.death_handoff.consumed(),"single P5 handoff "+str(role))
        var gun:Node=rig.death_presenter.dropped_weapon
        ok(is_instance_valid(gun),"single real weapon release "+str(role))
        if actor is Enemy:actor._die(false)
        else:actor._die()
        ok(rig.death_presenter.dropped_weapon==gun,"duplicate death is idempotent "+str(role))
        for frame in 90:
            await get_tree().physics_frame
            actor._physics_process(1.0/60.0)
        ok(actor.global_position.is_equal_approx(anchor),"dead motor cannot resume hop "+str(role))
        ok(rig.death_ragdoll.state in ["simulating","frozen"],"ragdoll remains valid, not a natural-sleep claim "+str(role))
        ok(rig.death_registry.retire(rig.death_registry_id),"complete airborne corpse retirement "+str(role))
        actor.queue_free();await get_tree().physics_frame
    print("[STAIR-HOP-DEATH] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
