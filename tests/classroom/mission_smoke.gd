extends Node3D
## classroom 建图冒烟：装配 + 导航烘焙 + 全锚点可达/fit。
## 跑法：Godot_console --headless --path . res://tests/classroom/mission_smoke.tscn
const Builder=preload("res://scripts/classroom/mission_builder.gd")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null) -> void:
    checks.append({"name":label,"ok":ok,"details":details})
    print("[CLASSROOM] ",label,": ",ok," ",details)
func _ready() -> void:
    seed(20261031)
    var t0:=Time.get_ticks_msec()
    var initialized:Dictionary=await Builder.initialize(self)
    check("campus_initialized",initialized.ok,initialized if not initialized.ok else {"ms":Time.get_ticks_msec()-t0})
    if initialized.ok:
        var s:Dictionary=Builder.state(self)
        var world:Node=s.root
        check("world_build_counts",world.build_counts.get("rooms",0)==32 and world.build_counts.get("failed",0)==0,world.build_counts)
        check("owned_navigation_queryable",s.navigation.ready and s.navigation.diagnostics.queryable,s.navigation)
        Builder.spawn_enemies(self,20261031,{"enemies":12,"marksmen":2,"rush":3})
        Builder.spawn_hostages(self,20261031)
        Builder.spawn_evidence(self,20261031)
        check("enemy_count",get_tree().get_nodes_in_group("enemies").size()==12,get_tree().get_nodes_in_group("enemies").size())
        check("hostage_count",get_tree().get_nodes_in_group("hostages").size()==3,get_tree().get_nodes_in_group("hostages").size())
        check("evidence_count",get_tree().get_nodes_in_group("evidence").size()==3,get_tree().get_nodes_in_group("evidence").size())
        var player:=Player.new();player.position=Builder.get_player_entry_for(self);add_child(player)
        player.set_physics_process(false)
        for i in 4:await get_tree().physics_frame
        # 全锚点可达：从出生点 map_get_path，终点水平误差 ≤5cm
        var route_errors:Array=[]
        var origin:=Builder.point(self,s.spec.entry)
        var navmap:=get_world_3d().navigation_map
        for id in s.spec.anchors:
            var at:=Builder.point(self,id)
            var path:=NavigationServer3D.map_get_path(navmap,origin,at,true)
            if path.is_empty() or Vector2(path[-1].x-at.x,path[-1].z-at.z).length()>.05:
                route_errors.append({"id":id,"at":at,"last":Vector3.INF if path.is_empty() else path[-1],"snap":NavigationServer3D.map_get_closest_point(navmap,at)})
        check("all_anchors_reachable_5cm",route_errors.is_empty(),route_errors)
        var fit_errors:Array=[]
        for id in s.spec.anchors:
            var problem:=Builder.fit_error(self,s,Builder.point(self,id))
            if not problem.is_empty():
                var cap2:=CapsuleShape3D.new();cap2.height=1.8;cap2.radius=.34
                var q2:=PhysicsShapeQueryParameters3D.new();q2.shape=cap2;q2.collision_mask=1;q2.transform.origin=Builder.point(self,id)+Vector3.UP*.93
                var hits:=get_world_3d().direct_space_state.intersect_shape(q2,4)
                fit_errors.append({"id":id,"error":problem,"point":Builder.point(self,id),
                    "hits":hits.map(func(x):return str(x.collider.name))})
        check("all_anchor_capsules_fit",fit_errors.is_empty(),fit_errors)
        # 四玩法 configure_scenario 冒烟（op=0..3 都能出表）
        var sc_errors:Array=[]
        for op in 4:
            var row:Dictionary=Builder.configure_scenario({"op":op,"mission":4},self)
            if row.is_empty() or String(row.get("name",""))=="" or row.get("par",[]).is_empty():
                sc_errors.append(op)
        check("configure_scenario_4ops",sc_errors.is_empty(),sc_errors)
        # 前后门成对：每间教室 room 后门与 front 前门都在 doors 表
        var door_ids:Array=s.doors.keys()
        var back:int=0;var front:int=0
        for did in door_ids:
            if String(did).begins_with("door.room."):back+=1
            elif String(did).begins_with("door.front."):front+=1
        check("front_and_back_doors_paired",back==32 and front==32,{"back":back,"front":front})
        # 噪声道具：刚体已带接触监听（撞击→SoundBus.CONTACT）
        var rbs:=world.find_children("*","RigidBody3D",true,false)
        var rb_ok:=true
        for c in rbs:
            if not (c as RigidBody3D).contact_monitor:rb_ok=false
        check("noise_props_wired",rbs.size()>=32 and rb_ok,{"count":rbs.size()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    var report:Dictionary={"scope":"classroom build smoke","engine":Engine.get_version_info().string,"checks":checks,"failures":failures}
    FileAccess.open("user://classroom-mission-smoke.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("[CLASSROOM-COMPLETE] checks=",checks.size()," failures=",failures)
    if is_instance_valid(Effects.level_root):Effects.level_root=null
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
