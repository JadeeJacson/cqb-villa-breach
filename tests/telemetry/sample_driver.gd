extends Node3D
## Bot 学习 P0 样本生成驱动（测试侧工具，不是玩法代码）。
##
## 为什么不用 villa_round2 的 play_full_mission 操作员：它在当前沙箱
## （headless + fixed-fps）会卡在 service_front 门的推门物理上，且基线
## 8b630305 同种子同失败（与遥测改动无关，见 P0 施工报告）；而正式任务的
## 敌人全部是 hold 据守型，诱敌路线也走不通。本驱动改用仓库已有的
## autonomous-AI 跑法（verify_autonomous_ai 同款地基）：
## - B.initialize 建正式带家具别墅（生产构建器、生产导航）；
## - B.spawn_enemies 生产刷怪，玩家与搭档在客厅一带迎战；
## - 敌人行为按轮次指定（rush 主动进攻 / hold 原地据守——后者由搭档与
##   玩家在其巡逻锚点附近接敌，敌人感知到枪声/目击后按生产 AI 交战）；
## - 玩家由驱动瞄准+扣扳机（朝向与 Input 都是玩家本人的生产入口），
##   不改任何人的位置（除开局落位）、血量与事件；
## - 记录器用它的公开接口手动开局/收局（main 里的接线已由 play 路线
##   的部分样本另行证明，见施工报告）。
## 样本构成与局限如实写进 P0 施工报告：这是「据点迎战式 Bot 对抗」
## 样本，不是人类玩家清图路线样本。
##
## 用法：CQB_TELEMETRY_DIR=<输出目录> godot --headless --fixed-fps 60 \
##   --path . res://tests/telemetry/sample_driver.tscn

const B = preload("res://scripts/world/villa_mission_builder.gd")
const Recorder = preload("res://scripts/telemetry/telemetry_recorder.gd")

var frames := 0


func _ready() -> void:
	_run.call_deferred()


func _look(actor: Player, at: Vector3) -> void:
	var d := at - actor.eye_position()
	actor._yaw = atan2(-d.x, -d.z) - actor._recoil_yaw
	actor._pitch = atan2(d.y, Vector2(d.x, d.z).length()) - actor._recoil_pitch


func _visible_enemy(actor: Player, max_dist: float) -> Enemy:
	var best: Enemy = null
	var near := max_dist
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.can_be_engaged():
			continue
		var d := actor.global_position.distance_to(enemy.global_position)
		if d > near:
			continue
		var q := PhysicsRayQueryParameters3D.create(actor.eye_position(),
			enemy.global_position + Vector3.UP * 1.2, 1 | 4 | 8 | 64)
		q.exclude = [actor.get_rid()]
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.collider == enemy:
			best = enemy
			near = d
	return best


func _meta_rooms_covers() -> Dictionary:
	var rooms: Array = []
	var covers: Array = []
	if has_meta("villa_mission"):
		var s: Dictionary = get_meta("villa_mission")
		var def = s.get("definition")
		if def != null:
			for rid in def.rooms:
				var r: Dictionary = def.rooms[rid]
				var fe := 0.0
				if def.floors.has(r.get("floor")):
					fe = float(def.floors[r.get("floor")].get("elevation", 0.0))
				rooms.append({"id": String(rid), "floor_elev": fe, "bounds": r.get("bounds", [])})
			for aid in def.anchors:
				var a: Dictionary = def.anchors[aid]
				if String(a.get("role", "")) == "cover":
					covers.append({"id": String(aid), "pos": a.get("position", [])})
	for cp in get_tree().get_nodes_in_group("cover_points"):
		var n := cp as Node3D
		if n != null:
			covers.append({"id": "cp_%d" % n.get_instance_id(),
				"pos": [n.global_position.x, n.global_position.y, n.global_position.z]})
	return {"rooms": rooms, "cover_points": covers}


