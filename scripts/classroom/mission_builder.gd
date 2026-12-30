extends RefCounted
## 放学后教学楼（campus）任务 builder。几何/布点契约见
## data/levels/classroom/classroom.mission.json 与 tools/build_classroom_data.py。
## 结构照 motel_ring/mission_builder.gd：全 static、fail closed。
const World=preload("res://scripts/classroom/classroom_world.gd")
const Nav=preload("res://scripts/world/level_sample_builder.gd")
const O=preload("res://scripts/world/objectives.gd")
const SPEC="res://data/levels/classroom/classroom.mission.json"
const DOORS="res://data/levels/classroom/classroom.doors.json"
const DefenseRuntime=preload("res://scripts/telemetry/defense_plan_runtime.gd")
static func read() -> Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func state(root:Node3D) -> Dictionary:
	return root.get_meta("classroom_mission") if root.has_meta("classroom_mission") else {}
static func point(root:Node3D,id:String) -> Vector3:
	var a:Array=state(root).spec.anchors[id]
	return Vector3(a[0],a[1],a[2])
static func get_player_entry_for(root:Node3D) -> Vector3:
	var s:Dictionary=state(root)
	return Vector3.ZERO if s.is_empty() else point(root,s.spec.entry)+Vector3.UP*.03
static func get_buddy_entry_for(root:Node3D) -> Vector3:
	var s:Dictionary=state(root)
	return Vector3.ZERO if s.is_empty() else point(root,s.spec.buddy)+Vector3.UP*.03
static func fit_error(root:Node3D,s:Dictionary,at:Vector3) -> String:
	var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1|4
	q.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.93)
	if not root.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():return "occupied"
	var map:=root.get_world_3d().navigation_map
	var snap:=NavigationServer3D.map_get_closest_point(map,at)
	if NavigationServer3D.map_get_closest_point_owner(map,at)!=s.nav_region.get_rid():return "wrong_nav_owner"
	if Vector2(at.x-snap.x,at.z-snap.z).length()>.05 or absf(at.y-snap.y)>0.25:return "off_nav"
	return ""
