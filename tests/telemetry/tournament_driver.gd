extends "res://tests/telemetry/batch_driver.gd"
## Bot 学习 P2 · 锦标赛驱动（batch_driver 血统，测试侧工具）。
##
## 一局 = 攻方（通用操作员 Player + 生产 Buddy AI）vs 守方（指定
## BotProfile 的敌人队），经正式 main.tscn 入口、真实输入与门交互，
## 与 batch 同口径「战斗清扫」结束（敌全处理完 / 玩家阵亡 / 帧上限）。
##
## 攻方口径（如实标注）：脚本玩家不是真人——操作员按固定路线策略挑选
## 目标敌人，路线由 CQB_TOUR_ROUTE 决定，三条固定路线轮换：
##   0 nearest  路径最近者优先（= batch_driver 原行为）
##   1 farthest 路径最远者优先（先打纵深）
##   2 sweep    按出生位 (x+z) 升序横扫（开局快照定序，整局不变）
## 搭档是生产 Buddy AI 本体，其参数读 baseline_v0 的 buddy 段（候选档案
## 的 buddy 段由进化工具保证逐字复制基线），攻方身份记
## operator+buddy_baseline_v0。
##
## 守方档案经 GameState.bot_profile_id + cqb_bot_profile_lock 锁定，
## main 的难度映射不许覆盖；候选档案可经 CQB_BOT_PROFILE_DIR 仓外读。
##
## 环境变量：
##   CQB_TOUR_MISSION 地图 id 0–5（默认 0）  CQB_TOUR_SEED 种子
##   CQB_TOUR_FRAMES  帧上限（默认 15000）   CQB_TOUR_ROUTE 0/1/2
##   CQB_TOUR_DEF_PROFILE 守方 BotProfile id（默认 baseline_v0）
## 结果以 [TOUR-ROUND-DONE] 一行 JSON 打印，编排器解析落盘。

const Cover = preload("res://scripts/ai/cover_survey.gd")

var _route := 0
var _engage_id := 0
var _engage_frames := 0
var _aim_offset := Vector3.ZERO
var _burst_fire := 0
var _burst_pause := 0


## 操作员瞄准模型（锦标赛口径，覆盖 batch 的瞬时锁头版）：真人化三件——
## 接敌反应延迟 15 帧（0.25s）内只瞄不开火；每轮点射重掷瞄准偏移
## （横向 ±0.30m 起、随接敌时长收敛到 ±0.10m）；点射 0.3–0.5s 与
## 停火 0.2–0.33s 交替。batch 原版贴脸瞬瞄全中（实测别墅一局敌人
## 零开火、攻方 38 发全中），试验台没有适应度梯度，故只在锦标赛
## 驱动里换模型；游戏本体与 batch 口径不动。
func combat() -> bool:
	var enemy := visible_enemy()
	if enemy == null:
		Input.action_release("fire")
		_engage_id = 0
		return false
	stair_hop.pause()
	Input.action_release("jump")
	Input.action_release("move_forward")
	if enemy.get_instance_id() != _engage_id:
		_engage_id = enemy.get_instance_id()
		_engage_frames = 0
		_burst_fire = 0
		_burst_pause = 0
	_engage_frames += 1
	if _burst_pause > 0:
		_burst_pause -= 1
		Input.action_release("fire")
	elif _burst_fire <= 0:
		var spread := clampf(0.30 - float(_engage_frames) * 0.003, 0.10, 0.30)
		_aim_offset = Vector3(randf_range(-spread, spread),
			randf_range(-spread * 0.6, spread * 0.6), randf_range(-spread, spread))
		_burst_fire = randi_range(18, 30)
	look(enemy.global_position + Vector3.UP * 1.2 + _aim_offset)
	Input.action_press("aim")
	var weapon := actor.weapon_mgr.current()
	if weapon.ammo_in_mag == 0:
		weapon.start_reload()
	if _engage_frames < 15 or _burst_pause > 0:
		Input.action_release("fire")
	elif _burst_fire > 0:
		Input.action_press("fire")
		_burst_fire -= 1
		if _burst_fire == 0:
			_burst_pause = randi_range(12, 20)
	await tick()
	return true
var _sweep_order: Array = []      # sweep 路线：敌人 instance_id 定序表
var _spawn_pos: Dictionary = {}   # sweep 定序用出生位快照


func _pick_target() -> Enemy:
	var best: Enemy = null
	var best_len := 0.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e.is_dead or e.state == Enemy.State.ARRESTED:
			continue
		if e.has_meta("batch_unreachable"):
			continue
		var path := NavigationServer3D.map_get_path(actor.get_world_3d().navigation_map,
			actor.global_position, e.global_position, true)
		if path.size() < 2:
			continue
		var n := 0.0
		for i in range(1, path.size()):
			n += path[i].distance_to(path[i - 1])
		if best == null:
			best = e
			best_len = n
			continue
		match _route:
			0:
				if n < best_len:
					best = e
					best_len = n
			1:
				if n > best_len:
					best = e
					best_len = n
			2:
				if _sweep_rank(e) < _sweep_rank(best):
					best = e
					best_len = n
	return best


