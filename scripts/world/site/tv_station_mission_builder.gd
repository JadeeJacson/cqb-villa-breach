extends RefCounted
## 深夜电视台（tv_station）任务 builder。几何/布点契约见
## data/levels/tv_station/tv_station.level.json（site 数据）与
## data/levels/tv_station/tv_station.mission.json（任务 spec，本图唯一事实）。
## 结构照 classroom/mission_builder.gd：全 static、fail closed。
## 与教学楼的差别只在世界装配：教学楼是 GLB + 自建导航区；本图的几何/门/摆件
## 由 site 装配器（site_level.gd）从数据现搭，导航走它的 bake_nav/wait_nav_ready，
## 连通契约由装配器内置的 NavigationLink3D 兑现（见 site_level.gd 文件头）。
const SiteLevel=preload("res://scripts/world/site/site_level.gd")
const O=preload("res://scripts/world/objectives.gd")
const SPEC="res://data/levels/tv_station/tv_station.mission.json"
const MAP_DIR="res://data/levels/tv_station"
const DefenseRuntime=preload("res://scripts/telemetry/defense_plan_runtime.gd")
static func read() -> Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func state(root:Node3D) -> Dictionary:
	return root.get_meta("tv_station_mission") if root.has_meta("tv_station_mission") else {}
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
## 环境（site 装配器只管几何，不管天光）：照 classroom_world 的结构自带一份——
## 傍晚蓝调天空 + 低角度冷色主光。室内真光源另由 make_interior_lights 按房间补：
## site 的灯具摆件只有自发光材质、本身不打光，没这一步室内只有环境光兜底。
static func make_environment() -> Node3D:
	var env_root:=Node3D.new();env_root.name="TvStationEnv"
	var we:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	var sky:=Sky.new()
	var mat:=ProceduralSkyMaterial.new()
	mat.sky_top_color=Color(0.10,0.16,0.30)
	mat.sky_horizon_color=Color(0.35,0.38,0.45)
	mat.ground_bottom_color=Color(0.05,0.05,0.07)
	mat.ground_horizon_color=Color(0.22,0.23,0.26)
	sky.sky_material=mat
	env.sky=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution=1.0
	env.ambient_light_energy=0.7
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled=true
	we.environment=env
	env_root.add_child(we)
	var sun:=DirectionalLight3D.new()
	sun.name="Moon"
	sun.light_energy=0.55
	sun.light_color=Color(0.72,0.80,1.0)
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=120.0
	sun.rotation_degrees=Vector3(-48.0,-35.0,0.0)
	env_root.add_child(sun)
	return env_root
## 室内真实照明：按房间补 OmniLight3D。位置取该房间灯具摆件（灯板/吊灯/笼灯/
## 柔光箱）的重心，没灯具的房间用房间中心；大房间（长边 >9m）沿长轴放两盏。
## 参数照 level_builder._omni 的房屋口径：无阴影、specular 0.3、归 villa_lights
## 组受 LightBudget 管理（默认不裁、全亮）。户外房间（街道/楼顶）不补。
const LIGHT_FIXTURES:=["ceiling_panel_light","studio_light_hanging","caged_lamp","softbox_light"]
static func make_interior_lights(level) -> int:
	var holder:=Node3D.new()
	holder.name="InteriorLights"
	var floors:Dictionary={}
	var order:Array=[]
	for f in level.level_data.get("floors",[]):
		floors[f.id]=float(f.elevation)
		order.append(f.id)
	var fixtures:Dictionary={}
	for p in level.props_data.get("props",[]):
		if LIGHT_FIXTURES.has(p.kind):
			if not fixtures.has(p.room):fixtures[p.room]=[]
			fixtures[p.room].append(Vector3(p.position[0],p.position[1],p.position[2]))
	var count:=0
	for r in level.level_data.get("rooms",[]):
		if bool(r.get("outdoor",false)):continue
		var b:Array=r.bounds
		var elev:=float(floors.get(r.floor,0.0))
		var fi:=order.find(r.floor)
		var ceil_y:=elev+3.4
		if fi>=0 and fi+1<order.size():ceil_y=float(floors[order[fi+1]])
		var cx:=(float(b[0])+float(b[1]))*0.5
		var cz:=(float(b[2])+float(b[3]))*0.5
		var pts:Array=fixtures.get(r.id,[])
		if not pts.is_empty():
			var sum:=Vector3.ZERO
			for v in pts:sum+=v
			var c:Vector3=sum/pts.size()
			cx=c.x;cz=c.z
		var w:=float(b[1])-float(b[0])
		var d:=float(b[3])-float(b[2])
		var spots:Array=[Vector3(cx,ceil_y-0.35,cz)]
		if w>9.0 and w>=d:
			spots=[Vector3(cx-w*0.22,ceil_y-0.35,cz),Vector3(cx+w*0.22,ceil_y-0.35,cz)]
		elif d>9.0:
			spots=[Vector3(cx,ceil_y-0.35,cz-d*0.22),Vector3(cx,ceil_y-0.35,cz+d*0.22)]
		for at in spots:
			var l:=OmniLight3D.new()
			l.name="room_light_"+str(r.id)
			l.light_color=Color(1.0,0.94,0.84)
			l.light_energy=1.15
			l.omni_range=clampf(maxf(w,d)*0.78,4.5,10.0)
			l.omni_attenuation=1.1
			l.shadow_enabled=false
			l.light_specular=0.3
			l.add_to_group("villa_lights")
			l.position=at
			holder.add_child(l)
			count+=1
	level.add_child(holder)
	return count
