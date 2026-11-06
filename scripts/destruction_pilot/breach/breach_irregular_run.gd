extends Node3D

## R19 返工运行器：不规则破洞墙验收。
## mode=bench：六项验收全账（不规则度/可通行/持久对账/确定性由
##   跨进程 hash 比对/锁定免疫/LOS + 帧成本），headless 打印
##   IRREGBENCH。
## mode=hash：同输入序列只打印终局哈希（独立进程各跑一遍比对）。
## mode=capture：宽景逐帧抓图（霰弹开洞 -> 爆破第二洞）。
## mode=zoom：洞口特写机位，抓开洞前/后两帧（hole_before/after）。

const Wall := preload("res://scripts/destruction_pilot/breach/breach_irregular_wall.gd")
const SHOOTER := Vector3(-0.45, 1.2, 6.0)
const CONTROL := Vector3(-2.3, 1.5, 6.0)
## 每发 8 弹丸的确定性散布（墙面处偏移，m；无 RNG）
const PELLETS := [Vector2(0, 0), Vector2(0.14, 0.05), Vector2(-0.13, 0.09),
	Vector2(0.06, -0.15), Vector2(-0.07, -0.13), Vector2(0.19, -0.06),
	Vector2(-0.19, -0.02), Vector2(0.02, 0.18)]
## 霰弹瞄点（场景输入，与 R19 的瞄点格同性质：输入不是规则）
const AIMS := [Vector2(-0.75, 0.32), Vector2(-0.15, 0.32),
	Vector2(-0.75, 0.85), Vector2(-0.15, 0.85),
	Vector2(-0.75, 1.40), Vector2(-0.15, 1.40),
	Vector2(-0.45, 0.58), Vector2(-0.45, 1.68), Vector2(-0.45, 0.40)]

var _mode := "bench"
var _outdir := "/tmp/breach_irr_frames"
var _frames := 1200

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", false, 1)
		if kv.size() == 2:
			match kv[0]:
				"mode":
					_mode = kv[1]
				"outdir":
					_outdir = kv[1]
				"frames":
					_frames = int(kv[1])
	match _mode:
		"capture":
			_setup_stage(Vector3(4.2, 2.3, 7.2), Vector3(0, 1.35, 0))
			_capture()
		"zoom":
			_setup_stage(Vector3(-0.45, 1.05, 2.7), Vector3(-0.45, 0.95, 0))
			_zoom()
		"hash":
			_setup_stage(Vector3(4.2, 2.3, 7.2), Vector3(0, 1.35, 0))
			_hash_only()
		_:
			_setup_stage(Vector3(4.2, 2.3, 7.2), Vector3(0, 1.35, 0))
			_bench()

func _setup_stage(cam_pos: Vector3, cam_target: Vector3) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.65, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.65)
	env.ambient_light_energy = 0.7
	we.environment = env
	add_child(we)
	var ground := StaticBody3D.new()
	var gshape := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(30, 0.2, 30)
	gshape.shape = gbox
	ground.add_child(gshape)
	var gmi := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(30, 0.2, 30)
	gmi.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.45, 0.47, 0.44)
	gmi.material_override = gmat
	ground.add_child(gmi)
	ground.position = Vector3(0, -0.3, 0)
	add_child(ground)
	var cam := Camera3D.new()
	cam.position = cam_pos
	add_child(cam)
	cam.look_at(cam_target)
	cam.make_current()

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	return get_world_3d().direct_space_state.intersect_ray(q)

func _los_clear(from: Vector3, to: Vector3) -> Dictionary:
	var hit := _ray(from, to)
	var who := ""
	if not hit.is_empty():
		var col := hit["collider"] as Node
		if col.has_meta("shard_id"):
			who = "shard%d" % int(col.get_meta("shard_id"))
		elif col.has_meta("locked"):
			who = "locked:" + String(col.get_meta("locked"))
	return {"blocked": not hit.is_empty(), "collider": who}