static func initialize(root:Node3D) -> Dictionary:
	var spec:=read()
	if spec.get("version")!=1:return {"ok":false,"error":"invalid_mission_version"}
	var nav:=NavigationRegion3D.new();nav.name="ClassroomNavigation"
	Nav.configure_navigation_region(nav) # BEFORE mesh assignment / map entry.
	var mesh:=NavigationMesh.new()
	# profile 与全图同源（cell/agent 覆盖真实胶囊）；cell 0.125→0.1：
	# 教学楼拼接碰撞体多，缝宽 0.05~0.15m，0.125 栅格采不到接缝的桥接 cell。
	mesh.cell_size=0.1;mesh.cell_height=0.1
	# ⚠️ 半径不要抬到 0.42 以上：实测 0.42 会把 0.86~0.9m 的门洞整条蚀掉，
	# B21 的门点直接掉出 navmesh（诊断 init=false: off_nav）。门宽是硬约束。
	mesh.agent_radius=0.375;mesh.agent_height=1.875
	mesh.agent_max_climb=0.25;mesh.agent_max_slope=40.0
	mesh.geometry_parsed_geometry_type=NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask=1
	mesh.geometry_source_geometry_mode=NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav.navigation_mesh=mesh
	root.add_child(nav)
	var map:=root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map,mesh.cell_size)
	NavigationServer3D.map_set_cell_height(map,mesh.cell_height)
	var world:ClassroomCampusWorld=World.new();world.name="ClassroomCampus";nav.add_child(world)
	Effects.level_root=world
	if not world.build():return {"ok":false,"error":"classroom_world_build_failed"}
	var s:Dictionary={"root":world,"nav_region":nav,"spec":spec,"doors":{},"slopes":[]}
	root.set_meta("classroom_mission",s)
	nav.set_meta("nav_region",nav)
	var baked:Dictionary=await Nav.bake(nav,40000)
	if not baked.ready:return {"ok":false,"error":baked}
	# 楼层拓扑：GLB 地图的楼梯坡面被 recast 判成碎片 nav（包络碰撞叠压 +
	# 窄缝净空边缘），段内可达但跨段断。NavigationLink3D 把每条坡面的两端
	# （低层地面 ↔ 平台/上层楼面，吸附到健康 nav 面上）直连成一条边：寻路
	# 走 link 拓扑，实体沿真实坡面物理爬升。link 必须在 bake 之后建——
	# 端点要用 map_get_closest_point 吸附到已烘焙的 nav 面。
	var links:=Node3D.new();links.name="StairLinks";world.add_child(links)
	for sl in world.slopes:
		var link:=NavigationLink3D.new()
		link.name="StairLink_%d"%links.get_child_count()
		var cx:float=(float(sl.x0)+float(sl.x1))/2.0
		# 粗端点向坡面外侧偏 0.35（落在低层地面/高层楼面的健康面上），
		# 再由 map 吸附到精确 nav 高度。
		var zdir:float=-1.0 if float(sl.hi_z)<float(sl.lo_z) else 1.0
		var low_raw:=Vector3(cx,float(sl.base)+0.05,float(sl.lo_z)-0.35*zdir)
		var high_raw:=Vector3(cx,float(sl.top)+0.05,float(sl.hi_z)+0.35*zdir)
		var nmap:=nav.get_navigation_map()
		var low:=NavigationServer3D.map_get_closest_point(nmap,low_raw)
		var high:=NavigationServer3D.map_get_closest_point(nmap,high_raw)
		if low.distance_to(high)<1.0:continue # 端点吸附到同一处 = 数据异常，跳过
		link.start_position=low
		link.end_position=high
		link.bidirectional=true
		links.add_child(link)
		s.slopes.append({"low":low,"high":high})
	# 孤岛缝合：recast 在共边平接/窄缝处会把 nav 切出碎片分量（塔南段每层
	# 一个岛），自动分量分析 + 按规则补 link 缝回主岛。
	var stitched:int=preload("res://scripts/classroom/nav_stitcher.gd").stitch(nav,world)
	# 门系统：40 樘（32 教室后门 + 8 塔门）。数据由 build_classroom_data.py
	# 生成（铰链/宽/朝向/开向/内外 AI 参考点），面板 layer 4 + ai_open_from。
	var doors_json:Variant=JSON.parse_string(FileAccess.get_file_as_string(DOORS))
	if doors_json is Dictionary and (doors_json as Dictionary).get("doors",[]) is Array:
		var doors_root:=Node3D.new();doors_root.name="ProductionDoors";world.add_child(doors_root)
		for row in (doors_json as Dictionary)["doors"]:
			var d:Dictionary=row
			var h:Array=d["hinge"]
			var door:Door=Door.create(doors_root,Vector3(h[0],h[1],h[2]),
				float(d["width"]),deg_to_rad(float(d["rot_y"])),
				float(d["open_sign"]),bool(d["locked"]),0.02,float(d["height"])-0.03)
			door.name=String(d["id"])
			door.set_meta("classroom_door",String(d["id"]))
			var ai:Array=d["ai_inner"]
			door.set_meta("ai_open_from",Vector3(ai[0],ai[1],ai[2]))
			s.doors[String(d["id"])]=door
	# link 的跨面连接在下一次 map 迭代才建立——这里强制推进。
	NavigationServer3D.map_force_update(nav.get_navigation_map())
	print("[CLASSROOM] stair links=",links.get_child_count(),
		" slopes_src=",world.slopes.size()," stitch_links=",stitched)
	var ids:Array=[spec.entry,spec.buddy,spec.exit,spec.hold,spec.charge]
	ids.append_array(spec.ingress);ids.append_array(spec.hostages)
	for row in spec.enemies:ids.append(row.anchor)
	for row in spec.evidence:ids.append(row.approach)
	for id in ids:
		if not spec.anchors.has(id):return {"ok":false,"error":"missing_anchor: "+str(id)}
		var problem:=fit_error(root,s,point(root,id))
		if not problem.is_empty():
			var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
			var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1
			q.transform=Transform3D(Basis.IDENTITY,point(root,id)+Vector3.UP*.93)
			var hits:=root.get_world_3d().direct_space_state.intersect_shape(q,4)
			var names:Array=[]
			for h in hits:names.append(String(h.collider.name))
			print("[CLASSROOM] fit_fail id=",id," problem=",problem," at=",point(root,id)," hits=",names)
			return {"ok":false,"error":problem+": "+str(id)}
	s["navigation"]=baked
	return {"ok":true}
