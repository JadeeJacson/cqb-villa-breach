class_name CollapseDamageGradient
extends RefCounted

## 涌现倒塌 · 损伤梯度（阶段四机制抽成独立模块，纯选择逻辑：
## 吃「碎片描述 + 冲击强度」吐「去向计划」，不碰场景树——
## 生成/销毁刚体的执行归 body_manager 与场景）。
##
## 三个动作（阶段四原文口径）：
## - 预测冲击强度：刚体最低带（最低点 +band_height 内）采样点
##   向下速度最大值，与 0.8×质心向下速度取大。速度由调用方给
##   的速度场函数提供（铰链场 ω×r 或刚体 v+ω×r），全部是运动
##   学状态量——接触信号只确认执行时刻，永不作判据（阶段三
##   教训：接触速度采样在同一事件四轮读数可差两个数量级）。
## - 碎裂带选片：撞击侧深度带内的墙/玻璃/板片（柱是骨架不入
##   带），按深度升序、同深度速度降序，取档位占比、深度截断。
## - 额外批活选：强档下子体躺稳后，按当前离地高度升序、高度
##   上限内活选（阶段四调参史：预选片在子体斜靠姿态下可达
##   4.8m，必须执行时刻活选）。

var _params: Dictionary = {}

func setup(params: Dictionary) -> void:
	_params = params

## samples_world: 刚体采样点当前世界坐标；field_fn(p)->Vector3
## 给出该点速度；com_world: 刚体质心世界坐标。
func predict_intensity(samples_world: Array, field_fn: Callable,
		com_world: Vector3) -> float:
	if samples_world.is_empty():
		return 0.0
	var min_y := 1e9
	for p in samples_world:
		min_y = minf(min_y, (p as Vector3).y)
	var band_h := float(_params["impact"]["band_height_m"])
	var inten := 0.0
	for p in samples_world:
		var pw := p as Vector3
		if pw.y > min_y + band_h:
			continue
		var v: Vector3 = field_fn.call(pw)
		inten = maxf(inten, maxf(0.0, -v.y))
	var cv: Vector3 = field_fn.call(com_world)
	inten = maxf(inten, maxf(0.0, -cv.y) * 0.8)
	return inten

## 制定一个块体的损伤计划。
## frags: [{fid, kind, rest_pos(Vector3), min_h(当前最低点离地),
##         down_speed(当前向下速度，运动学量)}]
## entity_min_h: 块体当前最低点离地高度。
## 返回 {tier, intensity, band:[fid], split:bool}；split 只给
## 「档位允许」的结论，能否真裂由场景按块体层数（≥2 层才有
## 内部楼层界）裁决，边界位置也由场景在静止系里选。
func make_plan(frags: Array, entity_min_h: float, intensity: float,
		rules: CollapseFailureRules) -> Dictionary:
	var tier := rules.impact_tier(intensity)
	var imp: Dictionary = _params["impact"]
	var band_frac: Array = imp["band_frac"]
	var band_depth: Array = imp["band_depth_m"]
	var h_cap := float(imp["band_h_cap_m"])
	var cand: Array = []
	for f in frags:
		if String(f["kind"]) not in ["wall", "glass", "slab"]:
			continue
		# 碎裂带只从已进入触地包络的碎片里选：长块体倾斜触地时，
		# 其远端碎片按深度口径虽在带内、世界高度却可达数米——
		# 在那里脱落就是高空解体，禁止（活选口径同额外批先例）
		if float(f["min_h"]) > h_cap:
			continue
		cand.append({"fid": int(f["fid"]),
			"depth": float(f["min_h"]) - entity_min_h,
			"spd": float(f["down_speed"])})
	cand.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["depth"]) - float(b["depth"])) > 0.05:
			return float(a["depth"]) < float(b["depth"])
		return float(a["spd"]) > float(b["spd"]))
	var target := int(round(float(band_frac[tier]) * float(frags.size())))
	var cap := float(band_depth[tier])
	var band: Array = []
	for c in cand:
		if band.size() >= target:
			break
		if float(c["depth"]) > cap:
			break
		band.append(int(c["fid"]))
	return {"tier": tier, "intensity": intensity, "band": band,
		"band_target": target, "split": tier >= 1}

## 强档额外批的候选计数（计划期只定数量，执行期活选具体片）。
func extra_count(piece_frag_count: int, tier: int) -> int:
	if tier < 2:
		return 0
	return int(round(float(_params["impact"]["extra_frac"]) \
		* float(piece_frag_count)))

## 执行期活选：从候选 [{fid, min_h}] 中按当前离地升序取 want
## 片，只取 ≤ h_cap 的（高度按构造达标）。
func pick_extra(cands: Array, want: int) -> Array:
	var cap := float(_params["impact"]["extra_h_cap_m"])
	var sorted := cands.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["min_h"]) < float(b["min_h"]))
	var out: Array = []
	for c in sorted:
		if out.size() >= want:
			break
		if float(c["min_h"]) <= cap:
			out.append(int(c["fid"]))
	return out