## 一发霰弹：8 弹丸逐一射线解析 -> 逐片/键结算；本发新脱落片
## 沿射向给 1.5 m/s 初速（弹丸动量把碎片推离洞口，R19 适配账）。
func _trigger(wall: Node3D, aim: Vector2, tick: int) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	var pre: int = wall.detach_events.size()
	var pellet_us := 0
	var hits := 0
	for off in PELLETS:
		var target := Vector3(aim.x + off.x, aim.y + off.y, 0)
		var hit := _ray(SHOOTER, SHOOTER + (target - SHOOTER) * 3.0)
		if hit.is_empty():
			continue
		var col := hit["collider"] as Node
		if col.has_meta("locked"):
			wall.apply_locked_hit()
		elif col.has_meta("shard_id"):
			var r: Dictionary = wall.apply_pellet(int(col.get_meta("shard_id")), tick)
			pellet_us += int(r.get("us", 0))
			hits += 1
	for i in range(pre, wall.detach_events.size()):
		var ev: Dictionary = wall.detach_events[i]
		var rb := wall.shards[int(ev["id"])]["body"] as RigidBody3D
		if rb != null:
			rb.linear_velocity += (Vector3(aim.x, aim.y, 0) - SHOOTER).normalized() * 1.5
	return {"trigger_us": Time.get_ticks_usec() - us0, "pellet_us": pellet_us,
		"pellet_hits": hits, "new_detached": wall.detach_events.size() - pre}

func _aim_sequence() -> Array:
	# 两轮同格射击（输入量：持续射击打穿区域，规则不变）
	return AIMS + AIMS

func _shotgun(wall: Node3D, tick: int) -> Array:
	var costs: Array = []
	for aim in _aim_sequence():
		costs.append(_trigger(wall, aim, tick))
		# 发间留物理时间让脱落片离位（真实射速口径，也避免后续
		# 弹丸被未移位的落片挡住——bench 同步连发无此时间）
		for i in 10:
			await get_tree().physics_frame
			wall.settle_step()
	return costs

func _settle(wall: Node3D, ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		wall.settle_step()

func _scenario(wall: Node3D) -> Dictionary:
	var out := {}
	out["los_before"] = _los_clear(SHOOTER, Vector3(-0.45, 1.2, -3.0))
	out["trigger_costs"] = await _shotgun(wall, 60)
	out["hole_ledger_1"] = wall.ledger()
	await _settle(wall, 90)
	out["los_after_shotgun"] = _los_clear(SHOOTER, Vector3(-0.45, 1.2, -3.0))
	out["los_control"] = _los_clear(CONTROL, Vector3(-2.3, 1.5, -3.0))
	out["metrics_after_shotgun"] = _hole_metrics(wall)
	# 锁定件直击 3 发 + 贴脸爆破（爆心在左柱上，与 R19 同位）
	for i in 3:
		wall.apply_locked_hit()
	out["frame_blast"] = wall.apply_blast(Vector3(-3.15, 1.5, 0), 1.2, 120.0, 150)
	out["locked_after_abuse"] = wall.locked_intact()
	# 第二洞：定向爆破件在右侧中部
	out["blast2"] = wall.apply_blast(Vector3(1.8, 1.6, 0.25), 1.6, 120.0, 200)
	return out

# ---------- 洞口指标（口径见 IRREGULAR_REPORT：先定后跑） ----------

func _in_convex(poly: Array, p: Vector2) -> bool:
	var sign := 0
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var cr := (b - a).cross(p - a)
		if absf(cr) < 1e-9:
			continue
		var s := 1 if cr > 0.0 else -1
		if sign == 0:
			sign = s
		elif s != sign:
			return false
	return true

## 缺失碎片连通簇（键邻接）逐簇算：轮廓周长（多边形并集外周，
## 由周长账 - 2x簇内共享边精确得）、外接矩形、台阶数（0.05 m
## 逐行扫左右边界、跳变 >=0.08 记一处）、地面簇的可通行净高
## （自地起每行最大连续开口 >=0.9 m 所能达到的高度）。
func _hole_metrics(wall: Node3D) -> Dictionary:
	var missing := {}
	for id in wall.missing_ids():
		missing[id] = true
	var adj := {}
	for k in wall.bonds.keys():
		var parts: PackedStringArray = k.split("|")
		var a := int(parts[0])
		var b := int(parts[1])
		if not adj.has(a):
			adj[a] = {}
		if not adj.has(b):
			adj[b] = {}
		adj[a][b] = float(wall.bonds[k]["len"])
		adj[b][a] = float(wall.bonds[k]["len"])
	var seen := {}
	var clusters: Array = []
	for id in missing.keys():
		if seen.has(id):
			continue
		var comp: Array = []
		var queue: Array = [id]
		seen[id] = true
		while not queue.is_empty():
			var cur: int = queue.pop_back()
			comp.append(cur)
			for nb in adj.get(cur, {}).keys():
				if missing.has(nb) and not seen.has(nb):
					seen[nb] = true
					queue.append(nb)
		clusters.append(_cluster_metrics(wall, comp, adj))
	clusters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["area_sum"]) > float(b["area_sum"]))
	return {"clusters": clusters}

