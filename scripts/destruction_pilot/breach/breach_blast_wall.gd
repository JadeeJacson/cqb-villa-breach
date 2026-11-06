extends Node3D

## 开洞原型 v3：tower 同源墙（用户否决 v2 后重做）。
##
## v2 被否决的原因：生成器沿用 debris 的 1.2 cm 收缩缝，82 片
## 各带独立网格 + 分档色差，站立时满墙裂缝像马赛克。本版三改：
## 1. 数据同源 + 零收缩：blast_wall_data.json 由
##    tools/gen_blast_wall.py 用 tower 的 gen_fragments 口径
##    生成（整面 Voronoi、spacing 1.08、材料读 data/materials
##    .json 的 infill_masonry / frame_concrete），碎片 poly
##    不收缩，相邻片共边贴合、面积守恒。
## 2. 站立表示 = 单一静态体：未受损/未脱落碎片只以「一个
##    StaticBody（逐片凸形状）+ 一张整墙合并网格（一材质、
##    UV 按世界坐标连续）」存在，碎片本身不参与物理、没有
##    独立网格与色差——静止画面里不存在碎片边界。碎片只有
##    在脱落瞬间才由本类生成动态刚体（body_manager 的化身
##    口径：判定/账目一直在，刚体按需生成）。
## 3. 爆破走 tower 同一路：结算公式逐字对应 tower_driver
##    ._blast_shards——半径内碎片按 falloff=clamp(1.15-d/R,
##    0.3, 1.0) 衰减，速度 =(in_dir + radial_h×0.6 + up×0.32)
##    归一化 × 6.5 × falloff 直接释放；释放片的键随之断裂，
##    其后做锚定级联（失锚片脱落）。没有第二套爆破公式，
##    C4 与手雷只是同一入口的两个设备规格（半径/爆心不同）。
##
## 柱：墙两端是 tower 角柱同款长件（0.45 m 截面、整高一件、
## frame_concrete、capacity 450 kN），与墙片同 fragments/
## bonds 账，不是另设的锁定件；柱以静态体在位，爆破账记
## 其爆心距与暴露 falloff，脱落阈 = 进入 tower 柱杀伤核
## （falloff ≥ 1.0，即 d ≤ 0.15R）——本轮两发均未触及。
##
## 爆炸入口：订阅游戏 EventBus.explosion（与 tower 试点同一
## 正式集成点）。EventBus 只带爆心，设备规格由投放方在 emit
## 前 arm_next_blast 登记（游戏内各消费方按 kind 读
## ThrowableData 是同一模式）；未登记时用 tower 外部爆破
## 缺省口径（R=3.0）。

const DATA_PATH := "res://scripts/destruction_pilot/breach/blast_wall_data.json"
const MAT_PATH := "res://scripts/destruction_pilot/data/materials.json"
const TOWER_BLAST_SPEED := 6.5   # tower_driver._blast_shards base_speed
const SETTLE_VEL := 0.30
const SETTLE_TICKS := 90

var shards := {}        # id -> {data, abs_poly, rest_pos, area, mass, state, body, ground_anchor}
var columns := {}       # id -> {body, rest_pos, exposure, detached, last_d}
var bonds := {}         # "a|b" -> {a, b, strength, broken}
var _adj := {}          # id -> Array of [nbr_id, key]
var detach_events: Array = []
var blast_events: Array = []
var _mat_wall: Material
var _mat_col: Material
var _thick := 0.2
var _skin_body: StaticBody3D = null
var _skin_mi: MeshInstance3D = null
var _pending_spec := {}
var _settle_streak := {}
## 诊断开关：true 时皮肤不生成任何侧面（定位漏光来源用）
var debug_no_skin_sides := false
## 诊断开关：true 时 _rebuild_skin 打印每片的开边判定
var debug_dump_skin := false

func _key(a: int, b: int) -> String:
	return "%d|%d" % [mini(a, b), maxi(a, b)]

