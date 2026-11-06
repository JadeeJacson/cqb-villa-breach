extends Node3D

## 开洞原型 v3 运行器：tower 同源墙 + C4 / 手雷爆破开洞验收。
## mode=bench：C4 局（通行/对账/飞片方向/柱账/成本）+ 手雷
##   新墙局（如实记账），headless 打印 BLASTBENCH。
## mode=hash：C4 同输入只打印终局哈希（跨进程比对确定性）。
## mode=capture：逐帧抓图（C4 贴墙引爆 -> 同墙手雷续段）。
## mode=stills：三张特写（站立整墙 / C4 洞 / 手雷墙根效果）。

const Wall := preload("res://scripts/destruction_pilot/breach/breach_blast_wall.gd")

## C4：贴墙定向爆破件（试点设备规格 = 输入，不是规则）：
## 爆心在墙面正面、爆破结算走 tower _blast_shards 同一路。
const C4_POS := Vector3(0, 1.05, 0.12)
const C4_SPEC := {"source": "c4", "radius": 1.6, "in_dir": Vector3(0, 0, -1)}
## 手雷：游戏现成破片雷（ThrowableData.frag：主伤害曲线
## peak 95 / floor 12 / lethal_radius 6.5 m——那是角色伤害
## 口径）。结构口径换算在本试点公开标定：取近场结构杀伤
## 半径 1.15 m（曲线仍在近峰值段的距离），速度/衰减/释放
## 公式与 C4 完全同一路；爆心 = 墙根前方落地起爆点。
const GRENADE_POS := Vector3(0.3, 0.22, 0.55)
const GRENADE_POS2 := Vector3(2.0, 0.22, 0.55)   # capture 续段位
const GRENADE_SPEC := {"source": "frag_grenade", "radius": 1.15,
	"in_dir": Vector3(0, 0, -1)}

var _mode := "bench"
var _outdir := "/tmp/breach_blast_frames"
var _frames := 1020
var _flash: OmniLight3D = null
var _flash_t := 0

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
			# 软渲染下单帧渲染耗时 >> 物理帧，引擎默认每帧
			# 最多补 8 个物理步会让飞片动作被抽稀到十几帧；
			# 捕获口径钉死 1 帧 = 1 物理 tick（30 fps 播放
			# 即 2 倍慢速），动作全程可读。
			Engine.max_physics_steps_per_frame = 1
			_setup_stage(Vector3(4.6, 2.6, 7.6), Vector3(0, 1.3, 0))
			_capture()
		"stills":
			_stills()
		"debug":
			_debug_still()
		"hash":
			_setup_stage(Vector3(4.6, 2.6, 7.6), Vector3(0, 1.3, 0))
			_hash_only()
		_:
			_setup_stage(Vector3(4.6, 2.6, 7.6), Vector3(0, 1.3, 0))
			_bench()

func _setup_stage(cam_pos: Vector3, cam_target: Vector3) -> Camera3D:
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
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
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
	ground.position = Vector3(0, -0.1, 0)
	add_child(ground)
	_flash = OmniLight3D.new()
	_flash.light_energy = 0.0
	_flash.omni_range = 9.0
	add_child(_flash)
	var cam := Camera3D.new()
	cam.position = cam_pos
	add_child(cam)
	cam.look_at(cam_target)
	cam.make_current()
	return cam

func _move_cam(cam: Camera3D, pos: Vector3, target: Vector3) -> void:
	cam.position = pos
	cam.look_at(target)

## 经游戏现成 EventBus.explosion 入口引爆（设备规格先登记）
func _emit(wall: Node3D, pos: Vector3, spec: Dictionary) -> Dictionary:
	wall.arm_next_blast(spec)
	var us0 := Time.get_ticks_usec()
	EventBus.explosion.emit(pos, false)
	var ev: Dictionary = wall.blast_events[wall.blast_events.size() - 1]
	return {"emit_us": Time.get_ticks_usec() - us0, "event": ev}