static func make_enemy() -> Enemy:return Enemy.new()
static func reinforcement_fits(root:Node3D,at:Vector3) -> bool:
	return fit_error(root,state(root),at).is_empty()
static func initial_plan_for(root:Node3D,diff:Dictionary) -> Dictionary:
	var ops:Array=state(root).spec.operations
	var cfg:Dictionary=ops[clampi(GameState.op,0,ops.size()-1)]
	var out:=diff.duplicate(true)
	var mult:=float(cfg.initial_mult)
	var count:=mini(state(root).spec.enemies.size(),maxi(1,roundi(float(diff.get("enemies",12))*mult)))
	out.enemies=count
	out.marksmen=mini(count,maxi(0,roundi(float(diff.get("marksmen",2))*mult)))
	out.rush=mini(count-int(out.marksmen),maxi(0,roundi(float(diff.get("rush",3))*mult)))
	return out
static func spawn_enemies(root:Node3D,sd:int,plan:Dictionary={}) -> int:
	var spec:Dictionary=state(root).spec
	var tuned:=initial_plan_for(root,plan)
	var amount:=int(tuned.enemies)
	var rng:=RandomNumberGenerator.new();rng.seed=sd
	# Bot 学习 P1 布防接线：只动「选哪几行来刷」这一步——站位坐标、行为、
	# 巡逻路线全是 spec 原文，一个字不改。未生效时 order=原序（逐字回退）。
	var rt:=DefenseRuntime.new()
	rt.setup("classroom",GameState.defense_adaptation)
	var dkeys:Array=[];var dweights:Array=[]
	for row in spec.enemies:
		dkeys.append(String(row.anchor))
		var w:=rt.weight_for_id(String(row.anchor))
		if row.get("behavior")=="patrol":
			w*=rt.patrol_multiplier(String(row.get("route","")))
		dweights.append(w)
	var order:=rt.choose(dkeys,dweights,amount,rt.seed_mix(sd))
	var assignment:Array=[]
	for n in amount:
		var i:int=order[n]
		var row:Dictionary=spec.enemies[i]
		var e:=make_enemy()
		e.name="ClassroomSuspect_"+str(i)
		e.position=point(root,row.anchor)+Vector3.UP*.03
		e.kind=Enemy.Kind.MARKSMAN if n<int(tuned.marksmen) else (Enemy.Kind.RUSH if n<int(tuned.marksmen)+int(tuned.rush) else Enemy.Kind.RIFLE)
		e.behavior=row.behavior
		if row.get("behavior")=="patrol" and spec.has("patrols") and spec.patrols.has(row.get("route","")):
			e.patrol_points=[]
			for pid in spec.patrols[row.route]:e.patrol_points.append(point(root,pid))
		else:e.patrol_points=[e.position]
		e.squad_id=n%3
		e.home_yaw=rng.randf_range(-PI,PI);e.rotation.y=e.home_yaw
		root.add_child(e)
		if rt.active():
			assignment.append({"enemy":e.name,"station":String(row.anchor),
				"weight":dweights[i],"floor":rt.floor_for_id(String(row.anchor))})
	if rt.active():
		root.set_meta("defense_assignment",{"map":"classroom","assignments":assignment})
	return amount
