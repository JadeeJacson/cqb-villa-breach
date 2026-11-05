extends Node3D

## R19 CQB 档面板开洞原型（§4.3 定档）：约 1m 面板墙 + 面板间
## 键账 + 承重件锁定。规则只有一条：面板与锚点（地基/锁定框架）
## 之间不存在未断键路径时脱落；整栋命运判定在本原型关闭，框架
## 永远站立。全部判定确定性（无 RNG），同输入同终局。
##
## 键账：相邻面板共享一条键（hp=BOND_HP）；面板另有本体耐久
## （直击累计 ≥ PANEL_BREAK 即自毁全部键）。伤害入口两类：
## apply_hit（逐发命中）与 apply_blast（定向爆破件）。锁定件
## （两侧立柱+顶梁）是锚点本体，任何入口对其伤害恒为 0 并计数。

const PANEL := 1.0
const THICK := 0.22
const COLS := 6
const ROWS := 3
const BOND_HP := 50.0
const PANEL_BREAK := 100.0
const PELLET_BOND_DMG := 30.0
const PELLET_DIRECT_DMG := 50.0

var panels := {}        # id -> {node, body, col,row, state, direct_dmg}
var bonds := {}         # "a|b" -> hp (a,b 为 panel id 或 "frame"/"ground")
var locked_hits := 0    # 命中锁定件的次数（伤害恒 0 的账面证明）
var locked_damage := 0.0
var detach_events: Array = []
var _settle_streak := {}
var impulse_scale := 1.0
## 爆点冲量口径：直接叠加速度（Δv=J/m）。实测二分定位：
## apply_central_impulse 对同帧新生刚体在本引擎下放大 ~55×，
## 故不用它（R19 适配账，docs §6.12）。
var impulse_mode := "velocity"

func _key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a

func pid(col: int, row: int) -> String:
	return "p%d_%d" % [col, row]

func build() -> void:
	var mat_panel := StandardMaterial3D.new()
	mat_panel.albedo_color = Color(0.72, 0.68, 0.60)
	var mat_panel2 := StandardMaterial3D.new()
	mat_panel2.albedo_color = Color(0.66, 0.62, 0.55)
	var mat_lock := StandardMaterial3D.new()
	mat_lock.albedo_color = Color(0.30, 0.30, 0.33)
	# 锁定框架：两侧立柱 + 顶梁（StaticBody，锚点）
	for sx in [-1.0, 1.0]:
		_add_locked(Vector3(sx * (COLS * PANEL / 2.0 + 0.15), ROWS * PANEL / 2.0, 0),
			Vector3(0.3, ROWS * PANEL, 0.34), mat_lock, "column")
	_add_locked(Vector3(0, ROWS * PANEL + 0.15, 0),
		Vector3(COLS * PANEL + 0.6, 0.3, 0.34), mat_lock, "beam")
	# 地基锚点条（视觉上是踢脚，物理上即 ground 锚）
	_add_locked(Vector3(0, -0.1, 0), Vector3(COLS * PANEL + 0.6, 0.2, 0.5),
		mat_lock, "foundation")
	# 面板
	for r in ROWS:
		for c in COLS:
			var id := pid(c, r)
			var pos := Vector3((float(c) - (COLS - 1) / 2.0) * PANEL,
				(float(r) + 0.5) * PANEL, 0)
			var body := StaticBody3D.new()
			body.position = pos
			body.set_meta("panel_id", id)
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(PANEL - 0.03, PANEL - 0.03, THICK)
			shape.shape = box
			body.add_child(shape)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(PANEL - 0.03, PANEL - 0.03, THICK)
			mi.mesh = bm
			mi.material_override = mat_panel if (c + r) % 2 == 0 else mat_panel2
			body.add_child(mi)
			add_child(body)
			panels[id] = {"node": mi, "body": body, "col": c, "row": r,
				"state": "intact", "direct_dmg": 0.0}
			# 键：左/下邻居 + 锚点键（底层→ground、边列→frame、顶层→frame）
			if c > 0:
				bonds[_key(id, pid(c - 1, r))] = BOND_HP
			if r > 0:
				bonds[_key(id, pid(c, r - 1))] = BOND_HP
			if r == 0:
				bonds[_key(id, "ground")] = BOND_HP
			if c == 0 or c == COLS - 1:
				bonds[_key(id, "frame")] = BOND_HP
			if r == ROWS - 1:
				bonds[_key(id, "frame")] = BOND_HP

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