func _play_round(cfg: Dictionary, out_dir: String) -> bool:
	var player := Player.new()
	player.position = B.point(self, "probe.living") + Vector3.UP * 0.03
	add_child(player)
	var buddy: Buddy = B.make_buddy()
	buddy.position = B.point(self, String(get_meta("villa_mission_spec").buddy)) + Vector3.UP * 0.03
	add_child(buddy)
	buddy._player = player
	var rec: Node = Recorder.new()
	add_child(rec)
	var meta := _meta_rooms_covers()
	meta["map_id"] = "villa"
	meta["map_index"] = 0
	meta["mode"] = "sample_arena_" + String(cfg["behavior"])
	meta["seed"] = int(cfg["seed"])
	meta["difficulty"] = 0
	meta["output_path"] = out_dir.path_join("sample_seed%d.jsonl" % int(cfg["seed"]))
	rec.begin_round(meta)
	rec.bind_player(player)
	var spawned: int = B.spawn_enemies(self, int(cfg["seed"]), {"enemies": int(cfg["enemies"])})
	var foes: Array = []
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is Enemy:
			foes.append(node)
			(node as Enemy).behavior = String(cfg["behavior"])
	for i in 5:
		await get_tree().physics_frame
	for e in foes:
		(e as Enemy).alertness = 100.0
		(e as Enemy)._enter_alert(player.global_position)
	print("[TELEMETRY-SAMPLE] round seed=", cfg["seed"], " behavior=", cfg["behavior"],
		" spawned=", spawned)
	var deadline := frames + 15000
	var resolved := false
	while frames < deadline:
		var pending := false
		for e in foes:
			var en := e as Enemy
			if is_instance_valid(en) and not en.is_dead \
					and en.state != Enemy.State.SURRENDER \
					and en.state != Enemy.State.ARRESTED:
				pending = true
		if not pending:
			resolved = true
			break
		if player.is_dead:
			break
		var target := _visible_enemy(player, 34.0)
		if target != null:
			_look(player, target.global_position + Vector3.UP * 1.15)
			if frames % 120 == 0:
				var ev := InputEventAction.new()
				ev.action = "reload"
				ev.pressed = true
				player._unhandled_input(ev)
			if frames % 14 < 7:
				Input.action_press("fire")
			else:
				Input.action_release("fire")
		else:
			Input.action_release("fire")
		await get_tree().physics_frame
		frames += 1
	Input.action_release("fire")
	var dead := 0
	for e in foes:
		if is_instance_valid(e) and (e as Enemy).is_dead:
			dead += 1
	rec.finish_round({"won": resolved and not player.is_dead, "reason": "arena",
		"time": frames / 60.0, "kills": dead})
	var path := String(meta["output_path"])
	print("[TELEMETRY-SAMPLE] round done seed=", cfg["seed"], " dead=", dead,
		" player_dead=", player.is_dead, " file=", FileAccess.file_exists(path))
	for e in foes:
		if is_instance_valid(e):
			(e as Node).queue_free()
	buddy.queue_free()
	player.queue_free()
	rec.queue_free()
	for i in 10:
		await get_tree().physics_frame
	return FileAccess.file_exists(path)


func _run() -> void:
	GameState.mission = 0
	GameState.op = 0
	GameState.difficulty = 0
	GameState.with_buddy = true
	var built: Dictionary = await B.initialize(self)
	if not built.get("ok", false):
		print("[TELEMETRY-SAMPLE-FAIL] build: ", built.get("error", "?"))
		AudioManager.request_quit(1)
		return
	var out_dir := OS.get_environment("CQB_TELEMETRY_DIR")
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://telemetry/villa")
	var configs := [
		{"seed": 20261105, "enemies": 6, "behavior": "rush"},
		{"seed": 20261106, "enemies": 8, "behavior": "rush"},
		{"seed": 20261107, "enemies": 6, "behavior": "hold"},
	]
	var made := 0
	for cfg in configs:
		if await _play_round(cfg, out_dir):
			made += 1
	print("[TELEMETRY-SAMPLE-DONE] checks=%d failures=%d" % [made, configs.size() - made])
	AudioManager.request_quit(0 if made == configs.size() else 1)