func build() -> void:
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(DATA_PATH))
	var mats: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(MAT_PATH))["materials"]
	_thick = float(data["meta"]["wall_thickness"])
	_mat_wall = _make_mat(mats["infill_masonry"]["color_base"])
	_mat_col = _make_mat(mats["frame_concrete"]["color_base"])
	for f in data["fragments"]:
		var id := int(f["id"])
		if String(f["kind"]) == "column":
			_build_column(id, f)
			continue
		var cen := Vector2(float(f["centroid"][0]), float(f["centroid"][1]))
		var abs_poly: Array = []
		for p in f["poly"]:
			abs_poly.append(cen + Vector2(float(p[0]), float(p[1])))
		var rp := Vector3(float(f["rest_pos"][0]), float(f["rest_pos"][1]),
			float(f["rest_pos"][2]))
		shards[id] = {"data": f, "abs_poly": abs_poly, "rest_pos": rp,
			"area": float(f["area"]), "mass": float(f["mass"]),
			"state": "structure", "body": null,
			"ground_anchor": (f.get("anchors", {}) as Dictionary).has("ground")}
	for b in data["bonds"]:
		var a := int(b[0])
		var bb := int(b[1])
		var k := _key(a, bb)
		bonds[k] = {"a": a, "b": bb, "strength": float(b[2]), "broken": false}
		if not _adj.has(a):
			_adj[a] = []
		if not _adj.has(bb):
			_adj[bb] = []
		_adj[a].append([bb, k])
		_adj[bb].append([a, k])
	_rebuild_skin()
	EventBus.explosion.connect(_on_eventbus_explosion)

func _make_mat(color_base: Array) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(float(color_base[0]), float(color_base[1]),
		float(color_base[2]))
	m.roughness = 0.95
	return m

func _build_column(id: int, f: Dictionary) -> void:
	var size := Vector3(float(f["size"][0]), float(f["size"][1]),
		float(f["size"][2]))
	var rp := Vector3(float(f["rest_pos"][0]), float(f["rest_pos"][1]),
		float(f["rest_pos"][2]))
	var body := StaticBody3D.new()
	body.position = rp
	body.collision_layer = 1
	body.set_meta("column_id", id)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat_col
	mi.mesh = bm
	body.add_child(mi)
	add_child(body)
	columns[id] = {"body": body, "rest_pos": rp, "exposure": 0.0,
		"detached": false, "last_d": -1.0,
		"capacity_kN": 450.0, "section_m": float(f["size"][0])}

# ---------- 碎片几何（tower _fragment_geometry 同法：前/后扇形
# + 侧面四边形，逐面平直法线；UV 按墙面世界坐标投影，跨片
# 连续——整墙合并网格与单片网格共用同一套数组生成） ----------

func _frag_arrays(rec: Dictionary, with_sides: bool = true,
		open_edges: Dictionary = {}) -> Dictionary:
	var rp: Vector3 = rec["rest_pos"]
	var front: Array = []
	var back: Array = []
	for p in rec["data"]["poly"]:
		var pv := Vector2(float(p[0]), float(p[1]))
		front.append(Vector3(rp.x + pv.x, rp.y + pv.y, _thick * 0.5))
		back.append(Vector3(rp.x + pv.x, rp.y + pv.y, -_thick * 0.5))
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var np := front.size()
	for i in range(1, np - 1):
		_add_tri(v, n, uv, front[0], front[i], front[i + 1])
	for i in range(1, np - 1):
		_add_tri(v, n, uv, back[0], back[i + 1], back[i])
	if with_sides:
		for i in range(np):
			var j := (i + 1) % np
			# 侧面门控：open_edges 为权威清单（可为空 = 无侧
			# 面）；整片口径（脱落刚体）由调用方传 {-2: true}
			# 表示全开。注意空字典不是「全开」——无开边的
			# 碎片传的正是空字典（v3 首跑亮片 bug 的根源）。
			if not open_edges.has(i) and not open_edges.has(-2):
				continue
			_add_tri(v, n, uv, front[i], front[j], back[j])
			_add_tri(v, n, uv, front[i], back[j], back[i])
	var cpts := PackedVector3Array()
	for p in front:
		cpts.append(p - rp)
	for p in back:
		cpts.append(p - rp)
	return {"verts": v, "norms": n, "uvs": uv, "cpts": cpts}

