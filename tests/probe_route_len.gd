extends Node3D
## probe_route_len： missions.gd par 口径的步行路程测量。
## 同一把尺子：出生点 → 每个嫌犯/人质/物证的导航路程合计、只算水平位移。
## 跑法：godot --headless --path . res://tests/probe_route_len.tscn
const Missions = preload("res://scripts/world/missions.gd")
const Mall = preload("res://scripts/world/mall_builder.gd")

func _ready() -> void:
	GameState.mission = 3          # 商场（对调后的终章位）
	GameState.difficulty = 1
	GameState.pending_seed = 20261009
	var host := Node3D.new()
	host.name = "Level3"
	add_child(host)
	var map: GDScript = Missions.builder(3)
	map.build(host)
	await get_tree().physics_frame
	await get_tree().physics_frame
	map.bake_nav(host)
	for i in 260:
		await get_tree().physics_frame
	# 刷怪与物证：与 main.gd 同一入口（build() 本身不摆人）
	# 静态函数必须走类引用调（GDScript 实例变量上调 static 会报 Nonexistent function）
	var plan: Dictionary = Mall.mall_plan({"enemies": GameState.DIFF_PLAN[GameState.difficulty]})
	Mall.spawn_enemies(host, GameState.pending_seed, plan)
	Mall.spawn_hostages(host, GameState.pending_seed)
	Mall.spawn_evidence(host, GameState.pending_seed)
	await get_tree().physics_frame
	var entry: Vector3 = map.get("PLAYER_ENTRY") as Vector3
	var nm := host.get_world_3d().navigation_map
	var total := 0.0
	var worst := 0.0
	var count := 0
	for grp in ["enemies", "hostages", "evidence"]:
		for n in get_tree().get_nodes_in_group(grp):
			var t := (n as Node3D).global_position
			var p := NavigationServer3D.map_get_path(nm, entry, t, false)
			if p.size() < 2:
				print("[ROUTE] %s %s 走不到！" % [grp, t])
				continue
			var d := 0.0
			for i in p.size() - 1:
				var a := p[i] as Vector3
				var bb := p[i + 1] as Vector3
				d += Vector2(bb.x - a.x, bb.z - a.z).length()
			total += d
			worst = maxf(worst, d)
			count += 1
	print("[ROUTE] 商场（对调后 3 号位）：目标 %d 个 ｜ 合计 %.1f m ｜ 最远一格 %.1f m" % [count, total, worst])
	print("[ROUTE] 别墅分母 388.2 m → 比例 %.3f → par ≈ 170/230/300 × %.2f" % [total / 388.2, total / 388.2])
	get_tree().quit(0)