func _sweep_rank(e: Enemy) -> int:
	var id := e.get_instance_id()
	if not _spawn_pos.has(id):
		_spawn_pos[id] = e.global_position
		_sweep_order.append(id)
		_sweep_order.sort_custom(func(a: int, b: int) -> bool:
			var pa: Vector3 = _spawn_pos[a]
			var pb: Vector3 = _spawn_pos[b]
			return (pa.x + pa.z) < (pb.x + pb.z))
	return _sweep_order.find(id)


func handle_enemies(frame_cap: int) -> bool:
	for trip in 60:
		if actor.is_dead or not result.is_empty() or frames >= frame_cap:
			return false
		var target := _pick_target()
		if target == null:
			for node in get_tree().get_nodes_in_group("enemies"):
				var e := node as Enemy
				if e != null and not e.is_dead and e.state != Enemy.State.ARRESTED:
					return false
			return true
		if not await move_to(target.global_position, .2, target, frame_cap):
			if actor.is_dead or not result.is_empty() or frames >= frame_cap:
				return false
			target.set_meta("batch_unreachable", true)
			continue
		for frame in 360:
			if target.is_dead or target.state == Enemy.State.ARRESTED:
				break
			if frames >= frame_cap:
				break
			if target.state == Enemy.State.SURRENDER:
				stop()
				look(target.global_position + Vector3.UP * .9)
				await tick()
				if actor._cuff_target == null:
					event("interact")
				Input.action_press("interact")
			elif target.state == Enemy.State.HESITATE:
				stop()
				look(target.global_position + Vector3.UP * 1.2)
				event("shout")
			else:
				await combat()
			await tick()
		Input.action_release("interact")
		actor._on_interact_released()
		if not (target.is_dead or target.state == Enemy.State.ARRESTED):
			target.set_meta("batch_unreachable", true)
	return false


func _cover_occupancy() -> float:
	# 终局快照：敌人（存活或尸体位）落在可用掩体点 1.6m 内的比例。
	var cps: Array = []
	for c in get_tree().get_nodes_in_group("cover_points"):
		var cp := c as Node3D
		if cp != null and bool(cp.get_meta(Cover.M_USABLE, false)):
			cps.append(cp.global_position)
	var total := 0
	var near := 0
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null:
			continue
		total += 1
		for p in cps:
			if e.global_position.distance_to(p) <= 1.6:
				near += 1
				break
	return float(near) / float(maxi(total, 1))


func _run() -> void:
	var mission := int(OS.get_environment("CQB_TOUR_MISSION")) \
		if OS.get_environment("CQB_TOUR_MISSION") != "" else 0
	var seed_base := int(OS.get_environment("CQB_TOUR_SEED")) \
		if OS.get_environment("CQB_TOUR_SEED") != "" else 20261105
	var frame_cap := int(OS.get_environment("CQB_TOUR_FRAMES")) \
		if OS.get_environment("CQB_TOUR_FRAMES") != "" else 15000
	_route = int(OS.get_environment("CQB_TOUR_ROUTE")) \
		if OS.get_environment("CQB_TOUR_ROUTE") != "" else 0
	var def_profile := OS.get_environment("CQB_TOUR_DEF_PROFILE") \
		if OS.get_environment("CQB_TOUR_DEF_PROFILE") != "" else "baseline_v0"
	GameState.mission = mission
	GameState.op = 0
	GameState.difficulty = 0
	GameState.with_buddy = true
	GameState.daily_mode = false
	GameState.auto_start = true
	GameState.pending_seed = seed_base
	GameState.bot_profile_id = def_profile
	Engine.set_meta("cqb_bot_profile_lock", true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	if not await wait_scene():
		print("[TOUR-ROUND-FAIL] scene not ready mission=", mission)
		AudioManager.request_quit(1)
		return
	previous = actor.global_position
	var wall0 := Time.get_ticks_msec()
	var resolved := await handle_enemies(frame_cap)
	stop()
	Input.action_release("aim")
	var dead := 0
	var handled := 0
	var total := 0
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null:
			continue
		total += 1
		if e.is_dead:
			dead += 1
			handled += 1
		elif e.state == Enemy.State.ARRESTED:
			handled += 1
	var buddy_dead := false
	var buddy_hp := -1.0
	for node in get_tree().get_nodes_in_group("buddies"):
		var b := node as Buddy
		if b != null:
			buddy_dead = b.is_dead or b.is_downed
			buddy_hp = float(b.hp)
	var winner := "timeout"
	if actor.is_dead:
		winner = "defense"
	elif resolved:
		winner = "attack"
	print("[TOUR-ROUND-DONE] ", JSON.stringify({
		"mission": mission, "seed": seed_base, "route": _route,
		"defender_profile": def_profile,
		"attacker_profile": "operator+buddy_baseline_v0",
		"frames": frames, "sim_seconds": snappedf(float(frames) / 60.0, 0.01),
		"wall_seconds": snappedf(float(Time.get_ticks_msec() - wall0) / 1000.0, 0.01),
		"enemies_total": total, "handled": handled, "kills": dead,
		"player_dead": actor.is_dead, "player_hp": actor.hp,
		"buddy_dead": buddy_dead, "buddy_hp": buddy_hp,
		"doors": door_actions, "resolved": resolved, "winner": winner,
		"cover_occupancy_end": snappedf(_cover_occupancy(), 0.001),
		"result_won": result.get("won", false)}))
	if get_tree().current_scene != null:
		get_tree().current_scene.queue_free()
	for frame in 3:
		await get_tree().process_frame
	AudioManager.request_quit(0)
