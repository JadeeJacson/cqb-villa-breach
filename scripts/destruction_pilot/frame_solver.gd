class_name FrameSolver
extends RefCounted

## v4 结构求解器（纯逻辑，无节点）：规划四层的落地实现。
## - 荷载：每层楼面总重 Q_f = 该层上方板单元自重 + 本层墙单元自重
##   + 活载（meta 给 kN/m^2），按柱线 tributary 面积份额分配到
##   9 条柱线；柱段轴向荷载 = 从本层起向上所有 Q 的份额累加。
## - 应力比 = 柱段当前荷载 / capacity（结构 JSON 按截面逐线给）。
## - 重分配（简化规则，写明）：某柱段被毁时，它当时承载的全部荷载
##   按 capacity 比例分给同层其余存活柱段；分得的份额记在该柱线
##   「死亡层」账上，对该柱线在死亡层及以下的柱段都生效（荷载要
##   一路传到地基）。上层柱段不受影响。
## - 受损累积：应力比 >1.0 的柱段按 (ratio-1)*1.5/s 累积损伤，
##   满 1 失效；>1.8 立即失效。损伤只用最近一次重算的应力比，
##   不做每帧重算——重算只发生在事件（构件毁坏/质量损失）时。
## - 重心/支撑多边形：存活连通体总重心（按单元存活质量加权）投影
##   vs 底层存活柱脚凸包；margin = 重心投影到凸包边界的最小距离
##   （内正外负）。
## - 倾斜决策（简化力矩账）：铰边 = 支撑凸包上离损伤重心最近、
##   且把重心与损伤隔开的那条边。绕铰边转动时，损伤侧落下
##   crush_depth（给定参数：底层压溃深度）所需的转角为目标角：
##   sin(theta) = crush / (dmg_dist + far_max)，其中 dmg_dist /
##   far_max 分别是损伤重心、及最远存活柱脚到铰边的距离；同时
##   整体下沉 far_max*sin(theta) 使最远柱脚恰好不离地（运动学
##   构造，场景层按此执行）。稳定判据两条：① theta < theta_crit
##   = atan(margin / h_com)（转到目标角时重心投影不出铰边）；
##   ② 抗倾覆比 = Σ_远侧柱脚(bond_tension × 到铰边力臂) /
##   (总重 × h_com × sin(theta)) > 1。任一不满足 -> TOPPLE
##   （本阶段只判定与记录，倒塌行为是阶段二的事）。

const G := 0.00981  # kg -> kN

var _meta: Dictionary
var _mats: Dictionary
var _lines: Array = []
var _line_idx := {}
var _floors := 0
var _units: Array = []
var _unit_alive_kg := {}
var _seg_alive := {}
var _seg_damage := {}
var _extra := {}
var _failed: Array = []
var _ratios := {}
var _loads := {}
var _q: Array = []
var recompute_count := 0
var recompute_us := 0

func setup(structure: Dictionary, materials: Dictionary) -> void:
	_meta = structure["meta"]
	_mats = materials["materials"]
	_floors = int(_meta["floors"])
	_lines = structure["columns"]
	for i in _lines.size():
		_line_idx[String(_lines[i]["key"])] = i
	_units = structure["units"]
	for u in _units:
		_unit_alive_kg[String(u["unit_id"])] = float(u["mass_kg"])
		if String(u["type"]) == "column":
			_seg_alive[_seg_key(String(u["line"]), int(u["floor"]))] = true
			_seg_damage[_seg_key(String(u["line"]), int(u["floor"]))] = 0.0
	recompute()

func _seg_key(line: String, floor: int) -> String:
	return line + "|" + str(floor)

func _cap(line: String) -> float:
	return float(_lines[_line_idx[line]]["capacity_kN"])

func _trib(line: String) -> float:
	return float(_lines[_line_idx[line]]["tributary_m2"])

# ---------- 荷载与应力 ----------

func floor_loads_kN() -> Array:
	var area := float(_meta["footprint_area_m2"])
	var q: Array = []
	for f in _floors:
		var slab_kg := 0.0
		var wall_kg := 0.0
		for u in _units:
			var uid := String(u["unit_id"])
			if String(u["type"]) == "slab" and int(u["floor"]) == f + 1:
				slab_kg += _unit_alive_kg[uid]
			elif String(u["type"]) == "wall" and int(u["floor"]) == f:
				wall_kg += _unit_alive_kg[uid]
		var live := float(_meta["live_load_kN_m2"]) * area
		if f == _floors - 1:
			live = float(_meta["roof_live_kN_m2"]) * area
		q.append(slab_kg * G + wall_kg * G + live)
	return q