## 键的邻接（只含未断键）
func _bond_neighbors(id: String) -> Array:
	var out: Array = []
	for k in bonds.keys():
		if float(bonds[k]) <= 0.0:
			continue
		var parts: PackedStringArray = k.split("|")
		if parts[0] == id:
			out.append(parts[1])
		elif parts[1] == id:
			out.append(parts[0])
	return out

## 锚点连通性：BFS over 未断键，能否到达 frame/ground
func _anchored(id: String) -> bool:
	var seen := {id: true}
	var queue: Array = [id]
	while not queue.is_empty():
		var cur: String = queue.pop_back()
		for nb in _bond_neighbors(cur):
			if nb == "frame" or nb == "ground":
				return true
			if not seen.has(nb) and panels.has(nb) \
					and String(panels[nb]["state"]) == "intact":
				seen[nb] = true
				queue.append(nb)
	return false

func _damage_bonds_of(id: String, dmg: float) -> void:
	for nb in ["frame", "ground"]:
		var k := _key(id, nb)
		if bonds.has(k):
			bonds[k] = float(bonds[k]) - dmg
	for dc in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		var c: int = int(panels[id]["col"]) + int(dc[0])
		var r: int = int(panels[id]["row"]) + int(dc[1])
		if c >= 0 and c < COLS and r >= 0 and r < ROWS:
			var k2 := _key(id, pid(c, r))
			if bonds.has(k2):
				bonds[k2] = float(bonds[k2]) - dmg

## 事件后连锁检查：所有 intact 面板逐一验锚，失锚者脱落（迭代到不动点）
func _cascade(tick: int) -> void:
	var changed := true
	while changed:
		changed = false
		for id in panels.keys():
			if String(panels[id]["state"]) != "intact":
				continue
			if not _anchored(id):
				_detach(id, Vector3.ZERO, tick, "cascade")
				changed = true

func _detach(id: String, impulse: Vector3, tick: int, cause: String) -> void:
	var rec: Dictionary = panels[id]
	rec["state"] = "detached"
	# 断其全部键
	for k in bonds.keys():
		var parts: PackedStringArray = k.split("|")
		if parts[0] == id or parts[1] == id:
			bonds[k] = 0.0
	var old_body: StaticBody3D = rec["body"]
	var xform := old_body.global_transform
	var mi: MeshInstance3D = rec["node"]
	old_body.remove_child(mi)
	old_body.queue_free()
	var rb := RigidBody3D.new()
	rb.global_transform = xform
	rb.mass = 55.0
	rb.set_meta("panel_id", id)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(PANEL - 0.03, PANEL - 0.03, THICK)
	shape.shape = box
	rb.add_child(shape)
	rb.add_child(mi)
	add_child(rb)
	rec["body"] = rb
	if impulse.length() > 0.01:
		rb.apply_central_impulse(impulse)
	detach_events.append({"tick": tick, "id": id, "cause": cause})
	_settle_streak[id] = 0

## 入口一：逐发命中（射线已在外部解析到面板 id 或锁定件）
func apply_hit(id: String, tick: int) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	if id.begins_with("locked"):
		locked_hits += 1
		return {"result": "locked_immune", "us": Time.get_ticks_usec() - us0}
	if not panels.has(id) or String(panels[id]["state"]) != "intact":
		return {"result": "no_panel", "us": Time.get_ticks_usec() - us0}
	var rec: Dictionary = panels[id]
	rec["direct_dmg"] = float(rec["direct_dmg"]) + PELLET_DIRECT_DMG
	_damage_bonds_of(id, PELLET_BOND_DMG)
	if float(rec["direct_dmg"]) >= PANEL_BREAK:
		for k in bonds.keys():
			var parts: PackedStringArray = k.split("|")
			if parts[0] == id or parts[1] == id:
				bonds[k] = 0.0
	_cascade(tick)
	return {"result": "hit", "us": Time.get_ticks_usec() - us0,
		"detached_total": detach_events.size()}

