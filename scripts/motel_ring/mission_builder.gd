extends RefCounted
## Opt-in full-map production-actor adapter. Fail closed before spawning.
const World=preload("res://scripts/motel_ring/world.gd")
const D=preload("res://scripts/world/level_definition.gd")
const Nav=preload("res://scripts/world/level_sample_builder.gd")
const O=preload("res://scripts/world/objectives.gd")
const SPEC="res://data/levels/motel_ring/motel.mission.json"
const DefenseRuntime=preload("res://scripts/telemetry/defense_plan_runtime.gd")
static func read() -> Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func state(root:Node3D) -> Dictionary:
	return root.get_meta("motel_mission") if root.has_meta("motel_mission") else {}
static func point(root:Node3D,id:String) -> Vector3:return D.vec3(state(root).spec.anchors[id])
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
	if Vector2(at.x-snap.x,at.z-snap.z).length()>.05 or absf(at.y-snap.y)>float(s.definition.data.profile.max_climb):return "off_nav"
	return ""
static func initialize(root:Node3D) -> Dictionary:
	var parsed:Dictionary=D.read("res://data/levels/motel_ring/motel.level.json")
	if not parsed.ok:return {"ok":false,"error":parsed.errors}
	var spec:=read()
	if spec.get("version")!=1:return {"ok":false,"error":"invalid_mission_version"}
	var nav:=NavigationRegion3D.new();nav.name="MotelNavigation"
	Nav.configure_navigation_region(nav) # BEFORE mesh assignment / map entry.
	var mesh:=NavigationMesh.new()
	var profile:Dictionary=parsed.definition.data.profile
	mesh.cell_size=profile.cell_size;mesh.cell_height=profile.cell_height
	mesh.agent_radius=profile.nav_radius;mesh.agent_height=profile.nav_height
	mesh.agent_max_climb=profile.max_climb;mesh.agent_max_slope=profile.max_slope
	mesh.geometry_parsed_geometry_type=NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask=1
	mesh.geometry_source_geometry_mode=NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav.navigation_mesh=mesh
	root.add_child(nav)
	var map:=root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map,mesh.cell_size)
	NavigationServer3D.map_set_cell_height(map,mesh.cell_height)
	var world:=World.new();world.name="FurnishedMotel";nav.add_child(world)
	Effects.level_root=world
	if world.build_counts.get("props",{}).get("failed",1)!=0:return {"ok":false,"error":"furnishing_failed"}
	var s:Dictionary={"root":world,"nav_region":nav,"definition":parsed.definition,"spec":spec,"doors":{}}
	root.set_meta("motel_mission",s)
	var doors:=Node3D.new();doors.name="ProductionDoors";world.add_child(doors)
	for row in world.geo.doors:
		var along:=Vector3(row.along,0,0) if row.axis=="z" else Vector3(0,0,row.along)
		var normal:=Vector3(0,0,row.swing_side) if row.axis=="z" else Vector3(row.swing_side,0,0)
		var hinge:=D.vec3(row.hinge)+along*.02+normal*.125
		var door:=Door.create(doors,hinge,row.width-.04,atan2(-along.z,along.x),signf(along.cross(normal).y),false,.02,row.height-.03)
		door.name=row.id
		door.set_meta("motel_portal",row.id)
		var portal:Dictionary=parsed.definition.portals[row.id]
		door.set_meta("ai_open_from",D.vec3(portal.end if portal["from"]==row.swing_into else portal.start))
		s.doors[row.id]=door
	nav.set_meta("nav_region",nav)
	var baked:Dictionary=await Nav.bake(nav,20000)
	if not baked.ready:return {"ok":false,"error":baked}
	var ids:Array=[spec.entry,spec.buddy,spec.exit,spec.hold,spec.charge]
	ids.append_array(spec.ingress);ids.append_array(spec.hostages)
	for row in spec.enemies:ids.append(row.anchor)
	for row in spec.evidence:ids.append(row.approach)
	for id in ids:
		if not spec.anchors.has(id):return {"ok":false,"error":"missing_anchor: "+str(id)}
		var problem:=fit_error(root,s,point(root,id))
		if not problem.is_empty():return {"ok":false,"error":problem+": "+str(id)}
	var traffic:=preload("res://scripts/world/villa_door_traffic.gd").new()
	traffic.name="MotelDoorTraffic";world.add_child(traffic)
	s["navigation"]=baked
	return {"ok":true}
static func make_enemy() -> Enemy:return preload("res://scripts/motel_ring/mission_enemy.gd").new()
static func reinforcement_fits(root:Node3D,at:Vector3) -> bool:
	return fit_error(root,state(root),at).is_empty()
static func initial_plan_for(root:Node3D,diff:Dictionary) -> Dictionary:
	var operation:=clampi(int(root.get_meta("motel_operation",0)),0,3)
	var cfg:Dictionary=state(root).spec.operations[operation]
	var out:=diff.duplicate(true)
	var mult:=float(cfg.initial_mult)
	var count:=mini(state(root).spec.enemies.size(),maxi(1,roundi(float(diff.get("enemies",12))*mult)))
	out.enemies=count
	out.marksmen=mini(count,maxi(0,roundi(float(diff.get("marksmen",2))*mult)))
	out.rush=mini(count-int(out.marksmen),maxi(0,roundi(float(diff.get("rush",3))*mult)))
	return out