func total_weight_kN() -> float:
	var t := 0.0
	for v in _q:
		t += float(v)
	return t

func segment_load(line: String, floor: int) -> float:
	var area := float(_meta["footprint_area_m2"])
	var share := _trib(line) / area
	var cum := 0.0
	for k in range(floor, _floors):
		cum += float(_q[k])
	var load := share * cum
	for d in range(floor, _floors):
		load += float(_extra.get(_seg_key(line, d), 0.0))
	return load

func recompute() -> void:
	var us0 := Time.get_ticks_usec()
	recompute_count += 1
	_q = floor_loads_kN()
	_ratios.clear()
	_loads.clear()
	for u in _units:
		if String(u["type"]) != "column":
			continue
		var key := _seg_key(String(u["line"]), int(u["floor"]))
		var ld := segment_load(String(u["line"]), int(u["floor"]))
		_loads[key] = ld
		_ratios[key] = ld / _cap(String(u["line"]))
	recompute_us += Time.get_ticks_usec() - us0

func ratio(line: String, floor: int) -> float:
	return float(_ratios.get(_seg_key(line, floor), 0.0))

func load_kN(line: String, floor: int) -> float:
	return float(_loads.get(_seg_key(line, floor), 0.0))

func max_ratio() -> float:
	var m := 0.0
	for k in _ratios.keys():
		m = maxf(m, float(_ratios[k]))
	return m

func ground_table() -> Array:
	var rows: Array = []
	for l in _lines:
		var key := String(l["key"])
		rows.append({"line": key, "alive": is_seg_alive(key, 0),
			"load": load_kN(key, 0), "cap": _cap(key),
			"ratio": ratio(key, 0)})
	return rows

func is_seg_alive(line: String, floor: int) -> bool:
	return bool(_seg_alive.get(_seg_key(line, floor), false))

func failed_segments() -> Array:
	return _failed

# ---------- 事件：毁坏 / 质量损失 / 损伤 ----------

## 返回被毁柱段当时承载的荷载（kN）。
func kill_segment(line: String, floor: int, cause: String, sim_t: float) -> float:
	var key := _seg_key(line, floor)
	if not is_seg_alive(line, floor):
		return 0.0
	var amount := segment_load(line, floor)
	_seg_alive[key] = false
	_failed.append({"line": line, "floor": floor, "cause": cause,
		"t": sim_t, "load_kN": amount})
	# 按 capacity 比例重分配给同层存活柱段
	var surv: Array = []
	var tot_cap := 0.0
	for l in _lines:
		var lk := String(l["key"])
		if lk != line and is_seg_alive(lk, floor):
			surv.append(lk)
			tot_cap += _cap(lk)
	if tot_cap > 0.0:
		for lk in surv:
			var ek := _seg_key(lk, floor)
			_extra[ek] = float(_extra.get(ek, 0.0)) + amount * _cap(lk) / tot_cap
	recompute()
	return amount

func note_unit_damage(unit_id: String, mass_lost_kg: float) -> void:
	if _unit_alive_kg.has(unit_id):
		_unit_alive_kg[unit_id] = maxf(0.0,
			float(_unit_alive_kg[unit_id]) - mass_lost_kg)
		recompute()

## 损伤累积步进（用最近一次重算的应力比）。返回本步新失效的柱段。
func tick_damage(dt: float, sim_t: float) -> Array:
	var newly: Array = []
	for u in _units:
		if String(u["type"]) != "column":
			continue
		var line := String(u["line"])
		var fl := int(u["floor"])
		var key := _seg_key(line, fl)
		if not is_seg_alive(line, fl):
			continue
		var r := ratio(line, fl)
		if r > 1.8:
			newly.append({"line": line, "floor": fl, "cause": "instant_overstress"})
		elif r > 1.0:
			_seg_damage[key] = float(_seg_damage[key]) + (r - 1.0) * 1.5 * dt
			if float(_seg_damage[key]) >= 1.0:
				newly.append({"line": line, "floor": fl,
					"cause": "damage_accumulation"})
	for n in newly:
		kill_segment(String(n["line"]), int(n["floor"]),
			String(n["cause"]), sim_t)
	return newly

# ---------- 重心 / 支撑多边形 / 倾斜决策 ----------

func center_of_mass() -> Vector3:
	var tot := 0.0
	var acc := Vector3.ZERO
	for u in _units:
		var m := float(_unit_alive_kg[String(u["unit_id"])])
		if m <= 0.0:
			continue
		var p: Array = u["pos"]
		acc += Vector3(float(p[0]), float(p[1]), float(p[2])) * m
		tot += m
	return acc / tot if tot > 0.0 else Vector3.ZERO

