extends RefCounted
## BotProfile 加载器（Bot 学习 P2 第一件：参数收口）。
##
## 一份档案 = data/telemetry/bot_profiles/<profile_id>.json，结构照设计
## 文档 10.2：{profile_id, derived_from, version, classes{兵种段}}。
## 运行时只读、全进程缓存一份；敌人/搭档出生时按兵种段取参数，
## 导演杠杆（adaptive_director）在档案值之上再乘 ±30%，两层分开记账。
##
## 缺文件/缺段/缺键一律回落：请求 id → baseline_v0 → 空段（调用方用
## 各自的代码现值作 default），所以档案系统坏掉时行为等于没有它。
## 不注册 class_name：headless 下全局类表可能没更新，调用方一律 preload
## （与 cover_survey / defense_plan_runtime 同规）。

const DIR := "res://data/telemetry/bot_profiles/"
const BASELINE_ID := "baseline_v0"

static var _cache: Dictionary = {}   # profile_id -> 解析后的整份档案（{} = 读不到）


static func profile_path(profile_id: String) -> String:
	return DIR + profile_id + ".json"


static func load_profile(profile_id: String) -> Dictionary:
	if _cache.has(profile_id):
		return _cache[profile_id]
	var out: Dictionary = {}
	var path := profile_path(profile_id)
	# 测试/进化工具口：环境变量 CQB_BOT_PROFILE_DIR 指向仓外目录时优先从
	# 那里读（进化候选档案不入仓）；未设时行为与从前逐字一致。
	var ext_dir := OS.get_environment("CQB_BOT_PROFILE_DIR")
	if ext_dir != "" and FileAccess.file_exists(ext_dir.path_join(profile_id + ".json")):
		path = ext_dir.path_join(profile_id + ".json")
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				out = parsed
	_cache[profile_id] = out
	return out


## 当前生效档案的某兵种段。GameState.bot_profile_id 是唯一选择面；
## 段不存在时回落 baseline 的同名段，再没有就空段。
static func segment(class_key: String) -> Dictionary:
	var id := GameState.bot_profile_id
	var prof := load_profile(id)
	var classes: Dictionary = prof.get("classes", {}) if prof.get("classes") is Dictionary else {}
	if classes.has(class_key):
		return classes[class_key]
	if id != BASELINE_ID:
		var base := load_profile(BASELINE_ID)
		var bc: Dictionary = base.get("classes", {}) if base.get("classes") is Dictionary else {}
		if bc.has(class_key):
			return bc[class_key]
	return {}


## 段内取一个数值参数；缺键返回 default（调用方传代码现值，保零漂移）。
static func param(class_key: String, key: String, default: float) -> float:
	var seg := segment(class_key)
	return float(seg.get(key, default)) if seg.has(key) else default


## 本局档案身份（遥测/结算落账用）。
static func describe() -> Dictionary:
	var id := GameState.bot_profile_id
	var prof := load_profile(id)
	return {
		"profile_id": id,
		"derived_from": String(prof.get("derived_from", "")),
		"version": int(prof.get("version", 0)),
	}