static func initialize(root:Node3D) -> Dictionary:
	var spec:=read()
	if spec.get("version")!=1:return {"ok":false,"error":"invalid_mission_version"}
	var level:=SiteLevel.new();level.name="TvStation"
	root.add_child(level)
	var summary:Dictionary=level.build(MAP_DIR)
	if not bool(summary.get("ok",false)):return {"ok":false,"error":"site_build_failed"}
	level.add_child(make_environment())
	var light_count:=make_interior_lights(level)
	Effects.level_root=level
	var s:Dictionary={"root":level,"level":level,"nav_region":level.nav_region,"spec":spec,"summary":summary,"interior_lights":light_count}
	root.set_meta("tv_station_mission",s)
	level.set_meta("nav_region",level.nav_region)
	level.bake_nav()
	var ready:bool=await level.wait_nav_ready()
	if not ready:return {"ok":false,"error":"navigation_not_ready"}
	# 链接的跨面连接在下一次 map 迭代才建立——这里强制推进（照教学楼口径）。
	NavigationServer3D.map_force_update(root.get_world_3d().navigation_map)
	var ids:Array=[spec.entry,spec.buddy,spec.exit,spec.hold,spec.charge]
	ids.append_array(spec.ingress);ids.append_array(spec.hostages)
	for row in spec.enemies:ids.append(row.anchor)
	for row in spec.evidence:ids.append(row.approach)
	for key in spec.get("patrols",{}):
		for pid in spec.patrols[key]:
			if not ids.has(pid):ids.append(pid)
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
			print("[TVSTATION] fit_fail id=",id," problem=",problem," at=",point(root,id)," hits=",names)
			return {"ok":false,"error":problem+": "+str(id)}
	s["navigation"]={"ready":true}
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
	# Bot 学习 P1 布防接线：只动「选哪几行来刷」（口径同 classroom builder）。
	var rt:=DefenseRuntime.new()
	rt.setup("tv_station",GameState.defense_adaptation)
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
		e.name="TvStationSuspect_"+str(i)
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
		root.set_meta("defense_assignment",{"map":"tv_station","assignments":assignment})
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
	# 四玩法通用换皮：文案/规则按 op 分支，规则与点位全换（照 classroom 模式）。
	var spec:Dictionary=state(root).spec
	var op:=clampi(int(row.op),0,mini(3,spec.operations.size()-1))
	var out:Dictionary=preload("res://scripts/world/scenarios.gd").lookup(0,op).duplicate(true)
	out.mission=root.get_meta("tv_station_mission_index",row.get("mission",5))
	out.op=op;out.op_name=O.name_of(op)
	out.name="深夜电视台 · "+out.op_name
	out.debrief={"win":"整栋台肃清，人员全部带回。","lose":"行动失败，撤出电视台。","hostage":"人质伤亡，行动失败。","detonated":"装置起爆，行动失败。"}
	out.beats={"cut_first":"人质已扶起，保持近距离护送；撤离圈在门前街道。","evac_one":"一名人质安全撤离，继续寻找其余人质。","wave1":"正门方向有动静，增援到了。","half":"守点过半，离开圈子的时间不累计。","wavelast":"最后一批增援接近。","last30":"最后三十秒。","defused":"装置已拆除。","fuse60":"装置还有一分钟。","fuse30":"装置还有三十秒。"}
	var cfg:Dictionary=spec.operations[op]
	for key in ["par","hold_seconds","waves","fuse","defuse_hold"]:
		if cfg.has(key):out[key]=cfg[key]
	out.exfil={"center":point(root,spec.exit),"radius":2.2,"name":"门前街道撤离圈"}
	out.hold={"center":point(root,spec.hold),"radius":2.2,"name":"新闻演播厅"}
	out.hold_name="新闻演播厅"
	out.charge={"center":point(root,spec.charge),"name":"机房 · 总控服务器"}
	out.ingress=[]
	for id in spec.ingress:out.ingress.append(point(root,id))
	out.span_note="四层电视台 · 大堂/演播厅/导播间/机房 · 楼顶天线区"
	out.story=["嫌犯占了整栋台：演播厅、导播间和机房都有人，楼梯间在西端，上下只有这一条道。","辨认目标后再开火：人质可能在演播厅或机房里。"]
	if op==O.SWEEP:
		out.villa_extraction=true
		out.brief_head="肃清整栋电视台、扶起人质，返回门前街道撤离圈"
		out.rule="制服全部嫌犯 + 扶起人质 + 街道撤离"
	elif op==O.RESCUE:
		out.villa_extraction=true
		out.brief_head="解救两名人质并护送至门前街道撤离圈"
		out.rule="人质全部安全撤离（不许伤亡）"
	elif op==O.HOLD:
		out.brief_head="守住新闻演播厅，警戒增援"
		out.rule="守住指定区域到时间归零"
	elif op==O.RAID:
		out.brief_head="拆除机房装置；物证选收"
		out.rule="装置拆除（物证选收）"
	return out
