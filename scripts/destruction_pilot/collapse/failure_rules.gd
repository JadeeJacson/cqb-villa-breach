class_name CollapseFailureRules
extends RefCounted

## 涌现倒塌 · 失效规则（阈值判定，纯函数式：参数注入、无状态
## 之外不持有任何场景/节点引用）。规则与参数分离：本类只回答
## 「量到了没有」，不回答「到了之后怎么演」——执行归场景与
## body_manager，事件后对剩余结构的重算由场景重新调用
## load_monitor 完成（连锁由此产生，不在本类里写死）。

var _params: Dictionary = {}

func setup(params: Dictionary) -> void:
	_params = params

## 截面失效：监视结果中 ratio ≥ 阈值且未失效过的截面 -> 事件。
## already_failed: {cut: true}（由场景按连通体维护）。
func section_events(eval_result: Dictionary, already_failed: Dictionary) -> Array:
	var thr := float(_params["monitor"]["section_ratio_threshold"])
	var out: Array = []
	for sec in eval_result["sections"]:
		var cut := int(sec["cut"])
		if already_failed.has(cut):
			continue
		if float(sec["ratio"]) >= thr:
			out.append({"type": "section_fail", "cut": cut,
				"height_m": float(sec["height_m"]),
				"demand_kNm": float(sec["demand_kNm"]),
				"capacity_kNm": float(sec["capacity_kNm"]),
				"ratio": float(sec["ratio"])})
	return out

## 冲击分档（阶段四标定口径，阈值在参数里）：0 弱 / 1 中 / 2 强
func impact_tier(intensity: float) -> int:
	var imp: Dictionary = _params["impact"]
	if intensity >= float(imp["pred_strong_mps"]):
		return 2
	if intensity >= float(imp["pred_med_mps"]):
		return 1
	return 0

## 连锁第二环：已落地的块体被后落块体砸中时是否再破碎。
## striker_speed 用撞击方最低带采样下行速度（运动学状态量，
## 非接触冲量——阶段三/四教训：接触采样不可靠）。
func restrike_ok(striker_speed: float, striker_mass: float,
		target_mass: float, target_rebreaks: int) -> bool:
	var ch: Dictionary = _params["chain"]
	if target_rebreaks >= int(ch["max_rebreaks_per_body"]):
		return false
	if striker_speed < float(ch["restrike_min_intensity_mps"]):
		return false
	if target_mass <= 0.0:
		return false
	return striker_mass >= float(ch["restrike_min_mass_ratio"]) * target_mass
