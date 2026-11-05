class_name CollapseLoadMonitor
extends RefCounted

## 涌现倒塌 · 荷载监视（纯计算，不持有节点引用）。
## 输入：连通体的楼层区间 [lo, hi]、运动学状态（转角 θ、角加速
## 度 α、倒向 lean_dir）、结构图、参数。
## 输出：逐截面的需求/容量比。
##
## 弯矩需求（落体烟囱简化力学，集中质量模型）：连通体绕基座铰边
## 转动时，截面 j（高 s_j = j·pitch）处的弯矩 = 截面以上各单元
## 的达朗贝尔力矩：
##   M_j = Σ_i m_i · (s_i − s_j) · (g·sinθ − α·s_i)
## s_i 为单元质心静止高度（铰边在地面、塔轴竖直时即沿塔轴距铰
## 边的距离；单元在倒向平面内的水平偏移对力臂的修正忽略，属
## 已声明简化）。注意该量是重力项与惯性项的近抵消，对 α 的
## 取值极其敏感——α 必须与场景 ODE 同源（连通体集中质量摆
## K = g·Σms/Σm(s²+a²)，见 structure_graph.pendulum_sums），
## 拿均匀杆公式套截断连通体会把比值压低 2 倍以上（探针实测）。
##
## 代数化简（性能结构）：展开求和号，
##   M_j = g·sinθ·(S1_j − s_j·S0_j) − α·(S2_j − s_j·S1_j)
## 其中 S0/S1/S2 是截面以上单元的 Σm / Σm·s / Σm·s² 后缀和。
## 后缀和与截面容量都按「图版本 + 连通体上界」缓存：只在事件
## （质量/毁伤账变化、连通体被截断）时重建（O(单元数)），每
## tick 评估退化为每截面几次浮点运算——监视开销 µs 级。
##
## 截面容量（由材料表与截面几何推导，非拟合）：截面 j 的抗弯
## 由其下方 story (j−1) 的柱列力偶提供：
##   M_cap = min(T, C) · (a_T + a_C)
## T = Σ 拉侧存活柱 bond_tension（材料表），C = Σ 压侧存活柱
## capacity_kN（建筑数据），a 为两侧合力臂（按力加权）。拉/压
## 按倒向投影分，|投影| < min_lever 的中柱不计；两个拉压指派
## 都算取小（弯矩符号不定，保守）。任一侧无存活柱时退化为
## residual_capacity_frac × 完整容量。再乘容量系数（基线 1）。

var _graph: CollapseStructureGraph
var _params: Dictionary = {}
var _cache_key := {}
var _suffix: Dictionary = {}     # cut -> [S0, S1, S2]
var _cap_cache: Dictionary = {}  # cut -> capacity kN·m
var eval_count := 0
var eval_total_us := 0
var eval_max_us := 0
var rebuild_count := 0

func setup(graph: CollapseStructureGraph, params: Dictionary) -> void:
	_graph = graph
	_params = params
	_cache_key = {}

## 力偶容量（kN·m，含残余退化与容量系数）。
## ignore_destroyed=true 时按全柱存活算（完整容量）。
func _couple_capacity(cut: int, lean_dir: Vector2,
		ignore_destroyed: bool) -> float:
	var min_lever := float(_params["monitor"]["min_lever_m"])
	var bond := _graph.bond_tension_kN
	var cols := _graph.columns_of_story(cut - 1)
	var best := -1.0
	for asign in [1.0, -1.0]:
		var t_force := 0.0
		var t_arm := 0.0
		var c_force := 0.0
		var c_arm := 0.0
		for c in cols:
			if not ignore_destroyed and not bool(c["alive"]):
				continue
			var d := Vector2(float(c["x"]), float(c["z"])).dot(lean_dir)
			if absf(d) < min_lever:
				continue
			if d * asign < 0.0:
				t_force += bond
				t_arm += bond * absf(d)
			else:
				var cap := float(c["capacity_kN"])
				c_force += cap
				c_arm += cap * absf(d)
		var mcap := 0.0
		if t_force > 0.0 and c_force > 0.0:
			mcap = minf(t_force, c_force) * (t_arm / t_force + c_arm / c_force)
		if best < 0.0 or mcap < best:
			best = mcap
	return maxf(best, 0.0)

func section_capacity(cut: int, lean_dir: Vector2) -> float:
	if _cap_cache.has(cut) and int(_cache_key.get("version", -1)) \
			== _graph.version:
		return float(_cap_cache[cut])
	var cap := _couple_capacity(cut, lean_dir, false)
	if cap <= 0.0:
		cap = float(_params["monitor"]["residual_capacity_frac"]) \
			* _couple_capacity(cut, lean_dir, true)
	cap *= float(_params["section_capacity_factor"])
	return cap

func _rebuild(lo: int, hi: int, lean_dir: Vector2) -> void:
	rebuild_count += 1
	_suffix.clear()
	_cap_cache.clear()
	# 自顶向下累积后缀和（按 story 分组，单元 s 值取质心高度）
	var s0 := 0.0
	var s1 := 0.0
	var s2 := 0.0
	var acc: Dictionary = {}
	for s in range(hi, lo - 1, -1):
		for uid in _graph.story_units[s]:
			var m := _graph.unit_mass(String(uid))
			if m <= 0.0:
				continue
			var si := float((_graph.units[uid]["pos"] as Vector3).y)
			s0 += m
			s1 += m * si
			s2 += m * si * si
		acc[s] = [s0, s1, s2]
	# cut j 的「以上」= stories j..hi
	for cut in range(lo + 1, hi + 1):
		_suffix[cut] = acc[cut]
		_cap_cache[cut] = section_capacity(cut, lean_dir)
	_cache_key = {"version": _graph.version, "lo": lo, "hi": hi,
		"lean": lean_dir}

## 评估连通体 [lo, hi] 的全部内部截面（cut = lo+1 .. hi）。
## 返回 {sections: [{cut, height_m, demand_kNm, capacity_kNm,
## ratio}], max_ratio, max_cut}。
func evaluate(lo: int, hi: int, theta: float, alpha: float,
		lean_dir: Vector2) -> Dictionary:
	var us0 := Time.get_ticks_usec()
	eval_count += 1
	if int(_cache_key.get("version", -1)) != _graph.version \
			or int(_cache_key.get("lo", -999)) != lo \
			or int(_cache_key.get("hi", -999)) != hi \
			or (_cache_key.get("lean", Vector2.ZERO) as Vector2) != lean_dir:
		_rebuild(lo, hi, lean_dir)
	var gs := 9.81 * sin(theta)
	var sections: Array = []
	var max_ratio := 0.0
	var max_cut := -1
	for cut in range(lo + 1, hi + 1):
		var sj := float(cut) * _graph.pitch
		var suf: Array = _suffix[cut]
		var demand := absf(gs * (float(suf[1]) - sj * float(suf[0]))
			- alpha * (float(suf[2]) - sj * float(suf[1]))) / 1000.0
		var cap := float(_cap_cache[cut])
		var ratio := demand / cap if cap > 0.0 else 99.0
		sections.append({"cut": cut, "height_m": sj,
			"demand_kNm": demand, "capacity_kNm": cap, "ratio": ratio})
		if ratio > max_ratio:
			max_ratio = ratio
			max_cut = cut
	var us := Time.get_ticks_usec() - us0
	eval_total_us += us
	eval_max_us = maxi(eval_max_us, us)
	return {"sections": sections, "max_ratio": max_ratio, "max_cut": max_cut}
