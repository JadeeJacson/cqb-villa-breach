extends Node
## Bot 学习 P1 · 导航连通性探针（测试基建，一次性诊断工具）。
##
## 经正式入口装配指定地图，等就绪后对每个敌人打印：
##   默认世界地图 vs 场景 nav 区域地图的 RID 是否相同；
##   驱动现行口径（原始坐标 map_get_path）的路径点数；
##   route_report 口径（先 map_get_closest_point 吸附两端）的路径点数；
##   两端到默认地图最近点的距离（判断敌人是否在该地图网格上）。
## 用法：CQB_BATCH_MISSION=<id> CQB_BATCH_SEED=<n> 跑本场景。

var frames := 0


func _ready() -> void:
	_run()


func tick() -> void:
	await get_tree().physics_frame
	frames += 1


func _run() -> void:
	var mission := int(OS.get_environment("CQB_BATCH_MISSION")) \
		if OS.get_environment("CQB_BATCH_MISSION") != "" else 3
	var seed_base := int(OS.get_environment("CQB_BATCH_SEED")) \
		if OS.get_environment("CQB_BATCH_SEED") != "" else 20264200
	GameState.mission = mission
	GameState.op = 0
	GameState.difficulty = 0
	GameState.with_buddy = true
	GameState.daily_mode = false
	GameState.auto_start = true
	GameState.pending_seed = seed_base
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	var scene: Node = null
	var waited := 0
	while waited < 18000:
		waited += 1
		var n := get_tree().current_scene
		if n != null and n.get("player") != null:
			var ready: bool = n.get("level_ready") == true or n.get("started") == true \
				or n.get("build_finished") == true
			if ready:
				scene = n
				break
		await tick()
	if scene == null:
		print("[PROBE] scene not ready")
		get_tree().quit(1)
		return
	# 等敌人生成稳定
	for i in 30:
		await tick()
	var actor := scene.get("player") as Node3D
	var world_map: RID = actor.get_world_3d().navigation_map
	print("[PROBE] world default map: ", world_map)
	var nav_node = scene.get("nav")
	if nav_node != null and nav_node.has_method("get_navigation_map"):
		print("[PROBE] scene nav region map: ", nav_node.get_navigation_map(),
			" same_as_world=", nav_node.get_navigation_map() == world_map)
	else:
		print("[PROBE] scene has no nav region handle")
	var origin: Vector3 = actor.global_position
	print("[PROBE] player at ", origin,
		" closest_on_world_map=", NavigationServer3D.map_get_closest_point(world_map, origin))
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null:
			continue
		var target: Vector3 = e.global_position
		var raw := NavigationServer3D.map_get_path(world_map, origin, target, true)
		var sa := NavigationServer3D.map_get_closest_point(world_map, origin)
		var sb := NavigationServer3D.map_get_closest_point(world_map, target)
		var snapped := NavigationServer3D.map_get_path(world_map, sa, sb, true)
		print("[PROBE] enemy ", e.name, " at ", target,
			" raw_path=", raw.size(), " snapped_path=", snapped.size(),
			" end_snap_dist=", sb.distance_to(target))
	get_tree().quit(0)