func _settle(wall: Node3D, ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		wall.settle_step()

func _charge_visual(pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.26, 0.18, 0.07)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.15, 0.13)
	mi.material_override = m
	mi.position = pos + Vector3(0, 0, 0.05)
	add_child(mi)
	return mi

func _grenade_visual(pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.065
	sm.height = 0.13
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.32, 0.18)
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi

func _do_flash(pos: Vector3) -> void:
	_flash.position = pos + Vector3(0, 0.2, 0.4)
	_flash.light_energy = 6.0
	_flash_t = 7

# ---------- 洞口指标（沿 v2 口径：缺失片连通簇，材料覆盖
# 多边形逐行扫描；本版 poly 本就零收缩、无 tile 之分） ----------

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

func _hole_metrics(wall: Node3D) -> Dictionary:
	var missing := {}
	for id in wall.missing_ids():
		missing[id] = true
	var adj := {}
	for k in wall.bonds.keys():
		var bd: Dictionary = wall.bonds[k]
		var a := int(bd["a"])
		var b := int(bd["b"])
		if not adj.has(a):
			adj[a] = {}
		if not adj.has(b):
			adj[b] = {}
		adj[a][b] = float(bd["strength"])
		adj[b][a] = float(bd["strength"])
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
		area_sum += float(rec["area"])
		areas["%.3f" % float(rec["area"])] = true
		if bool(rec["ground_anchor"]):
			touches_ground = true
		for p in rec["abs_poly"]:
			var pv: Vector2 = p
			lo.x = minf(lo.x, pv.x - 3.0)
			lo.y = minf(lo.y, pv.y)
			hi.x = maxf(hi.x, pv.x - 3.0)
			hi.y = maxf(hi.y, pv.y)
		var poly: Array = rec["abs_poly"]
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			perim += a.distance_to(b)
	var intra := 0.0
	for id in comp:
		for nb in adj.get(id, {}).keys():
			if inset.has(nb) and int(nb) > id:
				intra += float(adj[id][nb])
	# 轮廓周长 = 逐边周长和 - 2×簇内共享边长（共享边从几何
	# 另算：键 strength 是 tower 的相对量 sqrt(min area)，
	# 不是边长）
	var shared_len := 0.0
	for id in comp:
		var pa: Array = wall.shards[id]["abs_poly"]
		for nb in adj.get(id, {}).keys():
			if not inset.has(nb) or int(nb) <= id:
				continue
			var pb: Array = wall.shards[int(nb)]["abs_poly"]
			shared_len += _shared_edge_len(pa, pb)
	var outline := perim - 2.0 * shared_len
	var polys: Array = []
	for id in comp:
		var shifted: Array = []
		for p in wall.shards[id]["abs_poly"]:
			var pv: Vector2 = p
			shifted.append(Vector2(pv.x - 3.0, pv.y))
		polys.append(shifted)
	var steps := 0
	var prev: Array = []
	var pass_h := 0.0
	var width_at_1m := 0.0
	var row := 0.025
	while row < 3.0:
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
			if best >= 0.9 and absf(row - 0.025 - pass_h) < 0.06:
				pass_h = row + 0.025
			if absf(row - 1.0) < 0.026:
				width_at_1m = best
		row += 0.05
	var iso := 0.0
	if area_sum > 0.0:
		iso = outline / (2.0 * sqrt(PI * area_sum))
	return {"members": comp.size(), "distinct_areas": areas.size(),
		"area_sum": area_sum, "outline_perim": outline,
		"isoperimetric": iso, "steps": steps,
		"touches_ground": touches_ground,
		"passable_height": pass_h, "width_at_1m": width_at_1m,
		"members_list": comp}

