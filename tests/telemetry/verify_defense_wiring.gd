extends Node3D
## Bot 学习 P1 后半 · 布防接线契约（verify_defense_wiring）：
## ① 关开关/无计划时分配序列与基线逐字一致（本包第一验收项）；
## ② 开开关同种子两次分配一致（决定性）；③ 权重真生效（统计）；
## ④ 坏计划倍率被夹；⑤ press/relocate 样本不足恒 1.0、充足时界内单调；
## ⑥ 技能分边界不崩且在 [0,100]。另附：六图落仓计划可加载、digest 旧档等价。
## 跑法：run_regression --suites defense_wiring；完成标记 [DEFENSE-WIRING]。

const Runtime = preload("res://scripts/telemetry/defense_plan_runtime.gd")
const Adaptive = preload("res://scripts/world/adaptive_director.gd")
const DepotBuilder = preload("res://scripts/world/depot_reset/production_builder.gd")

var checks := 0
var failures := 0


func _ok(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print("  OK   " if value else "[FAIL] ", label)


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 280.0
	t.one_shot = true
	t.timeout.connect(func() -> void:
		print("[DEFENSE-WIRING] checks=%d failed=%d WATCHDOG" % [checks, failures])
		AudioManager.request_quit(1))
	add_child(t)
	t.start()
	_run.call_deferred()


func _recent(wins: int, total: int, time: float, par: float) -> Array:
	var out: Array = []
	for i in total:
		out.append({"won": i < wins, "time": time, "par_s": par, "mission": 0, "rank": "A" if i < wins else "F"})
	return out


func _run() -> void:
	var saved_career: Dictionary = GameState.career
	var saved_switch: bool = GameState.defense_adaptation
	GameState.career = {"runs": 0, "wins": 0, "best": "F", "badges": {}, "unlocked": {}, "ach": {}}

	# ---- ① 关开关/无计划 → 基线逐字一致 ----
	var keys17: Array = []
	var ones17: Array = []
	for i in 17:
		keys17.append("k%d" % i)
		ones17.append(1.0)
	var rt_off := Runtime.new()
	_ok(not rt_off.setup("classroom", false) and not rt_off.active(), "开关关：setup 不生效")
	var seq_ok := true
	for s in 200:
		if rt_off.choose(keys17, ones17, 12, s * 7919) != Runtime.baseline_order(17, 12):
			seq_ok = false
	_ok(seq_ok, "关开关抽 200 次：choose 序列与基线（前 12 序）逐字一致")
	_ok(Runtime.baseline_order(17, 12) == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11], "基线实现 = 原抽法（前缀序）")
	var rt_none := Runtime.new()
	_ok(not rt_none.setup("no_such_map", true) and not rt_none.active(), "无计划文件：不生效")
	_ok(rt_none.choose(keys17, ones17, 12, 123) == Runtime.baseline_order(17, 12), "无计划：choose 回退基线")
	# 北仓真抽法对照：enemy_layout 是接线前的原实现，关开关时 wired 入口必须逐字回它
	GameState.defense_adaptation = false
	var depot_ok := true
	for sd in [1, 7, 42, 777, 20261005]:
		var plan := {"enemies": 12, "marksmen": 2}
		var base_ids: Array = []
		for a in DepotBuilder.enemy_layout(sd, plan):
			base_ids.append(String(a.id))
		var wired: Array = DepotBuilder.enemy_layout_defense(sd, plan)
		var wired_ids: Array = []
		for a in wired[0]:
			wired_ids.append(String(a.id))
		if base_ids != wired_ids:
			depot_ok = false
	_ok(depot_ok, "北仓关开关：enemy_layout_defense 与原 enemy_layout 序列逐字一致（5 种子）")
	GameState.defense_adaptation = true
	var wired_on: Array = DepotBuilder.enemy_layout_defense(42, {"enemies": 12, "marksmen": 2})
	_ok((wired_on[0] as Array).size() == 12, "北仓开开关：人数不变（12，契约不动）")

	# ---- 落仓计划可加载 ----
	var six_ok := true
	for m in ["villa", "depot", "motel", "mall", "classroom", "tv_station"]:
		var r := Runtime.new()
		if not r.setup(m, true) or not r.active() or r.version != 2 or r.inputs_digest == "":
			six_ok = false
	_ok(six_ok, "六图 v2 计划全部可加载（version=2、digest 非空）")
	var rt_mall := Runtime.new()
	rt_mall.setup("mall", true)
	_ok(absi(int(rt_mall.throwable_tweak.get("delta", 0))) == 1 and String(rt_mall.throwable_tweak.get("item", "")) == "flash",
		"商场投掷微调条目在账（flash ±1，符号由 digest 奇偶决定；只记账不伪造消费）")

	# ---- ② 决定性 ----
	var plan_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/telemetry/defense_plans/classroom.json"))
	var ckeys: Array = []
	var cweights: Array = []
	for row in plan_json.get("stations", []):
		ckeys.append(String(row.id))
		cweights.append(float(row.multiplier))
	var orders: Array = []
	for trial in 2:
		var r := Runtime.new()
		r.setup("classroom", true)
		orders.append(r.choose(ckeys, cweights, 12, r.seed_mix(20261204)))
	_ok(orders[0] == orders[1], "开开关同种子同档案：两次分配逐字一致")
	_ok((orders[0] as Array).size() == 12, "分配人数 = 12（只选站位不动总数）")
	var vary := {}
	for s in 50:
		var r2 := Runtime.new()
		r2.setup("classroom", true)
		vary[str(r2.choose(ckeys, cweights, 12, r2.seed_mix(s)))] = true
	_ok(vary.size() > 20, "50 个种子产出 >20 种分配（种子真在起作用，%d 种）" % vary.size())

	# ---- ③ 权重真生效（统计） ----
	var rt := Runtime.new()
	var cands: Array = [
		{"key": "hot", "weight": 2.0}, {"key": "a", "weight": 1.0}, {"key": "b", "weight": 1.0},
		{"key": "c", "weight": 1.0}, {"key": "d", "weight": 1.0}]
	var freq := [0, 0, 0, 0, 0]
	var incl := [0, 0, 0, 0, 0]
	var trials := 4000
	for s in trials:
		var one: Array = rt.select(cands, 1, 100000 + s)
		freq[int(one[0])] += 1
		var three: Array = rt.select(cands, 3, 555000 + s)
		for idx in three:
			incl[int(idx)] += 1
	var p_hot := float(freq[0]) / trials
	_ok(p_hot > 0.28 and p_hot < 0.39, "高倍率站位单选率 %.3f ≈ 2/6（基线均匀应为 0.2）" % p_hot)
	_ok(p_hot > float(freq[1]) / trials + 0.08, "高倍率显著高于普通站位（差 >0.08）")
	var min_incl := 1.0
	for i in 5:
		min_incl = minf(min_incl, float(incl[i]) / trials)
	_ok(min_incl > 0.35, "任一站位入选率下限 %.3f（权重抽选不饿死低倍率站位）" % min_incl)
	# 保底对应的下限：倍率 2.0 vs 保底 1/3，单选概率论下限 ≈ 0.145
	var floor_cands: Array = [{"key": "max", "weight": 2.0}, {"key": "floor", "weight": 1.0 / 3.0}]
	var floor_hits := 0
	for s in trials:
		if int(rt.select(floor_cands, 1, 777000 + s)[0]) == 1:
			floor_hits += 1
	_ok(float(floor_hits) / trials > 0.10, "保底倍率站位单选率 %.3f > 0.10（理论 0.143）" % (float(floor_hits) / trials))

	# ---- ④ 坏计划夹具 ----
	var bad := {
		"format": "cqb.defense_plan", "version": 2, "map_id": "badmap",
		"audit": {"inputs_digest": "deadbeef"},
		"stations": [
			{"id": "over", "pos": [0, 0, 0], "multiplier": 99.0},
			{"id": "under", "pos": [1, 0, 0], "multiplier": 0.01},
			{"id": "unk", "pos": [2, 0, 0], "multiplier": 1.9, "floor_unknown": true},
		],
		"patrols": [{"id": "r1", "multiplier": 9.0}],
		"throwable_tweak": {"item": "flash", "delta": 7},
	}
	var rt_bad := Runtime.new()
	_ok(rt_bad.load_from_dict(bad, "badmap"), "坏计划（形状合格）可加载")
	_ok(is_equal_approx(rt_bad.weight_for_id("over"), 2.0), "倍率 99 → 夹到 2.0")
	_ok(is_equal_approx(rt_bad.weight_for_id("under"), 0.5), "倍率 0.01 → 夹到 0.5（保底 1/3 在其下，不再动）")
	_ok(is_equal_approx(rt_bad.weight_for_id("unk"), 1.0), "floor_unknown → 强制 1.0")
	_ok(is_equal_approx(rt_bad.patrol_multiplier("r1"), 1.5), "巡逻倍率 9 → 夹到 1.5")
	_ok(rt_bad.throwable_tweak.is_empty(), "投掷 delta=7 越界 → 条目丢弃")
	var rt_fmt := Runtime.new()
	var badfmt := bad.duplicate(true)
	badfmt["format"] = "cqb.something_else"
	_ok(not rt_fmt.load_from_dict(badfmt, "badmap") and not rt_fmt.active(), "格式不符 → 不生效")

	# ---- ⑤ press / relocate ----
	var few := {"recent_results": _recent(3, 3, 100.0, 200.0)}
	_ok(Adaptive.pressure_input(few) < 0.0, "有效局 3 < 5：压力输入为样本不足哨兵")
	_ok(is_equal_approx(Adaptive.pressure_lever(&"press", Adaptive.pressure_input(few)), 1.0)
		and is_equal_approx(Adaptive.pressure_lever(&"relocate", Adaptive.pressure_input(few)), 1.0),
		"样本不足：press/relocate 恒 1.0")
	var strong := {"recent_results": _recent(20, 20, 100.0, 200.0)}
	var weak := {"recent_results": _recent(0, 20, 900.0, 200.0)}
	var p_strong := Adaptive.pressure_input(strong)
	var p_weak := Adaptive.pressure_input(weak)
	_ok(p_strong > 0.9 and p_weak == 0.0, "压力输入：全胜快清 %.3f / 全负 %.3f" % [p_strong, p_weak])
	var press_strong := Adaptive.pressure_lever(&"press", p_strong)
	var press_weak := Adaptive.pressure_lever(&"press", p_weak)
	_ok(press_strong > 1.2 and is_equal_approx(press_weak, 0.7), "press：强档 %.3f > 1.2 / 弱档 %.3f = 0.7" % [press_strong, press_weak])
	var mono := true
	var prev := -1.0
	for w in [0, 5, 10, 15, 20]:
		var c := {"recent_results": _recent(w, 20, 100.0, 200.0)}
		var v := Adaptive.pressure_lever(&"relocate", Adaptive.pressure_input(c))
		if v < prev - 0.0001 or v < 0.7 or v > 1.3:
			mono = false
		prev = v
	_ok(mono, "relocate 随胜场单调不减且全程落在 [0.7, 1.3]")

	# ---- ⑥ 技能分边界 ----
	var s_empty: Dictionary = Adaptive.skill_estimate({})
	_ok(int(s_empty["score"]) == 0 and int(s_empty["score"]) >= 0 and int(s_empty["score"]) <= 100,
		"空档案：技能分 0（不崩、在界内）")
	var full := {"runs": 20, "wins": 20, "best": "S", "ach": {"a": 1, "b": 1}, "ach_of": 2,
		"recent_results": _recent(20, 20, 100.0, 200.0)}
	var s_full: Dictionary = Adaptive.skill_estimate(full)
	_ok(int(s_full["score"]) >= 90 and int(s_full["score"]) <= 100, "满档案：技能分 %d 在 [90,100]" % int(s_full["score"]))
	_ok(String(s_full["tier"]) == "王牌", "满档案档名 = 王牌")
	_ok(Adaptive.skill_estimate(full) == s_full, "技能分决定性（同档案同值）")
	_ok(Adaptive.skill_tier_name(0) == "新兵" and Adaptive.skill_tier_name(25) == "老练"
		and Adaptive.skill_tier_name(50) == "精英" and Adaptive.skill_tier_name(75) == "王牌",
		"档名分界 0/25/50/75 与设计四档对齐")

	# ---- digest 旧档等价（技能分只在字段存在时折入） ----
	var legacy := 4242
	for k in ["runs", "wins", "badges", "ach"]:
		var v: Variant = ({"runs": 3, "wins": 1, "badges": {}, "ach": {}} as Dictionary).get(k, 0)
		legacy = legacy * 31 + (int(v.size()) if v is Dictionary or v is Array else int(v))
	_ok(Adaptive.digest(4242, {"runs": 3, "wins": 1, "badges": {}, "ach": {}}) == legacy,
		"无 skill 字段：digest 与接线前逐字一致")
	_ok(Adaptive.digest(4242, {"runs": 3, "wins": 1, "badges": {}, "ach": {}, "skill": 40}) != legacy,
		"有 skill 字段：digest 折入技能分（影响面单列于报告）")

	GameState.career = saved_career
	GameState.defense_adaptation = saved_switch
	print("[DEFENSE-WIRING] checks=%d failed=%d" % [checks, failures])
	AudioManager.request_quit(0 if failures == 0 else 1)