func _add_tri(v: PackedVector3Array, n: PackedVector3Array,
		uv: PackedVector2Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length() < 1e-12:
		nrm = Vector3(0, 0, 1)
	else:
		nrm = nrm.normalized()
	for p in [a, b, c]:
		v.append(p)
		n.append(nrm)
		uv.append(Vector2((p.x + 3.0) / 6.0, p.y / 3.0))

func _frag_mesh(rec: Dictionary) -> ArrayMesh:
	var arrs := _frag_arrays(rec, true, {-2: true})
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = arrs["verts"]
	arr[Mesh.ARRAY_NORMAL] = arrs["norms"]
	arr[Mesh.ARRAY_TEX_UV] = arrs["uvs"]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, _mat_wall)
	return mesh

## 开边判定（皮肤侧面生成用）：碎片第 i 条边之外（沿二维外
## 法向偏移 1 cm）若不落在任何 structure 碎片内，则该边是
## 开边——墙外边界或洞口 rim，生成侧面作内衬/外缘；内部共
## 边不开，避免共面侧壁经像素发丝漏光显出假裂缝。
func _open_edges(rec: Dictionary, structure_polys: Array) -> Dictionary:
	var poly: Array = rec["abs_poly"]
	var out := {}
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var e := b - a
		if e.length() < 1e-9:
			continue
		var nrm := Vector2(e.y, -e.x).normalized()
		# abs_poly 为 CCW（生成器保证），外法向取 (e.y,-e.x)；
		# 若该方向指向碎片内部（质心在该侧）则取反
		var cen := Vector2(float(rec["data"]["centroid"][0]),
			float(rec["data"]["centroid"][1]))
		if (cen - a).dot(nrm) > 0.0:
			nrm = -nrm
		var probe := (a + b) * 0.5 + nrm * 0.01
		var covered := false
		for sp in structure_polys:
			if _in_convex(sp, probe):
				covered = true
				break
		if not covered:
			out[i] = true
	return out

func _in_convex(poly: Array, p: Vector2) -> bool:
	var sign := 0
	for i in range(poly.size()):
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

## 单一静态表示重建：一个 StaticBody（全部 structure 碎片的
## 凸形状）+ 一张整墙合并网格。事件后调用，先建后换。
func _rebuild_skin() -> void:
	if _skin_body != null:
		_skin_body.queue_free()
		_skin_body = null
	if _skin_mi != null:
		_skin_mi.queue_free()
		_skin_mi = null
	_skin_body = StaticBody3D.new()
	_skin_body.name = "WallSkin"
	_skin_body.collision_layer = 1
	_skin_body.set_meta("wall_skin", true)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var structure_polys: Array = []
	for id in shards.keys():
		if String(shards[id]["state"]) == "structure":
			structure_polys.append(shards[id]["abs_poly"])
	for id in shards.keys():
		var rec: Dictionary = shards[id]
		if String(rec["state"]) != "structure":
			continue
		var open_edges := _open_edges(rec, structure_polys)
		if debug_dump_skin:
			print("SKINDUMP frag=", id, " open=", open_edges.keys(),
				" state=", String(rec["state"]))
		if debug_no_skin_sides:
			open_edges = {-1: true}   # 非空且无有效边号 = 全关
		var arrs := _frag_arrays(rec, true, open_edges)
		verts.append_array(arrs["verts"])
		norms.append_array(arrs["norms"])
		uvs.append_array(arrs["uvs"])
		var shape := CollisionShape3D.new()
		var conv := ConvexPolygonShape3D.new()
		conv.points = arrs["cpts"]
		shape.shape = conv
		shape.position = rec["rest_pos"]
		_skin_body.add_child(shape)
	add_child(_skin_body)
	if verts.size() > 0:
		var mesh := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, _mat_wall)
		_skin_mi = MeshInstance3D.new()
		_skin_mi.mesh = mesh
		add_child(_skin_mi)

