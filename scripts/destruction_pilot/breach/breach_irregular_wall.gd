extends Node3D

## R19 返工：不规则破洞墙（与 tower 墙体同构）。
## 整面墙（6.0 x 3.0 m、厚 0.18 m、infill_masonry）由生成器
## gen_breach_wall.py 做二维 Voronoi 碎成 82 片不规则棱柱碎片
## （数据 breach_wall_data.json），碎片间键账沿 spike bond_graph
## 口径：键强 = 共享边长，键 hp = 共享边长 x BOND_HP_PER_M；
## 贴墙界碎片带锚键（底 -> ground、左右/顶 -> frame 锁定框架）。
##
## 规则只有两条（与 R19 面板版同哲学，洞形不预设）：
## 1. 碎片受击累积直击损伤，达本体断裂阈（按面积标定）则其全部
##    键清零；键受相邻碎片受击/爆破的连带损伤，hp <= 0 即断。
## 2. 唯一脱落规则 = 碎片与锚点（frame/ground）之间不存在未断键
##    路径（BFS 连通判定）时脱落。洞的形状由实际断裂长出，
##    代码里没有任何洞形掩膜。
## 整栋命运判定在本原型关闭；锁定框架是锚点本体、任何入口对
## 其伤害恒为 0 并计数。全部判定确定性（无 RNG），同输入同终局。
##
## 爆点冲量口径沿 R19 适配账：直接叠加速度（Δv=J/m），不用
## apply_central_impulse（对同帧新生刚体放大 ~55x）。

const DATA_PATH := "res://scripts/destruction_pilot/breach/breach_wall_data.json"
const PELLET_DIRECT := 24.0       # 每弹丸直击损伤
const PELLET_BOND := 16.0         # 每弹丸连带键损伤（命中片的全部键）
const BREAK_BASE := 100.0         # 本体断裂阈：面积 0.22 m^2 的片 = 此值
const BREAK_REF_AREA := 0.22
const SETTLE_VEL := 0.30          # 落定判据：线/角速度持续低于此值
const SETTLE_TICKS := 90          # 持续 tick 数（1.5 s）后 freeze

var shards := {}        # id(int) -> {mi, body, state, direct_dmg, poly, centroid, area, mass, perimeter, break_hp, anchors}
var bonds := {}         # "a|b" -> {hp, len}（a<b，碎片-碎片）
var anchor_bonds := {}  # id -> {"ground": hp, "frame": hp}
var _adj := {}          # id -> Array of [邻片 id, 键 key]（build 时预建）
var _bond_keys_of := {} # id -> Array of 键 key（build 时预建）
var locked_hits := 0
var locked_damage := 0.0
var detach_events: Array = []
var _settle_streak := {}
var _mats: Array = []   # shade 分档材质（infill_masonry 色基）

func _key(a: int, b: int) -> String:
	return "%d|%d" % [mini(a, b), maxi(a, b)]

