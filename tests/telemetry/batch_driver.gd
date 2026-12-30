extends Node
## Bot 学习 P1 · 六图批量跑测驱动（测试侧工具，不是玩法代码）。
##
## 用途：对任意正位图（id 0–5）经正式 main.tscn 入口跑一局「战斗清扫」
## 遥测样本：生产 Player、生产 AI、真实输入（Input 动作 + _unhandled_input）、
## 真实门交互（先推后拉，与 play_full_mission 的卡门修复同口径）。
## 与正式任务的区别（如实标注）：不做物证/人质/撤离的完整任务结算，
## 一局在「敌人全处理完 / 玩家阵亡 / 帧上限」三者先到时结束，进程退出时
## 记录器以 scene_exit 兜底落盘（或局内已由正式结算 finish_round 落盘）。
##
## 环境变量：
##   CQB_BATCH_MISSION  地图 id（0–5，默认 0）
##   CQB_BATCH_SEED     本局种子（默认 20261105）
##   CQB_BATCH_FRAMES   帧上限（默认 15000 = 250s 模拟）
##   CQB_TELEMETRY_DIR  遥测输出目录（记录器读）
## 北仓（id 1）的种子走关卡自己的 --depot-seed=<n> 命令行参数（编排器传）。
var controller := false
var scene: Node
var actor: Player
var frames := 0
var result: Dictionary = {}
var previous := Vector3.ZERO
var door_actions := 0
var stair_hop := preload("res://scripts/ai/stair_stall_hop.gd").new()


func _ready() -> void:
	if not controller:
		var driver: Node = get_script().new()
		driver.controller = true
		get_tree().root.add_child.call_deferred(driver)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.run_finished.connect(func(value: Dictionary): result = value)
	_run.call_deferred()


func look(at: Vector3) -> void:
	var d := at - actor.eye_position()
	actor._yaw = atan2(-d.x, -d.z) - actor._recoil_yaw
	actor._pitch = atan2(d.y, Vector2(d.x, d.z).length()) - actor._recoil_pitch


