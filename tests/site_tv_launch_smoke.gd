extends Node3D
## 电视台开局冒烟：注册行 + 装配/导航烘焙 + 全锚点可达/fit + 四玩法可配。
## 与 classroom/mission_smoke.gd 同形态（场景测试保 autoload 真实接线）。
## 跑法：Godot_console --headless --path . res://tests/site_tv_launch_smoke.tscn
const Builder=preload("res://scripts/world/site/tv_station_mission_builder.gd")
const Missions=preload("res://scripts/world/missions.gd")
const Scenarios=preload("res://scripts/world/scenarios.gd")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null) -> void:
	checks.append({"name":label,"ok":ok,"details":details})
	print("[TVSTATION] ",label,": ",ok," ",details)
func _ready() -> void:
	seed(20261103)
	var t0:=Time.get_ticks_msec()
	var initialized:Dictionary=await Builder.initialize(self)
	check("site_initialized",initialized.ok,initialized if not initialized.ok else {"ms":Time.get_ticks_msec()-t0})
	if initialized.ok:
		var s:Dictionary=Builder.state(self)
		var sum:Dictionary=s.summary
		check("build_summary_counts",int(sum.floors)==4 and int(sum.rooms)==31 and int(sum.props)==584 and int(sum.props_failed)==0 and int(sum.doors)==23 and int(s.get("interior_lights",0))>=24,{"summary":sum,"interior_lights":s.get("interior_lights",0)})
		var navmap:=get_world_3d().navigation_map
		var probe_path:PackedVector3Array=s.level.nav_path(Builder.point(self,s.spec.entry),Builder.point(self,s.spec.charge))
		check("owned_navigation_ready",bool(s.navigation.ready) and probe_path.size()>=2,{"ready":s.navigation.ready,"path_points":probe_path.size()})
		Builder.spawn_enemies(self,20261103,{"enemies":12,"marksmen":2,"rush":3})
		Builder.spawn_hostages(self,20261103)
		Builder.spawn_evidence(self,20261103)
		check("enemy_count",get_tree().get_nodes_in_group("enemies").size()==12,get_tree().get_nodes_in_group("enemies").size())
		check("hostage_count",get_tree().get_nodes_in_group("hostages").size()==2,get_tree().get_nodes_in_group("hostages").size())
		check("evidence_count",get_tree().get_nodes_in_group("evidence").size()==3,get_tree().get_nodes_in_group("evidence").size())
		var player:=Player.new();player.position=Builder.get_player_entry_for(self);add_child(player)
		player.set_physics_process(false)
		for i in 4:await get_tree().physics_frame
		# 全锚点可达：从出生点 map_get_path，终点水平误差 ≤5cm（照 classroom_smoke 口径）
		var route_errors:Array=[]
		var origin:=Builder.point(self,s.spec.entry)
		for id in s.spec.anchors:
			var at:=Builder.point(self,id)
			var path:=NavigationServer3D.map_get_path(navmap,origin,at,true)
			if path.is_empty() or Vector2(path[-1].x-at.x,path[-1].z-at.z).length()>.05:
				route_errors.append({"id":id,"at":at,"last":Vector3.INF if path.is_empty() else path[-1]})
		check("all_anchors_reachable_5cm",route_errors.is_empty(),route_errors)
		var fit_errors:Array=[]
		for id in s.spec.anchors:
			var problem:=Builder.fit_error(self,s,Builder.point(self,id))
			if not problem.is_empty():
				fit_errors.append({"id":id,"error":problem,"point":Builder.point(self,id)})
		check("all_anchor_capsules_fit",fit_errors.is_empty(),fit_errors)
		# 解救成立性：每个人质点自己走到撤离点（增援/守点方向在 initialize 的 fit 已验点位）
		var evac_errors:Array=[]
		var exit_at:=Builder.point(self,s.spec.exit)
		for id in s.spec.hostages:
			var hp:PackedVector3Array=s.level.nav_path(Builder.point(self,id),exit_at)
			if not SiteLevel.reaches(hp,exit_at):
				evac_errors.append(id)
		check("hostages_reach_exit",evac_errors.is_empty(),evac_errors)
		# 四玩法 configure_scenario 冒烟（op=0..3 都能出表，点位与 spec 一致）
		var sc_errors:Array=[]
		for op in 4:
			var row:Dictionary=Builder.configure_scenario({"op":op,"mission":5},self)
			if row.is_empty() or String(row.get("name",""))=="" or row.get("par",[]).is_empty() or int(row.get("op",-1))!=op:
				sc_errors.append(op)
			elif op==2 and (row.hold.center as Vector3).distance_to(Builder.point(self,s.spec.hold))>0.01:
				sc_errors.append("hold_center")
			elif op==3 and (row.charge.center as Vector3).distance_to(Builder.point(self,s.spec.charge))>0.01:
				sc_errors.append("charge_center")
		check("configure_scenario_4ops",sc_errors.is_empty(),sc_errors)
		# 注册行：id 5 = tv_station，菜单四玩法，builder 指向本 builder
		var reg_ok:=Missions.count()==6 and Missions.map_key(5)=="tv_station" \
			and Scenarios.menu_ops(5)==[0,1,2,3] and Missions.builder(5)==Builder
		check("registry_row",reg_ok,{"count":Missions.count(),"key":Missions.map_key(5)})
	var failures:=checks.filter(func(x):return not x.ok).size()
	var report:Dictionary={"scope":"tv_station launch smoke","engine":Engine.get_version_info().string,"checks":checks,"failures":failures}
	FileAccess.open("user://tv-station-launch-smoke.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("[TVSTATION-COMPLETE] checks=",checks.size()," failures=",failures)
	if is_instance_valid(Effects.level_root):Effects.level_root=null
	for child in get_children():child.queue_free()
	for i in 3:await get_tree().process_frame
	get_tree().quit(0 if failures==0 else 1)