# ---------- 爆破（tower _blast_shards 同一路） ----------

func arm_next_blast(spec: Dictionary) -> void:
	_pending_spec = spec.duplicate()

func _on_eventbus_explosion(pos: Vector3, is_flash: bool) -> void:
	if is_flash:
		return
	var spec := _pending_spec
	if spec.is_empty():
		spec = {"source": "eventbus_default", "radius": 3.0,
			"in_dir": Vector3(0, 0, -1)}
	_pending_spec = {}
	apply_blast(pos, spec)

func apply_blast(center_global: Vector3, spec: Dictionary) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	var center := to_local(center_global)
	var radius := float(spec.get("radius", 3.0))
	var in_dir: Vector3 = spec.get("in_dir", Vector3(0, 0, -1))
	var source := String(spec.get("source", "?"))
	var direct: Array = []
	for id in shards.keys():
		var rec: Dictionary = shards[id]
		if String(rec["state"]) != "structure":
			continue
		var rp: Vector3 = rec["rest_pos"]
		var d := rp.distance_to(center)
		if d > radius:
			continue
		var falloff := clampf(1.15 - d / radius, 0.3, 1.0)
		var radial: Vector3 = rp - center
		radial.y = 0.0
		radial = radial.normalized() if radial.length() > 0.05 else Vector3.ZERO
		var vel := (in_dir + radial * 0.6 + Vector3.UP * 0.32).normalized() \
			* TOWER_BLAST_SPEED * falloff
		direct.append([id, vel])
	var broken0 := _broken_bond_count()
	for pair in direct:
		_detach(int(pair[0]), pair[1], source)
	# 锚定级联：失锚片（无未断键路径到 ground 锚/柱）脱落
	var cascade: Array = []
	var anchored := _anchored_set()
	for id in shards.keys():
		if String(shards[id]["state"]) == "structure" and not anchored.has(id):
			cascade.append(id)
	for id in cascade:
		_detach(id, in_dir * 1.2 + Vector3.UP * 0.3, "anchor_loss")
	# 柱账：爆心距 + 暴露（falloff 口径同上）
	for cid in columns.keys():
		var crec: Dictionary = columns[cid]
		var d: float = (crec["rest_pos"] as Vector3).distance_to(center)
		crec["last_d"] = d
		if d <= radius:
			crec["exposure"] = maxf(float(crec["exposure"]),
				clampf(1.15 - d / radius, 0.3, 1.0))
	_rebuild_skin()
	var ev := {"source": source, "center": center, "radius": radius,
		"direct_ids": direct.map(func(p: Array) -> int: return int(p[0])),
		"cascade_ids": cascade,
		"bonds_broken": _broken_bond_count() - broken0,
		"us": Time.get_ticks_usec() - us0}
	blast_events.append(ev)
	return ev

func _broken_bond_count() -> int:
	var n := 0
	for k in bonds.keys():
		if bool(bonds[k]["broken"]):
			n += 1
	return n

func _anchored_set() -> Dictionary:
	var seen := {}
	var queue: Array = []
	for id in shards.keys():
		var rec: Dictionary = shards[id]
		if String(rec["state"]) != "structure":
			continue
		if bool(rec["ground_anchor"]):
			seen[id] = true
			queue.append(id)
			continue
		for pair in _adj.get(id, []):
			if columns.has(int(pair[0])) and not bool(bonds[pair[1]]["broken"]):
				seen[id] = true
				queue.append(id)
				break
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		for pair in _adj.get(cur, []):
			var nid: int = pair[0]
			if seen.has(nid) or not shards.has(nid):
				continue
			if String(shards[nid]["state"]) != "structure":
				continue
			if bool(bonds[pair[1]]["broken"]):
				continue
			seen[nid] = true
			queue.append(nid)
	return seen