func _shared_edge_len(pa: Array, pb: Array) -> float:
	# 共线边段重叠长度（与 gen_breach_wall 的 shared_edge 同法）
	var total := 0.0
	for i in pa.size():
		var a1: Vector2 = pa[i]
		var a2: Vector2 = pa[(i + 1) % pa.size()]
		var av := a2 - a1
		var la := av.length()
		if la < 1e-9:
			continue
		var u := av / la
		for j in pb.size():
			var b1: Vector2 = pb[j]
			var b2: Vector2 = pb[(j + 1) % pb.size()]
			var d1 := absf((b1 - a1).cross(u))
			var d2 := absf((b2 - a1).cross(u))
			# 共线容差 2e-4：生成数据坐标保留 4 位小数（0.1 mm
			# 量化），容差须大于量化误差、又远小于发丝缝尺度
			if d1 > 2e-4 or d2 > 2e-4:
				continue
			var t1 := (b1 - a1).dot(u)
			var t2 := (b2 - a1).dot(u)
			var lo2 := maxf(0.0, minf(t1, t2))
			var hi2 := minf(la, maxf(t1, t2))
			if hi2 > lo2:
				total += hi2 - lo2
	return total

func _vel_stats(wall: Node3D) -> Dictionary:
	var back := 0
	var tot := 0
	for ev in wall.detach_events:
		tot += 1
		if (ev["vel"] as Vector3).z < 0.0:
			back += 1
	var moved_back := 0
	var moved_tot := 0
	for id in wall.missing_ids():
		var rec: Dictionary = wall.shards[id]
		if rec["body"] == null:
			continue
		moved_tot += 1
		var z := (rec["body"] as Node3D).global_position.z
		if z < float(rec["rest_pos"].z) - 0.05:
			moved_back += 1
	return {"release_back": back, "release_total": tot,
		"resting_back": moved_back, "resting_total": moved_tot}

# ---------- 模式 ----------

func _bench() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	await get_tree().physics_frame
	var r1 := _emit(wall, C4_POS, C4_SPEC)
	await _settle(wall, 1500)
	print("BLASTBENCH c4_emit=", r1)
	print("BLASTBENCH c4_metrics=", _hole_metrics(wall))
	print("BLASTBENCH c4_vel_stats=", _vel_stats(wall))
	print("BLASTBENCH c4_ledger=", wall.ledger())
	print("BLASTBENCH c4_columns=", wall.column_ledger())
	print("BLASTBENCH c4_hash=", wall.state_hash())
	remove_child(wall)
	wall.queue_free()
	for i in 3:
		await get_tree().physics_frame
	var wall2: Node3D = Wall.new()
	add_child(wall2)
	wall2.build()
	await get_tree().physics_frame
	var r2 := _emit(wall2, GRENADE_POS, GRENADE_SPEC)
	await _settle(wall2, 1500)
	print("BLASTBENCH grenade_emit=", r2)
	print("BLASTBENCH grenade_metrics=", _hole_metrics(wall2))
	print("BLASTBENCH grenade_vel_stats=", _vel_stats(wall2))
	print("BLASTBENCH grenade_ledger=", wall2.ledger())
	print("BLASTBENCH grenade_columns=", wall2.column_ledger())
	get_tree().quit()

func _hash_only() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	await get_tree().physics_frame
	_emit(wall, C4_POS, C4_SPEC)
	await _settle(wall, 1500)
	print("BLASTHASH ", wall.state_hash(), " ledger=", wall.ledger())
	get_tree().quit()

func _capture() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	DirAccess.make_dir_recursive_absolute(_outdir)
	var charge := _charge_visual(C4_POS)
	var gren: MeshInstance3D = null
	var frame := 0
	while frame < _frames:
		await RenderingServer.frame_post_draw
		if frame == 120:
			charge.visible = false
			_do_flash(C4_POS)
			_emit(wall, C4_POS, C4_SPEC)
		if frame == 560:
			gren = _grenade_visual(GRENADE_POS2)
		if frame == 640:
			if gren != null:
				gren.visible = false
			_do_flash(GRENADE_POS2)
			_emit(wall, GRENADE_POS2, GRENADE_SPEC)
		if _flash_t > 0:
			_flash_t -= 1
			if _flash_t == 0:
				_flash.light_energy = 0.0
		wall.settle_step()
		var img := get_viewport().get_texture().get_image()
		img.save_png(_outdir + "/frame_%04d.png" % frame)
		frame += 1
	print("BLASTCAPTURE frames=", frame, " ledger=", wall.ledger(),
		" columns=", wall.column_ledger())
	get_tree().quit()