func event(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	actor._unhandled_input(e)


func stop() -> void:
	Input.action_release("move_forward")
	Input.action_release("fire")
	Input.action_release("jump")
	stair_hop.pause()


func tick() -> void:
	await get_tree().physics_frame
	frames += 1
	previous = actor.global_position


func wait_scene() -> bool:
	# 就绪等待按物理帧计预算，不按墙钟（P1 批量跑测实证教训）：墙钟
	# 120s 在沙箱 CPU 争用下会被饿死——关卡构建与等待在同一进程里，
	# 进程拿不到 CPU 时构建和截止同时冻结不了，反而误杀正常局。
	# 帧预算只随本进程实际模拟推进，争用下自动放宽；外层仍有
	# run_batch 的进程级墙钟超时兜底。
	# 就绪等待要帧/墙双预算都耗尽才判负（P1 教学楼专项补证）：纯帧预算
	# 在主线程空转时会被瞬间烧完，而大图烘焙在后台线程按墙钟推进
	# （教学楼 1.2 万静态烘焙，240000 帧预算 70 秒即误杀）；纯墙预算
	# 又会被 CPU 争用饿死（见前注）。两者取 AND：哪个先到都不单独判负。
	var waited := 0
	var ready_budget := int(OS.get_environment("CQB_BATCH_READY_FRAMES")) \
		if OS.get_environment("CQB_BATCH_READY_FRAMES") != "" else 18000
	var ready_wall := int(OS.get_environment("CQB_BATCH_READY_WALL_MS")) \
		if OS.get_environment("CQB_BATCH_READY_WALL_MS") != "" else 600000
	var t0 := Time.get_ticks_msec()
	while waited < ready_budget or Time.get_ticks_msec() - t0 < ready_wall:
		waited += 1
		var n := get_tree().current_scene
		if n != null and n.get("player") != null:
			var ready: bool = n.get("level_ready") == true or n.get("started") == true \
				or n.get("build_finished") == true
			if ready:
				scene = n
				actor = n.get("player") as Player
				if actor != null:
					if scene.has_signal("mission_finished"):
						scene.connect("mission_finished",
							func(won: bool): result = {"won": won})
					return true
		await get_tree().physics_frame
	return false


func visible_enemy() -> Enemy:
	var best: Enemy = null
	var near := 20.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if not enemy.can_be_engaged():
			continue
		var d := actor.global_position.distance_to(enemy.global_position)
		if d > near:
			continue
		var q := PhysicsRayQueryParameters3D.create(actor.eye_position(),
			enemy.global_position + Vector3.UP * 1.2, 1 | 4 | 8 | 64)
		q.exclude = [actor.get_rid()]
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.collider == enemy:
			best = enemy
			near = d
	return best


func close_to(enemy: Enemy) -> bool:
	if actor.global_position.distance_to(enemy.global_position) > 1.5:
		return false
	var q := PhysicsRayQueryParameters3D.create(actor.eye_position(),
		enemy.global_position + Vector3.UP * .9, 1 | 4 | 8 | 64)
	q.exclude = [actor.get_rid()]
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit.collider == enemy


func combat() -> bool:
	var enemy := visible_enemy()
	if enemy == null:
		Input.action_release("fire")
		return false
	stair_hop.pause()
	Input.action_release("jump")
	Input.action_release("move_forward")
	look(enemy.global_position + Vector3.UP * 1.2)
	Input.action_press("aim")
	var weapon := actor.weapon_mgr.current()
	if weapon.ammo_in_mag == 0:
		weapon.start_reload()
	Input.action_press("fire")
	await tick()
	return true


## 与 play_full_mission.clear_door 同口径（含 2026-11-05 先推后拉修复），
## 只去掉别墅专属打印。返回 true = 本次有处理一扇门（调用方重算路径）。
## desperate（P1 商场专项）：卡死恢复专用——商场核心门四层同位叠放，
## 常规选择的射线/已开跳过/方向过滤会把操作员正楔着的那扇门筛掉
## （实测 614 次 no door selected），desperate 时只保留同层与距离
## 两条硬过滤，其余全放行，让已开门的对齐穿越分支有机会执行。
func clear_door(towards: Vector3 = Vector3.INF, allow_open: bool = true, desperate: bool = false) -> bool:
	var best: Door = null
	var near := 2.6 if desperate else 2.0
	var contact: Door = null
	for i in actor.get_slide_collision_count():
		var collider: Object = actor.get_slide_collision(i).get_collider()
		if collider != null and collider.has_meta("door"):
			contact = collider.get_meta("door") as Door
	for node in get_tree().get_nodes_in_group("doors"):
		var d := node as Door
		if d == null:
			continue
		var v := d.opening_center() - actor.global_position - Vector3.UP
		if absf(v.y) > .5:
			continue
		var gap := Vector2(v.x, v.z).length()
		if d.is_busy and d != contact:
			continue
		if d.is_open and (not allow_open or d != contact) and not desperate:
			continue
		if not d.is_open and d != contact and towards != Vector3.INF and not desperate:
			var direction := towards - actor.global_position
			direction.y = 0
			if direction.length() > .01 and v.normalized().dot(direction.normalized()) < .5:
				continue
		if not d.is_busy and not desperate:
			var aim := d._body.to_global(Vector3(d._width * .5, 1, 0)) if d.is_open else d.opening_center()
			var query := PhysicsRayQueryParameters3D.create(actor.eye_position(), aim, 1 | 4 | 8 | 64 | 16)
			query.exclude = [actor.get_rid()]
			var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or not hit.collider.has_meta("door") or hit.collider.get_meta("door") != d:
				continue
		if gap < near:
			best = d
			near = gap
	if best == null:
		if OS.get_environment("CQB_BATCH_PROBE") != "":
			print("[BATCH-DOORDBG] no door selected towards=", towards, " at ", actor.global_position)
			# 逐项复盘最近的门被哪条过滤刷掉（诊断专用，逐帧会刷屏，只取 4m 内最近一扇）
			var dbg_d: Door = null
			var dbg_gap := 4.0
			for node in get_tree().get_nodes_in_group("doors"):
				var dd := node as Door
				if dd == null:
					continue
				var vv := dd.opening_center() - actor.global_position - Vector3.UP
				var gg := Vector2(vv.x, vv.z).length()
				if gg < dbg_gap:
					dbg_gap = gg
					dbg_d = dd
			if dbg_d != null:
				var vv2 := dbg_d.opening_center() - actor.global_position - Vector3.UP
				var why := "gap/near"
				if absf(vv2.y) > .5:
					why = "y-offset"
				elif dbg_d.is_busy and dbg_d != contact:
					why = "busy"
				elif dbg_d.is_open and (not allow_open or dbg_d != contact):
					why = "open-skip"
				elif not dbg_d.is_busy:
					var aim2 := dbg_d._body.to_global(Vector3(dbg_d._width * .5, 1, 0)) if dbg_d.is_open else dbg_d.opening_center()
					var q2 := PhysicsRayQueryParameters3D.create(actor.eye_position(), aim2, 1 | 4 | 8 | 64 | 16)
					q2.exclude = [actor.get_rid()]
					var hit2 := actor.get_world_3d().direct_space_state.intersect_ray(q2)
					if hit2.is_empty():
						why = "ray-miss"
					elif not hit2.collider.has_meta("door") or hit2.collider.get_meta("door") != dbg_d:
						why = "ray-other:" + str(hit2.collider)
					else:
						why = "passed-but-not-best"
				print("[BATCH-DOORDBG] nearest ", dbg_d.name, " gap=", dbg_gap, " busy=", dbg_d.is_busy,
					" open=", dbg_d.is_open, " locked=", dbg_d.locked, " frac=", dbg_d.open_frac,
					" reject=", why)
		return false
	stop()
	if OS.get_environment("CQB_BATCH_PROBE") != "":
		print("[BATCH-DOORDBG] door=", best.name, " busy=", best.is_busy, " open=", best.is_open,
			" locked=", best.locked, " frac=", best.open_frac, " at ", actor.global_position)
	if best.is_busy:
		look(best.opening_center())
		var retreat_from := actor.global_position
		Input.action_press("move_back")
		for backing in 18:
			await tick()
		Input.action_release("move_back")
		var retreat := actor.global_position - retreat_from
		retreat.y = 0.0
		if retreat.length() < .06:
			var normal := best._closed_world_basis().z
			normal.y = 0.0
			normal = normal.normalized()
			var leaf := best._body.to_global(Vector3(best._width * .5, 1, 0))
			var side := signf((actor.global_position - leaf).dot(normal))
			if side == 0.0:
				side = 1.0
			var escape := actor.global_position + normal * side * .65
			for sidestep in 60:
				var delta := escape - actor.global_position
				delta.y = 0.0
				if delta.length() < .1:
					break
				look(actor.eye_position() + delta)
				Input.action_press("move_forward")
				await tick()
			stop()
		for waiting in 60:
			if not best.is_busy:
				break
			await tick()
	elif best.is_open:
		var tangent := best._closed_world_basis().x.normalized()
		var offset: float = (best.opening_center() - actor.global_position).dot(tangent)
		if absf(offset) > .15:
			var lateral := actor.global_position + tangent * offset
			for sidestep in 60:
				var gap := lateral - actor.global_position
				gap.y = 0
				if gap.length() < .1:
					break
				look(actor.eye_position() + gap)
				Input.action_press("move_forward")
				await tick()
			stop()
			return true
		look(best._body.to_global(Vector3(best._width * .5, 1, 0)))
		await tick()
		event("interact")
		actor._on_interact_released()
	else:
		look(best.opening_center())
		await tick()
		var preferred: Variant = best.get_meta("ai_open_from", actor.global_position)
		var pull: bool = best.push_dir(actor.global_position) != best.push_dir(preferred)
		if best.locked:
			event("melee")
		else:
			if pull:
				Input.action_press("move_back")
			var frac_before := best.open_frac
			event("interact")
			Input.action_press("interact")
			Input.action_release("move_back")
			Input.action_press("move_forward")
			for pushing in 90:
				if actor.is_dead or not result.is_empty():
					break
				look(best.opening_center())
				await tick()
				if best.is_open:
					break
			Input.action_release("move_forward")
			if OS.get_environment("CQB_BATCH_PROBE") != "":
				print("[BATCH-DOORDBG] push result door=", best.name, " frac ", frac_before,
					" -> ", best.open_frac, " is_open=", best.is_open, " pull_mode=", pull)
			if best.is_open or best.open_frac - frac_before >= 0.05:
				Input.action_release("interact")
				actor._on_interact_released()
				door_actions += 1
				for frame in 30:
					if actor.is_dead or not result.is_empty():
						break
					await tick()
				return true
			Input.action_press("move_back")
			for backing in 18:
				await tick()
			Input.action_release("move_back")
			print("[BATCH-HOLD] ", best.name, " open_frac=", best.open_frac, " mode=", best.mode)
			Input.action_release("interact")
			actor._on_interact_released()
	door_actions += 1
	for frame in 30:
		if actor.is_dead or not result.is_empty():
			break
		await tick()
	return true


func move_to(goal: Vector3, reach: float = .2, suspect: Enemy = null, frame_cap: int = 0) -> bool:
	# 单次移动预算按帧计（3600 帧 = 60 模拟秒），不按墙钟：与 wait_scene
	# 同一教训（P1 商场专项实证）——墙钟 60s 在沙箱争用下只值十几模拟秒，
	# 商场跨层路径 70+ 路点走不完就被判不可达，整图 18/18 局只打得完
	# 首层 4 人；开局/收局探针都证明跨层路径本身存在（raw 13..87）。
	var start_frames := frames
	var attempts := 0
	while frames - start_frames < 3600 and not actor.is_dead and result.is_empty():
		if frame_cap > 0 and frames >= frame_cap:
			return false
		if suspect != null and ((suspect.is_dead or suspect.state == Enemy.State.ARRESTED) or close_to(suspect)):
			stop()
			return true
		var flat := Vector2(goal.x - actor.global_position.x, goal.z - actor.global_position.z).length()
		if flat <= reach and absf(goal.y - actor.global_position.y) < .22:
			stop()
			return true
		if suspect != null:
			goal = suspect.global_position
		var path := NavigationServer3D.map_get_path(actor.get_world_3d().navigation_map,
			actor.global_position, goal, true)
		if path.size() < 2:
			return false
		var index := 1
		var moved_from := actor.global_position
		var stuck := 0
		while index < path.size() and not actor.is_dead and result.is_empty():
			if frame_cap > 0 and frames >= frame_cap:
				return false
			if suspect != null and ((suspect.is_dead or suspect.state == Enemy.State.ARRESTED) or close_to(suspect)):
				stop()
				return true
			if await combat():
				continue
			if not actor.is_on_wall() and await clear_door(path[index], false):
				break
			if suspect != null and suspect.global_position.distance_to(goal) > .5:
				break
			var delta := path[index] - actor.global_position
			if Vector2(delta.x, delta.z).length() < .16 and absf(delta.y) < .26:
				index += 1
				continue
			if actor.is_on_wall() and stuck > 20:
				if await clear_door(path[index]):
					stuck = 0
				elif await clear_door(path[index], true, true):
					stuck = 0
				break
			look(actor.eye_position() + Vector3(delta.x, 0, delta.z))
			Input.action_release("fire")
			Input.action_press("move_forward")
			var hop: Dictionary = stair_hop.step(actor, Vector3(delta.x, 0, delta.z), 2.8, 1.0 / 60.0,
				not actor.is_dead and not actor._wants_crouch(), actor.JUMP_SPEED)
			if hop.launch:
				Input.action_press("jump")
			await tick()
			Input.action_release("jump")
			if actor.global_position.distance_to(moved_from) < .06:
				stuck += 1
			else:
				moved_from = actor.global_position
				stuck = 0
			if stuck > 90 and index < path.size() - 1:
				# 卡点跳点（P1 商场专项）：当前路点在楼梯井栏杆对面时，
				# 直线转向的操作员会顶着栏杆到死；跳到下一路点（多在
				# 楼梯口内侧）让转向把人带进开口。物理移动、无瞬移，
				# 采样轨迹仍是真实行走。
				index += 1
				stuck = 0
			if stuck > 180:
				break
		attempts += 1
		if attempts > 100:
			break
	stop()
	return false


func handle_enemies(frame_cap: int) -> bool:
	for trip in 30:
		if actor.is_dead or not result.is_empty() or frames >= frame_cap:
			return false
		var closest: Enemy = null
		var length := INF
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Enemy
			if e == null or e.is_dead or e.state == Enemy.State.ARRESTED:
				continue
			if e.has_meta("batch_unreachable"):
				continue
			var path := NavigationServer3D.map_get_path(actor.get_world_3d().navigation_map,
				actor.global_position, e.global_position, true)
			var n := 0.0
			for i in range(1, path.size()):
				n += path[i].distance_to(path[i - 1])
			if path.size() >= 2 and n < length:
				closest = e
				length = n
		if closest == null:
			# 没有可达目标：全处理完 = true；还有被标不可达的残敌 = false
			for node in get_tree().get_nodes_in_group("enemies"):
				var e := node as Enemy
				if e != null and not e.is_dead and e.state != Enemy.State.ARRESTED:
					return false
			return true
		if not await move_to(closest.global_position, .2, closest, frame_cap):
			if actor.is_dead or not result.is_empty() or frames >= frame_cap:
				return false
			# 到不了这个敌人（导航/门问题）：不整局放弃，标记后换下一个目标
			closest.set_meta("batch_unreachable", true)
			continue
		for frame in 360:
			if closest.is_dead or closest.state == Enemy.State.ARRESTED:
				break
			if frames >= frame_cap:
				break
			if closest.state == Enemy.State.SURRENDER:
				stop()
				look(closest.global_position + Vector3.UP * .9)
				await tick()
				if actor._cuff_target == null:
					event("interact")
				Input.action_press("interact")
			elif closest.state == Enemy.State.HESITATE:
				stop()
				look(closest.global_position + Vector3.UP * 1.2)
				event("shout")
			else:
				await combat()
			await tick()
		Input.action_release("interact")
		actor._on_interact_released()
		if not (closest.is_dead or closest.state == Enemy.State.ARRESTED):
			closest.set_meta("batch_unreachable", true)
	return false


func _run() -> void:
	var mission := int(OS.get_environment("CQB_BATCH_MISSION")) \
		if OS.get_environment("CQB_BATCH_MISSION") != "" else 0
	var seed_base := int(OS.get_environment("CQB_BATCH_SEED")) \
		if OS.get_environment("CQB_BATCH_SEED") != "" else 20261105
	var frame_cap := int(OS.get_environment("CQB_BATCH_FRAMES")) \
		if OS.get_environment("CQB_BATCH_FRAMES") != "" else 15000
	GameState.mission = mission
	GameState.op = 0
	GameState.difficulty = 0
	GameState.with_buddy = true
	GameState.daily_mode = false
	GameState.auto_start = true
	GameState.pending_seed = seed_base
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	if not await wait_scene():
		print("[BATCH-ROUND-FAIL] scene not ready mission=", mission)
		AudioManager.request_quit(1)
		return
	previous = actor.global_position
	if OS.get_environment("CQB_BATCH_PROBE") != "":
		# 导航连通性诊断（P1 商场跨层专项）：同一配置下对比默认地图与
		# 场景 nav 区域地图、原始坐标与吸附坐标两种查路口径。
		var wmap: RID = actor.get_world_3d().navigation_map
		print("[BATCH-PROBE] world_map=", wmap)
		var nav_node = scene.get("nav")
		if nav_node != null and nav_node.has_method("get_navigation_map"):
			print("[BATCH-PROBE] scene_nav_map=", nav_node.get_navigation_map(),
				" same=", nav_node.get_navigation_map() == wmap)
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Enemy
			if e == null:
				continue
			var raw := NavigationServer3D.map_get_path(wmap, actor.global_position,
				e.global_position, true)
			var sa := NavigationServer3D.map_get_closest_point(wmap, actor.global_position)
			var sb := NavigationServer3D.map_get_closest_point(wmap, e.global_position)
			var snapped := NavigationServer3D.map_get_path(wmap, sa, sb, true)
			print("[BATCH-PROBE] ", e.name, " at ", e.global_position,
				" raw=", raw.size(), " snapped=", snapped.size(),
				" end_snap=", sb.distance_to(e.global_position))
	var resolved := await handle_enemies(frame_cap)
	if OS.get_environment("CQB_BATCH_PROBE") != "":
		# 收局复查：从操作员终点位置再测一次到每个残敌的路径，
		# 与开局探针对比，定位跨层路径是何时/何地断的。
		var wmap2: RID = actor.get_world_3d().navigation_map
		print("[BATCH-PROBE-END] player_final=", actor.global_position,
			" resolved=", resolved)
		for node in get_tree().get_nodes_in_group("enemies"):
			var e := node as Enemy
			if e == null or e.is_dead or e.state == Enemy.State.ARRESTED:
				continue
			var raw2 := NavigationServer3D.map_get_path(wmap2, actor.global_position,
				e.global_position, true)
			print("[BATCH-PROBE-END] remaining ", e.name, " at ", e.global_position,
				" raw=", raw2.size(), " flagged=", e.has_meta("batch_unreachable"))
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
	print("[BATCH-ROUND-DONE] ", JSON.stringify({
		"mission": mission, "seed": seed_base, "frames": frames,
		"enemies_total": total, "handled": handled, "kills": dead,
		"player_dead": actor.is_dead, "player_hp": actor.hp,
		"doors": door_actions, "resolved": resolved,
		"result_won": result.get("won", false)}))
	if get_tree().current_scene != null:
		get_tree().current_scene.queue_free()
	for frame in 3:
		await get_tree().process_frame
	AudioManager.request_quit(0)