static func spawn_hostages(root:Node3D,_sd:int) -> int:
	var spec:Dictionary=state(root).spec
	for id in spec.hostages:
		var h:=Hostage.new();h.position=point(root,id)+Vector3.UP*.03
		root.add_child(h)
	return spec.hostages.size()
static func spawn_evidence(root:Node3D,_sd:int) -> int:
	var spec:Dictionary=state(root).spec
	for row in spec.evidence:
		var ev:=Evidence.new();ev.setup(row.label,Vector3(row.position[0],row.position[1],row.position[2]));root.add_child(ev)
	return spec.evidence.size()
static func make_buddy() -> Buddy:return Buddy.new()
static func configure_scenario(row:Dictionary,root:Node3D) -> Dictionary:
	# 四玩法通用换皮：文案/规则按 op 分支，规则与点位全换（照 motel 模式）。
	var spec:Dictionary=state(root).spec
	var op:=clampi(int(row.op),0,mini(3,spec.operations.size()-1))
	var out:Dictionary=preload("res://scripts/world/scenarios.gd").lookup(0,op).duplicate(true)
	out.mission=root.get_meta("classroom_mission_index",row.get("mission",4))
	out.op=op;out.op_name=O.name_of(op)
	out.name="放学后教学楼 · "+out.op_name
	out.debrief={"win":"整栋楼肃清，人员全部带回。","lose":"行动失败，撤出教学楼。","hostage":"人质伤亡，行动失败。","detonated":"装置起爆，行动失败。"}
	out.beats={"cut_first":"人质已扶起，保持近距离护送；撤离圈在中庭南端。","evac_one":"一名人质安全撤离，继续寻找其余人质。","wave1":"走廊尽头有动静，增援到了。","half":"守点过半，离开圈子的时间不累计。","wavelast":"最后一批增援接近。","last30":"最后三十秒。","defused":"装置已拆除。","fuse60":"装置还有一分钟。","fuse30":"装置还有三十秒。"}
	var cfg:Dictionary=spec.operations[op]
	for key in ["par","hold_seconds","waves","fuse","defuse_hold"]:
		if cfg.has(key):out[key]=cfg[key]
	out.exfil={"center":point(root,spec.exit),"radius":2.2,"name":"中庭南端撤离圈"}
	out.hold={"center":point(root,spec.hold),"radius":2.2,"name":"A 翼一层走廊"}
	out.hold_name="A 翼一层走廊"
	out.charge={"center":point(root,spec.charge),"name":"B 翼二层走廊"}
	out.ingress=[]
	for id in spec.ingress:out.ingress.append(point(root,id))
	out.span_note="四层教学楼 · 32 间教室 · 两翼夹中庭 · 教室前后各一门"
	out.story=["两翼教室沿走廊排开，前后各一门；两端楼梯塔连通上下，课桌之间过不去。","辨认目标后再开火：人质可能在教室里。"]
	if op==O.SWEEP:
		out.villa_extraction=true
		out.brief_head="肃清整栋教学楼、扶起人质，返回中庭南端撤离圈"
		out.rule="制服全部嫌犯 + 扶起人质 + 中庭南端撤离"
	elif op==O.RESCUE:
		out.villa_extraction=true
		out.brief_head="解救两名人质并护送至中庭南端撤离圈"
		out.rule="人质全部安全撤离（不许伤亡）"
	elif op==O.HOLD:
		out.brief_head="守住 A 翼一层走廊，警戒增援"
		out.rule="守住指定区域到时间归零"
	elif op==O.RAID:
		out.brief_head="拆除 B 翼二层走廊装置；物证选收"
		out.rule="装置拆除（物证选收）"
	return out