func _cluster_metrics(wall: Node3D, comp: Array, adj: Dictionary) -> Dictionary:
	var inset := {}
	var perim := 0.0
	var area_sum := 0.0
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	var touches_ground := false
	var areas := {}
	for id in comp:
		inset[id] = true
		var rec: Dictionary = wall.shards[id]
		perim += float(rec["perimeter"])
		area_sum += float(rec["area"])
		areas["%.3f" % float(rec["area"])] = true
		if (wall.anchor_bonds.get(id, {}) as Dictionary).has("ground"):
			touches_ground = true
		for p in rec["tile"]:
			lo.x = minf(lo.x, p.x)
			lo.y = minf(lo.y, p.y)
			hi.x = maxf(hi.x, p.x)
			hi.y = maxf(hi.y, p.y)
	var intra := 0.0
	for id in comp:
		for nb in adj.get(id, {}).keys():
			if inset.has(nb) and int(nb) > id:
				intra += float(adj[id][nb])
	var outline := perim - 2.0 * intra
	var bbox_p := 2.0 * ((hi.x - lo.x) + (hi.y - lo.y))
	# 逐行扫（0.05 m）：该簇碎片多边形的开口行程。
	# 口径：用未收缩的铺砌多边形（tile）算材料覆盖——相邻缺失片
	# 之间的 1.2 cm 发丝缝（生成收缩量）不是通行障碍；周长账同
	# 为未收缩口径（见生成器）。物理 LOS 仍以收缩后的实体为准。
	var polys: Array = []
	for id in comp:
		polys.append(wall.shards[id]["tile"])
	var steps := 0
	var prev: Array = []          # [最宽行程左界, 右界, 宽度]（上一行）
	var pass_h := 0.0
	var width_at_1m := 0.0
	var profile: Array = []
	var row := 0.025
	while row < 3.0:
		# 本行全部开口行程，取最宽一段作为洞口横截面
		var best := 0.0
		var best_lo := 0.0
		var best_hi := 0.0
		var cur_lo := -4.0
		var last_open := 0.0
		var u := -2.975
		while u <= 2.976:
			var open := false
			for poly in polys:
				if _in_convex(poly, Vector2(u, row)):
					open = true
					break
			if open:
				if cur_lo < -3.5:
					cur_lo = u
				last_open = u
			elif cur_lo > -3.5:
				if last_open - cur_lo + 0.05 > best:
					best = last_open - cur_lo + 0.05
					best_lo = cur_lo
					best_hi = last_open
				cur_lo = -4.0
			u += 0.05
		if cur_lo > -3.5 and last_open - cur_lo + 0.05 > best:
			best = last_open - cur_lo + 0.05
			best_lo = cur_lo
			best_hi = last_open
		if not prev.is_empty() and best > 0.0 and float(prev[2]) > 0.0:
			if absf(best_lo - float(prev[0])) >= 0.08:
				steps += 1
			if absf(best_hi - float(prev[1])) >= 0.08:
				steps += 1
		prev = [best_lo, best_hi, best]
		if touches_ground:
			profile.append([ snappedf(row, 0.01), snappedf(best, 0.01),
				snappedf(best_lo, 0.01), snappedf(best_hi, 0.01)])
			if best >= 0.9 and absf(row - 0.025 - pass_h) < 0.06:
				pass_h = row + 0.025
			if absf(row - 1.0) < 0.026:
				width_at_1m = best
		row += 0.05
	return {"members": comp.size(), "distinct_areas": areas.size(),
		"area_sum": area_sum, "outline_perim": outline,
		"bbox_perim": bbox_p,
		"perim_ratio": outline / bbox_p if bbox_p > 0.0 else 0.0,
		"bbox": [lo, hi], "steps": steps,
		"touches_ground": touches_ground,
		"passable_height": pass_h, "width_at_1m": width_at_1m,
		"members_list": comp, "row_profile": profile}

# ---------- 模式 ----------