func build() -> void:
	var text := FileAccess.get_file_as_string(DATA_PATH)
	var data: Dictionary = JSON.parse_string(text)
	var meta: Dictionary = data["meta"]
	var thick := float(meta["thickness"])
	var base := Color(0.78, 0.76, 0.72)
	for i in 4:
		var m := StandardMaterial3D.new()
		var f := 0.90 + 0.06 * float(i)
		m.albedo_color = Color(base.r * f, base.g * f, base.b * f)
		_mats.append(m)
	var mat_lock := StandardMaterial3D.new()
	mat_lock.albedo_color = Color(0.30, 0.30, 0.33)
	# 锁定框架（与 R19 同构型：2 立柱 + 顶梁 + 地基条，StaticBody 锚点）
	_add_locked(Vector3(-3.15, 1.5, 0), Vector3(0.3, 3.0, 0.34), mat_lock, "column")
	_add_locked(Vector3(3.15, 1.5, 0), Vector3(0.3, 3.0, 0.34), mat_lock, "column")
	_add_locked(Vector3(0, 3.15, 0), Vector3(6.6, 0.3, 0.34), mat_lock, "beam")
	_add_locked(Vector3(0, -0.1, 0), Vector3(6.6, 0.2, 0.5), mat_lock, "foundation")
	var hp_per_m := float(meta["bond_hp_per_m"])
	for s in data["shards"]:
		var id := int(s["id"])
		var poly: Array = []
		for p in s["poly"]:
			poly.append(Vector2(float(p[0]), float(p[1])))
		var tile: Array = []
		for p in s["tile_poly"]:
			tile.append(Vector2(float(p[0]), float(p[1])))
		var cen := Vector2(float(s["centroid"][0]), float(s["centroid"][1]))
		var area := float(s["area"])
		var geo := _prism_geometry(poly, cen, thick)
		var body := StaticBody3D.new()
		body.position = Vector3(cen.x, cen.y, 0)
		body.set_meta("shard_id", id)
		var shape := CollisionShape3D.new()
		var conv := ConvexPolygonShape3D.new()
		conv.points = geo[1]
		shape.shape = conv
		body.add_child(shape)
		var mi := MeshInstance3D.new()
		mi.mesh = geo[0]
		mi.material_override = _mats[mini(3, int(float(s["shade"]) * 4.0))]
		body.add_child(mi)
		add_child(body)
		var anch: Dictionary = {}
		for k in (s["anchors"] as Dictionary).keys():
			anch[k] = float(s["anchors"][k]) * hp_per_m
		anchor_bonds[id] = anch
		shards[id] = {"mi": mi, "body": body, "state": "intact",
			"direct_dmg": 0.0, "poly": poly, "tile": tile, "centroid": cen,
			"area": area, "mass": float(s["mass"]),
			"perimeter": float(s["perimeter"]),
			"break_hp": BREAK_BASE * sqrt(area / BREAK_REF_AREA)}
	for b in data["bonds"]:
		bonds[_key(int(b[0]), int(b[1]))] = {
			"hp": float(b[2]) * hp_per_m, "len": float(b[2])}
	for k in bonds.keys():
		var parts: PackedStringArray = k.split("|")
		var a := int(parts[0])
		var b := int(parts[1])
		if not _adj.has(a):
			_adj[a] = []
		if not _adj.has(b):
			_adj[b] = []
		_adj[a].append([b, k])
		_adj[b].append([a, k])
		if not _bond_keys_of.has(a):
			_bond_keys_of[a] = []
		if not _bond_keys_of.has(b):
			_bond_keys_of[b] = []
		_bond_keys_of[a].append(k)
		_bond_keys_of[b].append(k)

## 棱柱几何：(u,v) 凸多边形（相对质心）沿 z 挤出 thick。
## 返回 [ArrayMesh, PackedVector3Array 凸包点]。三角化与 tower
## _wall_geometry 同法：前面扇形、后面反向扇形、侧面四边形，
## 法线逐面平直。
func _prism_geometry(poly_abs: Array, cen: Vector2, thick: float) -> Array:
	var rel: Array = []
	for p in poly_abs:
		rel.append((p as Vector2) - cen)
	var front: Array = []
	var back: Array = []
	for p in rel:
		front.append(Vector3(p.x, p.y, thick * 0.5))
		back.append(Vector3(p.x, p.y, -thick * 0.5))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var np := rel.size()
	for i in range(1, np - 1):
		_add_tri(verts, norms, front[0], front[i], front[i + 1])
	for i in range(1, np - 1):
		_add_tri(verts, norms, back[0], back[i + 1], back[i])
	for i in np:
		var j := (i + 1) % np
		_add_tri(verts, norms, front[i], front[j], back[j])
		_add_tri(verts, norms, front[i], back[j], back[i])
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var cpts := PackedVector3Array()
	for p in front:
		cpts.append(p)
	for p in back:
		cpts.append(p)
	return [mesh, cpts]