func ground_supports() -> Array:
	var pts: Array = []
	for l in _lines:
		if is_seg_alive(String(l["key"]), 0):
			pts.append(Vector2(float(l["x"]), float(l["z"])))
	return pts

func support_hull() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in ground_supports():
		pts.append(p)
	if pts.size() < 3:
		return pts
	return Geometry2D.convex_hull(pts)

static func _pt_seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 1e-12:
		t = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (a + ab * t - p).length()

## 重心投影到支撑凸包的裕度：内正外负（单位 m）。
func com_margin(com_xz: Vector2) -> float:
	var hull := support_hull()
	if hull.size() < 3:
		return -999.0
	var inside := Geometry2D.is_point_in_polygon(com_xz, hull)
	var dmin := 1e9
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		if a.distance_to(b) < 1e-6:
			continue
		dmin = minf(dmin, _pt_seg_dist(com_xz, a, b))
	return dmin if inside else -dmin

func lean_decision(damage_centroid: Vector2) -> Dictionary:
	var com := center_of_mass()
	var com_xz := Vector2(com.x, com.z)
	var hull := support_hull()
	var out := {"mode": "NONE", "com": com, "margin_m": com_margin(com_xz)}
	if hull.size() < 3:
		out["mode"] = "TOPPLE"
		out["reason"] = "support hull degenerate"
		return out
	# 选铰边：外法线朝向损伤侧、且损伤重心到边距离最小的凸包边
	var best := {}
	var best_d := 1e9
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		if a.distance_to(b) < 1e-6:
			continue
		var e := (b - a).normalized()
		var n := Vector2(-e.y, e.x)
		if n.dot(damage_centroid - a) < 0.0:
			n = -n
		# n 现在朝损伤侧；重心应在另一侧（内侧）
		if n.dot(com_xz - a) > 0.0:
			continue
		var d := _pt_seg_dist(damage_centroid, a, b)
		if d < best_d:
			best_d = d
			best = {"a": a, "b": b, "n": n}
	if best.is_empty():
		out["mode"] = "TOPPLE"
		out["reason"] = "no hinge edge separates COM and damage"
		return out
	var a: Vector2 = best["a"]
	var n: Vector2 = best["n"]
	var margin := -(com_xz - a).dot(n)
	var dmg_dist := (damage_centroid - a).dot(n)
	var far_max := 0.0
	var far_arms: Array = []
	for p in ground_supports():
		var pv: Vector2 = p
		var dist_in: float = -(pv - a).dot(n)
		far_max = maxf(far_max, dist_in)
		far_arms.append(dist_in)
	var h_com := com.y
	var w := total_weight_kN()
	var crush := float(_meta["crush_depth_m"])
	var sin_t := crush / maxf(0.1, dmg_dist + far_max)
	sin_t = clampf(sin_t, 0.0, 0.99)
	var theta := asin(sin_t)
	var theta_crit := atan2(margin, h_com)
	var bond := float(_mats["frame_concrete"]["bond_tension_kN"])
	var m_resist := 0.0
	for d in far_arms:
		# 力臂 >= 45% 最大力臂的远侧柱脚计入抗拉抵抗（0.55 时铰边
		# 相邻两柱恰在门槛外被误排，调参史见 report_v4_stage1.md）
		if float(d) >= 0.45 * far_max:
			m_resist += bond * float(d)
	var m_over := w * h_com * sin_t
	var resist_ratio := m_resist / m_over if m_over > 0.0 else 99.0
	out.merge({"hinge_a": a, "hinge_b": best["b"], "lean_dir": n,
		"margin_m": margin, "dmg_dist_m": dmg_dist, "far_max_m": far_max,
		"h_com_m": h_com, "weight_kN": w,
		"theta_deg": rad_to_deg(theta), "theta_crit_deg": rad_to_deg(theta_crit),
		"m_resist_kNm": m_resist, "m_over_kNm": m_over,
		"resist_ratio": resist_ratio, "sink_m": far_max * sin_t})
	if margin <= 0.05:
		out["mode"] = "TOPPLE"
		out["reason"] = "COM projection outside/at support polygon edge"
	elif resist_ratio <= 1.0:
		out["mode"] = "TOPPLE"
		out["reason"] = "tension resistance insufficient"
	else:
		out["mode"] = "LEAN"
		out["reason"] = "stable lean: theta < theta_crit and resist_ratio > 1"
	return out