func _bench() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	await get_tree().physics_frame
	var first := await _scenario(wall)
	await _settle(wall, 1500)
	first["final_ledger"] = wall.ledger()
	first["locked_final"] = wall.locked_intact()
	first["metrics_final"] = _hole_metrics(wall)
	first["hash"] = wall.state_hash()
	print("IRREGBENCH los_before=", first["los_before"])
	print("IRREGBENCH los_after_shotgun=", first["los_after_shotgun"])
	print("IRREGBENCH los_control(intact_area)=", first["los_control"])
	print("IRREGBENCH hole_ledger_after_shotgun=", first["hole_ledger_1"])
	print("IRREGBENCH metrics_after_shotgun=", first["metrics_after_shotgun"])
	print("IRREGBENCH frame_blast=", first["frame_blast"],
		" locked_after_abuse=", first["locked_after_abuse"])
	print("IRREGBENCH blast2=", first["blast2"])
	print("IRREGBENCH final_ledger=", first["final_ledger"])
	print("IRREGBENCH locked_final=", first["locked_final"])
	print("IRREGBENCH metrics_final=", first["metrics_final"])
	var max_trigger := 0
	var max_pellet_us := 0
	for c in first["trigger_costs"]:
		max_trigger = maxi(max_trigger, int(c["trigger_us"]))
	print("IRREGBENCH trigger_costs=", first["trigger_costs"])
	print("IRREGBENCH trigger_max_us=", max_trigger,
		" blast2_cost_us=", int(first["blast2"].get("us", -1)),
		" frame_blast_cost_us=", int(first["frame_blast"].get("us", -1)))
	var dump: Array = []
	for id in wall.shards.keys():
		var rec: Dictionary = wall.shards[id]
		if String(rec["state"]) == "intact":
			continue
		var rb := rec["body"] as RigidBody3D
		dump.append("%d:%s vel=%.3f sleep=%s" % [id, String(rec["state"]),
			rb.linear_velocity.length() if rb else -1.0,
			str(rb.sleeping) if rb else "?"])
	print("IRREGBENCH fallen_dump=", dump)
	var zone: Array = []
	for id in wall.shards.keys():
		var rec: Dictionary = wall.shards[id]
		var cen: Vector2 = rec["centroid"]
		if String(rec["state"]) != "intact":
			continue
		if cen.x < -1.6 or cen.x > 0.7 or cen.y > 2.1:
			continue
		var minhp := 1e9
		for k in wall._bond_keys_of.get(id, []):
			minhp = minf(minhp, float(wall.bonds[k]["hp"]))
		for nm in wall.anchor_bonds.get(id, {}).keys():
			minhp = minf(minhp, float(wall.anchor_bonds[id][nm]))
		zone.append("%d c=(%.2f,%.2f) hits=%d dmg=%.0f/%.0f minbond=%.0f" % [
			id, cen.x, cen.y, int(rec.get("pellet_hits", 0)),
			float(rec["direct_dmg"]), float(rec["break_hp"]), minhp])
	print("IRREGBENCH zone_survivors=", zone)
	print("IRREGBENCH hash=", first["hash"],
		" (determinism: compare across processes, mode=hash)")
	get_tree().quit()

func _hash_only() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	await get_tree().physics_frame
	await _scenario(wall)
	await _settle(wall, 1500)
	print("IRREGHASH ", wall.state_hash(), " ledger=", wall.ledger())
	get_tree().quit()

func _capture() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	DirAccess.make_dir_recursive_absolute(_outdir)
	var frame := 0
	var trig := 0
	var seq := _aim_sequence()
	while frame < _frames:
		await RenderingServer.frame_post_draw
		if trig < seq.size() and frame >= 60 + trig * 45:
			_trigger(wall, seq[trig], frame)
			trig += 1
		if frame == 900:
			wall.apply_blast(Vector3(1.8, 1.6, 0.25), 1.6, 120.0, frame)
		wall.settle_step()
		var img := get_viewport().get_texture().get_image()
		img.save_png(_outdir + "/frame_%04d.png" % frame)
		frame += 1
	print("IRREGCAPTURE frames=", frame, " ledger=", wall.ledger(),
		" locked=", wall.locked_intact())
	get_tree().quit()

func _zoom() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	DirAccess.make_dir_recursive_absolute(_outdir)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img0 := get_viewport().get_texture().get_image()
	img0.save_png(_outdir + "/hole_before.png")
	for aim in _aim_sequence():
		_trigger(wall, aim, 60)
		for i in 12:
			await get_tree().physics_frame
			wall.settle_step()
	# 等落片离位、洞口稳定后再拍“后”
	for i in 150:
		await get_tree().physics_frame
		wall.settle_step()
	for i in 3:
		await RenderingServer.frame_post_draw
	var img1 := get_viewport().get_texture().get_image()
	img1.save_png(_outdir + "/hole_after.png")
	print("IRREGZOOM ledger=", wall.ledger())
	get_tree().quit()