func _add_tri(v: PackedVector3Array, n: PackedVector3Array,
		a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length() < 1e-12:
		nrm = Vector3(0, 0, 1)
	else:
		nrm = nrm.normalized()
	v.append(a); v.append(b); v.append(c)
	n.append(nrm); n.append(nrm); n.append(nrm)

func _add_locked(pos: Vector3, size: Vector3, mat: Material, kind: String) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.set_meta("locked", kind)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)

func _zero_bonds_of(id: int) -> void:
	for k in _bond_keys_of.get(id, []):
		bonds[k]["hp"] = 0.0
	for name in anchor_bonds.get(id, {}).keys():
		anchor_bonds[id][name] = 0.0

func _damage_bonds_of(id: int, dmg: float) -> void:
	for k in _bond_keys_of.get(id, []):
		bonds[k]["hp"] = float(bonds[k]["hp"]) - dmg
	for name in anchor_bonds.get(id, {}).keys():
		anchor_bonds[id][name] = float(anchor_bonds[id][name]) - dmg

func _apply_direct(id: int, dmg: float) -> void:
	var rec: Dictionary = shards[id]
	rec["direct_dmg"] = float(rec["direct_dmg"]) + dmg
	if float(rec["direct_dmg"]) >= float(rec["break_hp"]):
		_zero_bonds_of(id)

## 锚定集：从一切带活锚键的 intact 碎片出发、沿未断键反向 BFS
## 可达的集合。集合外的 intact 碎片即失锚（锚定集内的到达路径
## 不会经过失锚片——经过即意味着那片也在集内，单次计算即完备，
## 不需要逐片 BFS 或不动点迭代）。
func _anchored_set() -> Dictionary:
	var seen := {}
	var queue: Array = []
	for id in shards.keys():
		if String(shards[id]["state"]) != "intact":
			continue
		for name in anchor_bonds.get(id, {}).keys():
			if float(anchor_bonds[id][name]) > 0.0:
				seen[id] = true
				queue.append(id)
				break
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		for pair in _adj.get(cur, []):
			var nid: int = pair[0]
			if seen.has(nid) or not shards.has(nid):
				continue
			if String(shards[nid]["state"]) != "intact":
				continue
			if float(bonds[pair[1]]["hp"]) <= 0.0:
				continue
			seen[nid] = true
			queue.append(nid)
	return seen

## 事件后连锁检查：锚定集外的 intact 碎片全部脱落
func _cascade(tick: int, cause: String) -> void:
	var anchored := _anchored_set()
	for id in shards.keys():
		if String(shards[id]["state"]) == "intact" and not anchored.has(id):
			_detach(id, tick, cause)

func _detach(id: int, tick: int, cause: String) -> void:
	var rec: Dictionary = shards[id]
	rec["state"] = "detached"
	_zero_bonds_of(id)
	var old_body: StaticBody3D = rec["body"]
	var xform := old_body.global_transform
	var mi: MeshInstance3D = rec["mi"]
	old_body.remove_child(mi)
	old_body.queue_free()
	var rb := RigidBody3D.new()
	rb.global_transform = xform
	rb.mass = float(rec["mass"])
	rb.set_meta("shard_id", id)
	var shape := CollisionShape3D.new()
	var conv := ConvexPolygonShape3D.new()
	var cpts := PackedVector3Array()
	var cen: Vector2 = rec["centroid"]
	for p in rec["poly"]:
		var rp: Vector2 = (p as Vector2) - cen
		cpts.append(Vector3(rp.x, rp.y, 0.09))
		cpts.append(Vector3(rp.x, rp.y, -0.09))
	conv.points = cpts
	shape.shape = conv
	rb.add_child(shape)
	rb.add_child(mi)
	add_child(rb)
	rec["body"] = rb
	detach_events.append({"tick": tick, "id": id, "cause": cause})
	_settle_streak[id] = 0

