class_name CollapseStructureGraph
extends RefCounted

## 涌现倒塌 · 结构图（纯数据，不依赖场景树、不持有节点引用）。
## 从建筑 JSON 构建：单元、逐层（story）截面、柱线关系。
## 「层」只是材料粒度（柱/墙按 floor、板按 floor-1 归层），
## 不是任何分段计划——倒塌中在哪里分离由 load_monitor +
## failure_rules 按阈值决定，与本图无关。
##
## 对外接口：
## - units / unit_ids_of_stories(lo, hi) / stories 采样点
## - columns_of_story(story)：截面容量计算的原料（柱线位置、
##   轴向容量、是否已被毁——毁伤由场景经 mark_column_destroyed
##   同步进来，本图只存账）
## - mass_of_stories / com_of_stories：按当前存活质量（碎片释放
##   经 note_mass_loss 扣账，与 FrameSolver 同步调用）
## - bond_tension_kN：框架材料连接抗拉（materials.json）

var meta: Dictionary = {}
var materials: Dictionary = {}
var stories_count := 0
var pitch := 3.0
var units: Dictionary = {}          # uid -> unit record
var story_units: Array = []         # story -> [uid]
var story_samples: Array = []       # story -> [Vector3 AABB 角点]
var columns: Array = []             # [{key,x,z,capacity_kN}]
var column_by_line: Dictionary = {}
var bond_tension_kN := 0.0
var _unit_mass: Dictionary = {}     # uid -> 当前质量 kg
var _col_destroyed: Dictionary = {} # "line|story" -> bool
## 账目版本号：质量/毁伤每变一次 +1。下游（load_monitor）的
## 缓存以此为失效键——重算只在事件时发生的第一道闸。
var version := 0

func setup(structure: Dictionary, mats: Dictionary) -> void:
	meta = structure["meta"]
	materials = mats["materials"]
	stories_count = int(meta["floors"])
	pitch = float(meta["pitch"])
	bond_tension_kN = float(materials["frame_concrete"]["bond_tension_kN"])
	columns = structure["columns"]
	for c in columns:
		column_by_line[String(c["key"])] = c
	story_units.clear()
	story_samples.clear()
	for s in stories_count:
		story_units.append([])
		story_samples.append([])
	for u in structure["units"]:
		var uid := String(u["unit_id"])
		var amin := Vector3(float(u["aabb_min"][0]), float(u["aabb_min"][1]),
			float(u["aabb_min"][2]))
		var amax := Vector3(float(u["aabb_max"][0]), float(u["aabb_max"][1]),
			float(u["aabb_max"][2]))
		var rec := {"uid": uid, "type": String(u["type"]),
			"story": int(u["story"]), "floor": int(u["floor"]),
			"line": String(u.get("line", "")),
			"pos": Vector3(float(u["pos"][0]), float(u["pos"][1]),
				float(u["pos"][2])),
			"mass0": float(u["mass_kg"]),
			"aabb_min": amin, "aabb_max": amax,
			"aabb_center": (amin + amax) * 0.5, "aabb_size": amax - amin,
			"shard_ids": (u["shard_ids"] as Array).duplicate()}
		units[uid] = rec
		_unit_mass[uid] = float(u["mass_kg"])
		var st := int(u["story"])
		(story_units[st] as Array).append(uid)
		for x in [amin.x, amax.x]:
			for y in [amin.y, amax.y]:
				for z in [amin.z, amax.z]:
					(story_samples[st] as Array).append(Vector3(x, y, z))

func unit_mass(uid: String) -> float:
	return float(_unit_mass.get(uid, 0.0))

func note_mass_loss(uid: String, kg: float) -> void:
	if _unit_mass.has(uid) and kg > 0.0:
		_unit_mass[uid] = maxf(0.0, float(_unit_mass[uid]) - kg)
		version += 1

func mark_column_destroyed(line: String, story: int) -> void:
	_col_destroyed[line + "|" + str(story)] = true
	version += 1

func is_column_destroyed(line: String, story: int) -> bool:
	return bool(_col_destroyed.get(line + "|" + str(story), false))

## 某 story 的柱段清单（截面容量的原料）：line、平面位置、
## 数据表轴向容量、是否存活（按本图毁伤账）。
func columns_of_story(story: int) -> Array:
	var out: Array = []
	for c in columns:
		var key := String(c["key"])
		out.append({"line": key, "x": float(c["x"]), "z": float(c["z"]),
			"capacity_kN": float(c["capacity_kN"]),
			"alive": not is_column_destroyed(key, story)})
	return out

func unit_ids_of_stories(lo: int, hi: int) -> Array:
	var out: Array = []
	for s in range(lo, hi + 1):
		out.append_array(story_units[s])
	return out

func samples_of_stories(lo: int, hi: int) -> Array:
	var out: Array = []
	for s in range(lo, hi + 1):
		out.append_array(story_samples[s])
	return out

## story 的合并 AABB（采样/高度查询的廉价代理）
func story_aabb(story: int) -> Dictionary:
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	for uid in story_units[story]:
		var rec: Dictionary = units[uid]
		mn = mn.min(rec["aabb_min"] as Vector3)
		mx = mx.max(rec["aabb_max"] as Vector3)
	return {"min": mn, "max": mx}

func story_aabb_corners(story: int) -> Array:
	var bb := story_aabb(story)
	var mn: Vector3 = bb["min"]
	var mx: Vector3 = bb["max"]
	var out: Array = []
	for x in [mn.x, mx.x]:
		for y in [mn.y, mx.y]:
			for z in [mn.z, mx.z]:
				out.append(Vector3(x, y, z))
	return out

func mass_of_stories(lo: int, hi: int) -> float:
	var t := 0.0
	for s in range(lo, hi + 1):
		for uid in story_units[s]:
			t += unit_mass(String(uid))
	return t

func com_of_stories(lo: int, hi: int) -> Vector3:
	var acc := Vector3.ZERO
	var t := 0.0
	for s in range(lo, hi + 1):
		for uid in story_units[s]:
			var m := unit_mass(String(uid))
			if m <= 0.0:
				continue
			acc += (units[uid]["pos"] as Vector3) * m
			t += m
	return acc / t if t > 0.0 else Vector3.ZERO

## 集中质量摆的转动和：S1 = Σ m·s、S2 = Σ m·(s² + a²)，其中
## s = 单元质心静止高度（沿塔轴距铰边），a = 质心在倒向平面内
## 距铰边的有符号距离。连通体绕铰边的角加速度系数（物理摆）
## K = g·S1/S2——场景 ODE 与 load_monitor 的 α 必须同源于此，
## 否则需求公式里重力/惯性两项的近抵消会被错误的 α 放大
## （阶段五探针实测：杆公式套截断连通体使比值假性偏低 2.3 倍）。
func pendulum_sums(lo: int, hi: int, hinge_xz: Vector2,
		lean_dir: Vector2) -> Dictionary:
	var s1 := 0.0
	var s2 := 0.0
	for s in range(lo, hi + 1):
		for uid in story_units[s]:
			var m := unit_mass(String(uid))
			if m <= 0.0:
				continue
			var p: Vector3 = units[uid]["pos"]
			var a := (Vector2(p.x, p.z) - hinge_xz).dot(lean_dir)
			s1 += m * p.y
			s2 += m * (p.y * p.y + a * a)
	return {"s1": s1, "s2": s2}