func _debug_still() -> void:
	DirAccess.make_dir_recursive_absolute(_outdir)
	_setup_stage(Vector3(0.6, 1.5, 3.6), Vector3(0, 1.25, 0))
	var wall: Node3D = Wall.new()
	wall.debug_dump_skin = true
	add_child(wall)
	wall.build()
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		_outdir + "/debug_withsides.png")
	# 倾倒皮肤网格中所有非法线朝向（非 ±Z）的三角形质心，
	# 定位亮片来源（应只有外边界/洞 rim 的侧面）
	var mesh := wall._skin_mi.mesh as ArrayMesh
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var stray: Array = []
	for t in range(0, verts.size(), 3):
		var nrm: Vector3 = norms[t]
		if absf(nrm.z) < 0.99:
			var c := (verts[t] + verts[t + 1] + verts[t + 2]) / 3.0
			stray.append([c, nrm])
	# 逐片核对 _frag_arrays 的侧面门控 + 皮肤总三角形数对账
	var polys2: Array = []
	for id in wall.shards.keys():
		polys2.append(wall.shards[id]["abs_poly"])
	var expect_tris := 0
	for id in wall.shards.keys():
		var rec: Dictionary = wall.shards[id]
		var oe: Dictionary = wall._open_edges(rec, polys2)
		var a1: Dictionary = wall._frag_arrays(rec, true, oe)
		var np := (rec["data"]["poly"] as Array).size()
		var side_tris := (a1["verts"] as PackedVector3Array).size() / 3 \
			- 2 * (np - 2)
		expect_tris += 2 * (np - 2) + side_tris
		if side_tris != oe.size() * 2:
			print("BLASTDEBUG GATE MISMATCH frag=", id, " open=", oe.keys(),
				" side_tris=", side_tris)
	print("BLASTDEBUG expect_tris=", expect_tris,
		" mesh_tris=", verts.size() / 3)
	print("BLASTDEBUG stray_side_tris=", stray.size())
	for s in stray:
		print("BLASTDEBUG tri c=", s[0], " n=", s[1])
	wall.debug_no_skin_sides = true
	wall._rebuild_skin()
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		_outdir + "/debug_nosides.png")
	print("BLASTDEBUG done")
	get_tree().quit()

func _stills() -> void:
	DirAccess.make_dir_recursive_absolute(_outdir)
	var cam := _setup_stage(Vector3(0.6, 1.5, 3.6), Vector3(0, 1.25, 0))
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		_outdir + "/wall_before.png")
	var led_c4: Dictionary = {}
	_emit(wall, C4_POS, C4_SPEC)
	await _settle(wall, 300)
	led_c4 = wall.ledger()
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		_outdir + "/hole_c4.png")
	remove_child(wall)
	wall.queue_free()
	for i in 3:
		await get_tree().physics_frame
	var wall2: Node3D = Wall.new()
	add_child(wall2)
	wall2.build()
	_move_cam(cam, Vector3(0.9, 0.85, 2.6), Vector3(0.3, 0.55, 0))
	_grenade_visual(GRENADE_POS)
	_emit(wall2, GRENADE_POS, GRENADE_SPEC)
	await _settle(wall2, 300)
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(
		_outdir + "/grenade.png")
	print("BLASTSTILLS done c4_ledger=", led_c4,
		" grenade_ledger=", wall2.ledger())
	get_tree().quit()