## 入口一·弹丸级：命中一片（射线解析在外部）。直击 + 全部键连带。
func apply_pellet(id: int, tick: int) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	if not shards.has(id) or String(shards[id]["state"]) != "intact":
		return {"result": "no_shard", "us": Time.get_ticks_usec() - us0}
	shards[id]["pellet_hits"] = int(shards[id].get("pellet_hits", 0)) + 1
	_damage_bonds_of(id, PELLET_BOND)
	_apply_direct(id, PELLET_DIRECT)
	var pre := detach_events.size()
	_cascade(tick, "pellet")
	return {"result": "pellet", "us": Time.get_ticks_usec() - us0,
		"new_detached": detach_events.size() - pre}

## 锁定件命中：伤害恒 0、只计数（账面证明）
func apply_locked_hit() -> Dictionary:
	var us0 := Time.get_ticks_usec()
	locked_hits += 1
	return {"result": "locked_immune", "us": Time.get_ticks_usec() - us0}

## 入口二：定向爆破件（球内碎片键/本体按距离衰减 + 脱落者径向速度）
func apply_blast(center: Vector3, radius: float, power: float, tick: int) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	var pre := detach_events.size()
	for id in shards.keys():
		var rec: Dictionary = shards[id]
		if String(rec["state"]) != "intact":
			continue
		var cen: Vector2 = rec["centroid"]
		var d := Vector3(cen.x, cen.y, 0).distance_to(center)
		if d > radius:
			continue
		var fall := clampf(1.0 - d / radius, 0.0, 1.0)
		_damage_bonds_of(id, power * fall)
		_apply_direct(id, power * 0.6 * fall)
	_cascade(tick, "blast")
	# 本爆点新脱落者补径向速度（Δv=J/m 口径，R19 适配账）
	for i in range(pre, detach_events.size()):
		var ev: Dictionary = detach_events[i]
		var rec2: Dictionary = shards[int(ev["id"])]
		var rb := rec2["body"] as RigidBody3D
		if rb != null:
			var dir: Vector3 = rb.global_position - center
			dir = dir.normalized() if dir.length() > 0.05 else Vector3(0, 0, 1)
			rb.linear_velocity += (dir * 130.0 + Vector3.UP * 20.0) / rb.mass
	return {"result": "blast", "us": Time.get_ticks_usec() - us0,
		"new_detached": detach_events.size() - pre}

## 落定静态化（通用规则，不针对单片）：线/角速度持续低于
## SETTLE_VEL 达 SETTLE_TICKS tick -> freeze。阈值取 0.30 m/s
## 是针对 R19 遗留形态的通用处置：斜倚墙根的碎片被承托后只剩
## 求解器蠕动量级（实测 0.297 m/s），持续 1.5 s 低于该值即视为
## 已被承托静止；真在空中的碎片不可能连续 90 tick 保持此低速。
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

func locked_intact() -> Dictionary:
	var n := 0
	for ch in get_children():
		if ch.has_meta("locked"):
			n += 1
	return {"count": n, "expected": 4, "damage": locked_damage,
		"hits_absorbed": locked_hits}

func ledger() -> Dictionary:
	var counts := {"intact": 0, "detached": 0, "settled": 0}
	for id in shards.keys():
		counts[String(shards[id]["state"])] += 1
	counts["total"] = shards.size()
	counts["locked_hits"] = locked_hits
	counts["locked_damage"] = locked_damage
	return counts

func missing_ids() -> Array:
	var out: Array = []
	for id in shards.keys():
		if String(shards[id]["state"]) != "intact":
			out.append(id)
	return out

## 终局状态哈希（FNV-1a over 排序后的碎片状态 + 落点 cm，R19 同口径）
func state_hash() -> String:
	var ids := shards.keys()
	ids.sort()
	var h := 2166136261
	for id in ids:
		var rec: Dictionary = shards[id]
		var p: Vector3 = (rec["body"] as Node3D).global_position
		var s := "%d:%s:%d,%d,%d;" % [id, String(rec["state"]),
			int(round(p.x * 100.0)), int(round(p.y * 100.0)),
			int(round(p.z * 100.0))]
		for i in s.length():
			h = (h ^ s.unicode_at(i)) * 16777619 & 0xFFFFFFFF
	return "%08x" % h