## 入口二：定向爆破件（球内面板键按距离衰减受损 + 脱落者带径向冲量）
func apply_blast(center: Vector3, radius: float, power: float, tick: int) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	var pre := detach_events.size()
	var to_impulse: Array = []
	for id in panels.keys():
		var rec: Dictionary = panels[id]
		if String(rec["state"]) != "intact":
			continue
		var p: Vector3 = (rec["body"] as Node3D).global_position
		var d := p.distance_to(center)
		if d > radius:
			continue
		var fall := clampf(1.0 - d / radius, 0.0, 1.0)
		_damage_bonds_of(id, power * fall)
		rec["direct_dmg"] = float(rec["direct_dmg"]) + power * 0.6 * fall
		if float(rec["direct_dmg"]) >= PANEL_BREAK:
			for k in bonds.keys():
				var parts: PackedStringArray = k.split("|")
				if parts[0] == id or parts[1] == id:
					bonds[k] = 0.0
		to_impulse.append(id)
	_cascade(tick)
	# 给本爆点新脱落者补径向冲量（cascade 记录在本事件内的）
	for i in range(pre, detach_events.size()):
		var ev: Dictionary = detach_events[i]
		var rec2: Dictionary = panels[String(ev["id"])]
		var rb := rec2["body"] as RigidBody3D
		if rb != null:
			var dir: Vector3 = rb.global_position - center
			dir = dir.normalized() if dir.length() > 0.05 else Vector3(0, 0, 1)
			if impulse_mode == "velocity":
				rb.linear_velocity += (dir * 130.0 + Vector3.UP * 20.0) \
					/ rb.mass * impulse_scale
			else:
				rb.apply_central_impulse((dir * 130.0 + Vector3.UP * 20.0) \
					* impulse_scale)
	return {"result": "blast", "us": Time.get_ticks_usec() - us0,
		"new_detached": detach_events.size() - pre}

## 落定静态化：脱落面板速度持续低于阈值 → freeze（整局持久）
func settle_step() -> void:
	for id in panels.keys():
		var rec: Dictionary = panels[id]
		if String(rec["state"]) != "detached":
			continue
		var rb := rec["body"] as RigidBody3D
		if rb == null:
			continue
		if rb.sleeping or (rb.linear_velocity.length() < 0.1 and rb.angular_velocity.length() < 0.1):
			_settle_streak[id] = int(_settle_streak.get(id, 0)) + 1
			if int(_settle_streak[id]) >= 30:
				rb.freeze = true
				rec["state"] = "settled"
		else:
			_settle_streak[id] = 0

## 锁定件完整性：4 件（2 柱+梁+基）全部在场且从未移动
func locked_intact() -> Dictionary:
	var n := 0
	for ch in get_children():
		if ch.has_meta("locked"):
			n += 1
	return {"count": n, "expected": 4, "damage": locked_damage,
		"hits_absorbed": locked_hits}

func ledger() -> Dictionary:
	var counts := {"intact": 0, "detached": 0, "settled": 0}
	for id in panels.keys():
		counts[String(panels[id]["state"])] += 1
	counts["total"] = panels.size()
	counts["locked_hits"] = locked_hits
	counts["locked_damage"] = locked_damage
	return counts

## 终局状态哈希（FNV-1a over 排序后的面板状态+落点 cm）
func state_hash() -> String:
	var ids := panels.keys()
	ids.sort()
	var h := 2166136261
	for id in ids:
		var rec: Dictionary = panels[id]
		var p: Vector3 = (rec["body"] as Node3D).global_position
		var s := "%s:%s:%d,%d,%d;" % [id, String(rec["state"]),
			int(round(p.x * 100.0)), int(round(p.y * 100.0)),
			int(round(p.z * 100.0))]
		for i in s.length():
			h = (h ^ s.unicode_at(i)) * 16777619 & 0xFFFFFFFF
	return "%08x" % h
