extends Node3D
## 一次性诊断：商场导航连通性（level_ready 流程复核用）。
## 跑法：godot --headless --path . res://tests/probe_nav_diag.tscn
const Missions = preload("res://scripts/world/missions.gd")

func _ready() -> void:
	GameState.mission = 3
	GameState.difficulty = 1
	GameState.level_variant = 0
	GameState.op = 0
	GameState.pending_seed = 20261012
	GameState.suppressor = false
	var host := Node3D.new()
	host.name = "Level3"
	add_child(host)
	var map: GDScript = Missions.builder(3)
	map.build(host)
	await get_tree().physics_frame
	await get_tree().physics_frame
	map.bake_nav(host)
	var nav_region := host.get_meta("nav_region") as NavigationRegion3D
	# 新建的 Region 第一次烘焙：直接 await 信号是安全的（信号此时必然未发）。
	# 之前写的 `while not nav_region.bake_finished` 是**永假循环**——bake_finished 是
	# 信号对象，`not 信号` 恒为 false，循环体一次都不跑，读到的是半成品网（实测
	# polygons=0 还以为烘焙竞态；教训：信号不能用布尔判断，要么 await 要么轮询多边形数）。
	await nav_region.bake_finished
	print("[DIAG] bake finished, polygons = %d" % nav_region.navigation_mesh.get_polygon_count())
	for i in 30:
		await get_tree().physics_frame
	var map_rid := host.get_world_3d().navigation_map
	const MallRef = preload("res://scripts/world/mall_builder.gd")
	var entry: Vector3 = MallRef.get_player_entry()
	print("[DIAG] entry = %s" % entry)
	var targets := {
		"1F 环廊中": Vector3(0.0, 0.1, -12.0),
		"1F 月台": Vector3(-15.0, 0.1, 20.0),
		"2F 环廊": Vector3(0.0, 4.3, -12.0),
		"2F 铺面内": Vector3(-20.0, 4.3, -19.0),
		"3F 环廊": Vector3(-5.0, 8.5, -8.0),
		"3F 会议室": Vector3(-17.0, 8.5, -18.0),
		"B1 车道": Vector3(0.0, -3.1, 10.0),
		"B1 管理室": Vector3(-8.0, -3.1, -21.5),
		"坡道中段": Vector3(22.0, -1.6, 20.0),
		"月台物证": Vector3(-13.5, 0.95, 21.5),
		"街面坡道口": Vector3(22.0, 0.15, 25.5),
		"主楼梯中段": Vector3(-11.5, 2.1, -12.6),
	}
	for k in targets:
		var t: Vector3 = targets[k]
		var p := NavigationServer3D.map_get_path(map_rid, entry, t, false)
		var info := "路径 %d 点" % p.size()
		if p.size() >= 2:
			var last: Vector3 = p[p.size() - 1]
			info += " 末点(%.1f,%.1f,%.1f) 差%.2fm" % [last.x, last.y, last.z, last.distance_to(t)]
		print("[DIAG] %-12s -> %s" % [k, info])
	get_tree().quit(0)