func _detach(id: int, vel: Vector3, cause: String) -> void:
	var rec: Dictionary = shards[id]
	if String(rec["state"]) != "structure":
		return
	rec["state"] = "detached"
	for pair in _adj.get(id, []):
		bonds[pair[1]]["broken"] = true
	var rb := RigidBody3D.new()
	rb.mass = float(rec["mass"])
	rb.can_sleep = true
	rb.collision_layer = 2
	rb.collision_mask = 3
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	rb.set_meta("shard_id", id)
	var mi := MeshInstance3D.new()
	mi.mesh = _frag_mesh(rec)
	rb.add_child(mi)
	var shape := CollisionShape3D.new()
	var conv := ConvexPolygonShape3D.new()
	conv.points = _frag_arrays(rec, true, {-2: true})["cpts"]
	shape.shape = conv
	rb.add_child(shape)
	rb.position = rec["rest_pos"]
	add_child(rb)
	rb.freeze = false
	rb.sleeping = false
	rb.linear_velocity = vel
	rec["body"] = rb
	_settle_streak[id] = 0
	detach_events.append({"id": id, "cause": cause, "vel": vel})

## 落定静态化（通用规则，与 v2 同口径）：线/角速度持续低于
## 0.30 m/s 达 90 tick 即 freeze。
func settle_step() -> void:
	for id in shards.keys():
		var rec: Dictionary = shards[id]
		if String(rec["state"]) != "detached":
			continue
		var rb := rec["body"] as RigidBody3D
		if rb == null:
			continue
		if rb.sleeping or (rb.linear_velocity.length() < SETTLE_VEL
				and rb.angular_velocity.length() < SETTLE_VEL):
			_settle_streak[id] = int(_settle_streak.get(id, 0)) + 1
			if int(_settle_streak[id]) >= SETTLE_TICKS:
				rb.freeze = true
				rec["state"] = "settled"
		else:
			_settle_streak[id] = 0

func ledger() -> Dictionary:
	var counts := {"structure": 0, "detached": 0, "settled": 0}
	for id in shards.keys():
		counts[String(shards[id]["state"])] += 1
	counts["wall_total"] = shards.size()
	counts["bonds_total"] = bonds.size()
	counts["bonds_broken"] = _broken_bond_count()
	return counts

func column_ledger() -> Array:
	var out: Array = []
	var ids := columns.keys()
	ids.sort()
	for cid in ids:
		var crec: Dictionary = columns[cid]
		var p: Vector3 = (crec["body"] as Node3D).global_position
		out.append({"id": cid, "pos": p, "rest_pos": crec["rest_pos"],
			"exposure": crec["exposure"], "last_blast_d": crec["last_d"],
			"detached": crec["detached"],
			"capacity_kN": crec["capacity_kN"]})
	return out

func missing_ids() -> Array:
	var out: Array = []
	for id in shards.keys():
		if String(shards[id]["state"]) != "structure":
			out.append(id)
	return out

## 终局状态哈希（FNV-1a，碎片状态 + 落点 cm；跨进程比对）
func state_hash() -> String:
	var ids := shards.keys()
	ids.sort()
	var h := 2166136261
	for id in ids:
		var rec: Dictionary = shards[id]
		var p: Vector3 = rec["rest_pos"]
		if rec["body"] != null:
			p = (rec["body"] as Node3D).global_position
		var s := "%d:%s:%d,%d,%d;" % [id, String(rec["state"]),
			int(round(p.x * 100.0)), int(round(p.y * 100.0)),
			int(round(p.z * 100.0))]
		for i in s.length():
			h = (h ^ s.unicode_at(i)) * 16777619 & 0xFFFFFFFF
	return "%08x" % h
