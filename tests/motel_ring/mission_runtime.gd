extends Node3D
const Builder=preload("res://scripts/motel_ring/mission_builder.gd")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null) -> void:
    checks.append({"name":label,"ok":ok,"details":details})
    print("[MOTEL-MISSION] ",label,": ",ok," ",details)
func _ready() -> void:
    seed(20261023)
    var initialized:Dictionary=await Builder.initialize(self)
    check("production_world_initialized",initialized.ok,initialized)
    if initialized.ok:
        var s:Dictionary=Builder.state(self)
        check("production_doors_only",s.doors.size()==38 and get_tree().get_nodes_in_group("prop").filter(func(x):return x is MotelRingSiteDoor).is_empty(),s.doors.size())
        check("owned_navigation_queryable",s.navigation.ready and s.navigation.diagnostics.queryable,s.navigation)
        Builder.spawn_enemies(self,20261023,{"enemies":2,"marksmen":1,"rush":1})
        Builder.spawn_hostages(self,20261023)
        Builder.spawn_evidence(self,20261023)
        var buddy:=Builder.make_buddy();buddy.position=Builder.get_buddy_entry_for(self);add_child(buddy)
        var player:=Player.new();player.position=Builder.get_player_entry_for(self);add_child(player)
        var actors:Array=get_tree().get_nodes_in_group("enemies")+get_tree().get_nodes_in_group("hostages")+[buddy,player]
        for actor in actors:actor.set_physics_process(false)
        for i in 4:await get_tree().physics_frame
        var rig_errors:Array=[]
        for actor in actors:
            if actor==player:continue
            var rig:Node=actor.get("_rig")
            if rig==null or rig.get("actor")==null or not rig.actor.movement_ready:rig_errors.append(str(actor.name))
        check("production_skinned_actors_ready",rig_errors.is_empty() and actors.size()==6,rig_errors)
        var fps=player.weapon_mgr.director
        check("production_player_v4_weapon_ready",fps!=null and fps.view!=null and fps.view.failure.is_empty(),null if fps==null else fps.view.failure)
        check("production_evidence_count",get_tree().get_nodes_in_group("evidence").size()==3,get_tree().get_nodes_in_group("evidence").size())
        var route_errors:Array=[]
        var origin:=Builder.point(self,s.spec.entry)
        for id in s.spec.anchors:
            if not id.begins_with("room."):continue
            var at:=Builder.point(self,id)
            var navmap:=get_world_3d().navigation_map
            var path:=NavigationServer3D.map_get_path(navmap,origin,at,true)
            if path.is_empty() or Vector2(path[-1].x-at.x,path[-1].z-at.z).length()>.05:route_errors.append({"id":id,"at":at,"last":Vector3.INF if path.is_empty() else path[-1],"snap":NavigationServer3D.map_get_closest_point(navmap,at)})
        check("all_82_room_points_reachable_5cm",route_errors.is_empty(),route_errors)
        var fit_errors:Array=[]
        for id in s.spec.anchors:
            if id.begins_with("room."):
                var problem:=Builder.fit_error(self,s,Builder.point(self,id))
                if not problem.is_empty():
                    var cap:=CapsuleShape3D.new();cap.height=1.8;cap.radius=.34
                    var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1|4;q.transform.origin=Builder.point(self,id)+Vector3.UP*.93
                    var hits:=get_world_3d().direct_space_state.intersect_shape(q,4)
                    fit_errors.append({"id":id,"error":problem,"point":Builder.point(self,id),"hits":hits.map(func(x):return str(x.collider.get_path()))})
        check("all_room_capsules_and_owned_nav_5cm",fit_errors.is_empty(),fit_errors)
        var sight_errors:Array=[]
        for floor_y in [0.0,3.3]:
            var rays:Array=[]
            for z in [-14.2,-6.2,6.2,14.2]:rays.append([Vector3(-9.7,floor_y+1.65,z),Vector3(9.7,floor_y+1.65,z)])
            for x in [-17.2,-9.2,9.2,17.2]:rays.append([Vector3(x,floor_y+1.65,-4.7),Vector3(x,floor_y+1.65,4.7)])
            # Outer side piers are beyond the inner courtyard span.
            rays[4]=[Vector3(-17.2,floor_y+1.65,-12.0),Vector3(-17.2,floor_y+1.65,12.0)]
            rays[7]=[Vector3(17.2,floor_y+1.65,-12.0),Vector3(17.2,floor_y+1.65,12.0)]
            for ray in rays:
                var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray[0],ray[1],1))
                if hit.is_empty() or not hit.collider.has_meta("motel_tactical"):sight_errors.append(ray)
        check("16_gallery_centerlines_hit_authored_solid",sight_errors.is_empty(),sight_errors)
        var courtyard_rays:Array=[ [Vector3(-4,1.65,-2.5),Vector3(0,1.65,-2.5)], [Vector3(0,1.65,2.5),Vector3(4,1.65,2.5)], [Vector3(-4,5,-2.5),Vector3(-4,1.65,-2.5)], [Vector3(4,5,2.5),Vector3(4,1.65,2.5)] ]
        var courtyard_errors:Array=[]
        for ray in courtyard_rays:
            var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray[0],ray[1],1))
            if hit.is_empty() or not hit.collider.has_meta("motel_tactical"):courtyard_errors.append(ray)
        check("courtyard_standing_and_overhead_occlusion",courtyard_errors.is_empty(),courtyard_errors)
        var door_errors:Array=[]
        for id in s.doors:
            var door:Door=s.doors[id]
            door._dir=door.push_dir(door.get_meta("ai_open_from"))
            var col:CollisionShape3D=door._body.get_child(0)
            for degrees in range(0,101,5):
                var pose:=Transform3D(Basis(Vector3.UP,door._base_rot+deg_to_rad(degrees)*door._open_sign*door._dir),door.position)
                var q:=PhysicsShapeQueryParameters3D.new();q.shape=col.shape;q.collision_mask=1
                q.transform=door.get_parent_node_3d().global_transform*pose*col.transform
                if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
                    door_errors.append({"id":id,"degrees":degrees,"hits":get_world_3d().direct_space_state.intersect_shape(q,4).map(func(x):return str(x.collider.get_path()))});break
            door.ai_open()
        for i in 40:await get_tree().physics_frame
        var opening_errors:Array=[]
        for id in s.doors:
            var door:Door=s.doors[id]
            if door.open_frac<.99:opening_errors.append(id)
        check("production_door_full_sweeps_clear_static",door_errors.is_empty(),door_errors)
        check("all_38_ai_opened_real_panels",opening_errors.is_empty(),opening_errors)
    # A frame-count wait does not retire native audio-thread playback. Use the
    # production bounded drain contract; timeout is an explicit failed assertion.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    var report:Dictionary={"scope":"real project/autoload scene test; not Windows or full combat acceptance","engine":Engine.get_version_info().string,"checks":checks,"failures":failures}
    FileAccess.open("user://motel-mission-runtime.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("[MOTEL-MISSION-COMPLETE] checks=",checks.size()," failures=",failures)
    if is_instance_valid(Effects.level_root):Effects.level_root=null
    AudioManager.stop_all()
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
