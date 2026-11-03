extends Node3D
## classroom 主管线集成验证：main.gd 同款调用序（builder.initialize → 全量
## spawn → Player/Buddy → 武器系统 → configure_scenario 四玩法）。
## 跑法：Godot_console --headless --path . res://tests/classroom/mission_runtime.tscn
const Builder=preload("res://scripts/classroom/mission_builder.gd")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null) -> void:
    checks.append({"name":label,"ok":ok,"details":details})
    print("[CLASSROOM-RT] ",label,": ",ok," ",details)
func _ready() -> void:
    seed(20261031)
    var initialized:Dictionary=await Builder.initialize(self)
    check("production_world_initialized",initialized.ok,initialized if not initialized.ok else {"ms":Time.get_ticks_msec()})
    if initialized.ok:
        var s:Dictionary=Builder.state(self)
        check("owned_navigation_queryable",s.navigation.ready and s.navigation.diagnostics.queryable,null)
        Builder.spawn_enemies(self,20261031,{"enemies":12,"marksmen":2,"rush":3})
        Builder.spawn_hostages(self,20261031)
        Builder.spawn_evidence(self,20261031)
        check("production_evidence_count",get_tree().get_nodes_in_group("evidence").size()==3,null)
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
        check("production_skinned_actors_ready",rig_errors.is_empty(),rig_errors)
        var fps=player.weapon_mgr.director
        check("production_player_v4_weapon_ready",fps!=null and fps.view!=null and fps.view.failure.is_empty(),
            null if fps==null else fps.view.failure)
        # 四玩法 configure_scenario 全量换皮（objective_director 的入口契约）
        var sc_errors:Array=[]
        for op in 4:
            var row:Dictionary=Builder.configure_scenario({"op":op,"mission":4},self)
            if row.is_empty() or row.get("par",[]).is_empty() or String(row.get("rule",""))=="":
                sc_errors.append(op)
        check("configure_scenario_4ops",sc_errors.is_empty(),sc_errors)
        # 难度缩放：宽松/标准/硬核的 initial_plan 人数单调
        var plans:Array=[]
        for en in [6,12,24]:
            var plan:Dictionary=Builder.initial_plan_for(self,{"enemies":en,"marksmen":2,"rush":3})
            plans.append(int(plan.enemies))
        check("difficulty_scaling_monotonic",plans[0]<=plans[1] and plans[1]<=plans[2],plans)
    var failures:=checks.filter(func(x):return not x.ok).size()
    var report:Dictionary={"scope":"classroom main-pipeline integration","engine":Engine.get_version_info().string,
        "checks":checks,"failures":failures}
    FileAccess.open("user://classroom-mission-runtime.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("[CLASSROOM-RT-COMPLETE] checks=",checks.size()," failures=",failures)
    if is_instance_valid(Effects.level_root):Effects.level_root=null
    AudioManager.stop_all()
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