static func spawn_enemies(root:Node3D,sd:int,plan:Dictionary={}) -> int:
	var spec:Dictionary=state(root).spec
	# main has the legacy map's plan; obtain all role counts from one new-map plan.
	# Small explicit fixture plans still work without changing the difficulty config.
	var tuned:=initial_plan_for(root,plan)
	var amount:=int(tuned.enemies)
	var rng:=RandomNumberGenerator.new();rng.seed=sd
	# Bot 学习 P1 布防接线：只动「选哪几行来刷」（口径同 classroom builder）。
	var rt:=DefenseRuntime.new()
	rt.setup("motel",GameState.defense_adaptation)
	var dkeys:Array=[];var dweights:Array=[]
	for row in spec.enemies:
		dkeys.append(String(row.anchor))
		dweights.append(rt.weight_for_id(String(row.anchor)))
	var order:=rt.choose(dkeys,dweights,amount,rt.seed_mix(sd))
	var assignment:Array=[]
	for n in amount:
		var i:int=order[n]
		var row:Dictionary=spec.enemies[i]
		# Existing production subclass only adds furnished-world path/door handling.
		var e:=make_enemy()
		e.name="MotelSuspect_"+str(i)
		e.position=point(root,row.anchor)+Vector3.UP*.03
		e.kind=Enemy.Kind.MARKSMAN if n<int(tuned.marksmen) else (Enemy.Kind.RUSH if n<int(tuned.marksmen)+int(tuned.rush) else Enemy.Kind.RIFLE)
		e.behavior=row.behavior;e.patrol_points=[e.position];e.squad_id=n%3
		e.home_yaw=rng.randf_range(-PI,PI);e.rotation.y=e.home_yaw
		root.add_child(e)
		if rt.active():
			assignment.append({"enemy":e.name,"station":String(row.anchor),
				"weight":dweights[i],"floor":rt.floor_for_id(String(row.anchor))})
	if rt.active():
		root.set_meta("defense_assignment",{"map":"motel","assignments":assignment})
	return amount
static func make_hostage() -> Hostage:return preload("res://scripts/motel_ring/mission_hostage.gd").new()
static func spawn_hostages(root:Node3D,_sd:int) -> int:
	var spec:Dictionary=state(root).spec
	var hostages:Array=[]
	for id in spec.hostages:
		var h:=make_hostage();h.position=point(root,id)+Vector3.UP*.03;hostages.append(h)
	# 噩梦档：门后站立人盾 + 看守（与别墅同一条 helper/门控）；其余档原地跪绑
	if bool(GameState.diff_cfg().get("vigilant", false)):
		preload("res://scripts/ai/hostage_guards.gd").arrange(root,hostages,
			func()->Node:return preload("res://scripts/ai/shield_guard.gd").new())
	for h in hostages:
		root.add_child(h)
	return spec.hostages.size()
static func spawn_evidence(root:Node3D,_sd:int) -> int:
	var spec:Dictionary=state(root).spec
	for row in spec.evidence:
		var ev:=Evidence.new();ev.setup(row.label,D.vec3(row.position));root.add_child(ev)
	return spec.evidence.size()
static func make_buddy() -> Buddy:return preload("res://scripts/motel_ring/mission_buddy.gd").new()
static func configure_scenario(row:Dictionary,root:Node3D) -> Dictionary:
	var operation:=clampi(int(root.get_meta("motel_operation",row.op)),0,3)
	# The legacy motel intentionally has only SWEEP. Choose an existing ruleset
	# before replacing every location/text; do not let lookup silently clamp the dev op.
	var out:Dictionary=preload("res://scripts/world/scenarios.gd").lookup(0,operation).duplicate(true)
	out.mission=2;out.op=operation;out.op_name=O.name_of(operation)
	out.name="夜栖旅馆 · "+out.op_name
	out.debrief={"win":"行动结束。此重制试运行不计入生涯或排行榜。","lose":"行动失败。此重制试运行不计入生涯或排行榜。","hostage":"旅客伤亡，行动失败。","detonated":"装置起爆，行动失败。"}
	out.beats={}
	var spec:Dictionary=state(root).spec
	var cfg:Dictionary=spec.operations[operation]
	for key in ["par","hold_seconds","waves","fuse","defuse_hold"]:
		if cfg.has(key):out[key]=cfg[key]
	out.exfil={"center":point(root,spec.exit),"radius":1.8,"name":"前场撤离点"}
	out.hold={"center":point(root,spec.hold),"radius":2.2,"name":"前台办公室"}
	out.hold_name="前台办公室"
	out.charge={"center":point(root,spec.charge),"name":"二层东侧客房"}
	out.ingress=[]
	for id in spec.ingress:out.ingress.append(point(root,id))
	out.span_note="双环围合旅馆 · 1F / 2F · 双楼梯"
	out.story=["内环连接客房，公共节点通向外廊；两处楼梯连接上下层。","园墙、风屏与遮棚可阻断视线，但旅客可能仍在客房内；辨认目标后再开火。"]
	out.beats={"cut_first":"旅客已扶起，保持八米内护送；撤离点在南侧前场。","evac_one":"一名旅客安全撤离，继续寻找另一名。","wave1":"外廊发现增援，注意公共区的侧门。","half":"守点过半，离开办公室圈不会累计时间。","wavelast":"末批增援接近，守住办公室。","last30":"守点最后三十秒。","defused":"装置已拆除。","fuse60":"装置还剩一分钟。","fuse30":"装置还剩三十秒。"}
	if int(out.op)==O.SWEEP:
		out.villa_extraction=true # Existing director flag; no new save/mission ID.
		out.brief_head="肃清两层旅馆、扶起旅客，返回前场撤离圈"
		out.rule="制服全部嫌犯 + 扶起旅客 + 前场撤离"
	elif int(out.op)==O.RESCUE:out.brief_head="解救两名旅客并护送到前场撤离圈"
	elif int(out.op)==O.HOLD:out.brief_head="守住前台办公室，警戒外廊增援"
	elif int(out.op)==O.RAID:out.brief_head="拆除二层东侧客房装置；物证选收"
	return out
