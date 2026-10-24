extends "res://tests/character_gameplay/stair_stall_hop.gd"
## Kill actual airborne recovery actors: no injected launch velocity/position.
func setup_view(_role:int)->void:pass
func finish()->void:AudioManager.request_quit(failed)
func run()->void:
    seed(20261023);Effects.level_root=self
    box(Vector3(0,-.1,0),Vector3(12,.2,16))
    for role in 2:
        setup_view(role)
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
        var phases:Dictionary={}
        var airborne:=false
        var landed:=false
        var motor_unchanged:=true
        var finite:=true
        var air_steps:=true
        var grip_error:=0.0
        var previous_serial:int=actor._rig.step_serial
        for frame in 300:
            await get_tree().physics_frame
            if actor is Enemy:actor._move(1.8,1.0/60.0)
            else:actor._move_nav(1.8,1.0/60.0)
            var before_transform:=actor.global_transform
            var before_velocity:=actor.velocity
            actor._update_rig(1.0/60.0)
            motor_unchanged=motor_unchanged and actor.global_transform==before_transform and actor.velocity==before_velocity
            var rig:Node=actor._rig
            var jump=rig.get("jump_motion")
            if jump!=null:phases[jump.phase]=true
            if not actor.is_on_floor() and actor._stair_hop.launches>0:
                airborne=true
                air_steps=air_steps and rig.step_serial==previous_serial and rig.ground_contacts==0
            previous_serial=rig.step_serial
            var sk:Skeleton3D=rig.actor.skeleton
            for index in sk.get_bone_count():finite=finite and sk.get_bone_global_pose(index).is_finite()
            var hand:Transform3D=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
            grip_error=maxf(grip_error,(hand*rig.actor.support_grip).origin.distance_to(sk.get_bone_global_pose(sk.find_bone("wrist.L")).origin))
            if airborne and actor.is_on_floor():landed=true
            if landed and phases.has("landing") and jump!=null and jump.phase=="grounded":break
        print("HOP_VISUAL ",JSON.stringify({"role":role,"phases":phases,"grip_error":grip_error,"launches":actor._stair_hop.launches}))
        ok(airborne and landed,"actual hop lands role "+str(role))
        ok(phases.has("takeoff"),"dedicated takeoff role "+str(role))
        ok(phases.has("airborne"),"dedicated flight role "+str(role))
        ok(phases.has("landing"),"dedicated landing role "+str(role))
        ok(phases.has("grounded"),"returns to normal animation role "+str(role))
        ok(motor_unchanged,"visual never writes motor role "+str(role))
        ok(finite,"all actual bones finite role "+str(role))
        ok(air_steps,"no airborne footsteps or floor IK role "+str(role))
        ok(grip_error<.035,"support grip maintained role "+str(role))
        actor.queue_free();await get_tree().physics_frame
    print("[STAIR-HOP-VISUAL] checks=%d failed=%d"%[checks,failed]);finish()
