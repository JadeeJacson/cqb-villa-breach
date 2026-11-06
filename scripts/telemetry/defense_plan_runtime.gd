extends RefCounted
## Bot 学习 P1 后半 · DefensePlan 运行时加载器（设计 5.2 的接线层）。
##
## 职责只有三件：读计划、夹倍率、做决定性加权抽选。
##
## 【回退红线】开关关（GameState.defense_adaptation=false）/ 无计划文件 /
## 格式不符 → 本对象保持空计划（active()=false），所有 builder 走
## baseline_order() 的原抽法，分配序列与接线前逐字一致（verify_defense_wiring
## 第 1 组断言钉住）。抽选只用整数散列派生均匀数，不碰全局 RNG、也不碰
## builder 自己的局部 rng —— 布点随机流一个数都不多消耗。
##
## 【决定性】种子组成（seed_mix）：关卡种子 sd ⊕ 计划 audit.inputs_digest
## ⊕ S4 档案摘要 Adaptive.digest(sd, career)。同种子同档案同计划必得同一
## 分配。用 inputs_digest（16 位 hex 字符串）而不是计划里的 64 位整数 digest，
## 是因为后者经 JSON 解析会落到 float 精度里，不可作精确种子。
##
## 【夹具】加载时二次夹（不信任文件）：站位倍率夹 [0.5, 2.0] 后再过保底
## （< 基线 1/3 抬到 1/3，与生成器 §2.1 同规则）；floor_unknown 站位强制 1.0；
## 巡逻倍率夹 [1.0, 1.5]（只上调冷门、主路线不减少）；投掷微调只收
## item=="flash" 且 |delta|==1 的条目，其余丢弃。
##
## 【投掷微调的实况】本仓库敌人没有闪光库存：进攻闪光是噩梦档冷却制能力
## （enemy._tick_stun），逼掩体破片雷同理（_tick_flush），两条路都没有
## 「配几颗」的量。加载器只解析、校验并把条目交给遥测记账，本包不伪造
## 消费点——详见 P1_WIRING_REPORT 的降级说明。
##
## 不注册 class_name（仓库惯例）：消费方一律 preload。

const Adaptive = preload("res://scripts/world/adaptive_director.gd")

const DIR := "res://data/telemetry/defense_plans/"
const FORMAT := "cqb.defense_plan"
const MULT_LO := 0.5
const MULT_HI := 2.0
const FLOOR_MIN := 1.0 / 3.0
const PATROL_LO := 1.0
const PATROL_HI := 1.5
## 遥测反推站位（derived.*）与运行时刷怪点的按位对齐半径：
## 生成器聚类半径就是 1.5m，对齐取 1.6m 留一线浮点余量。
const MATCH_RADIUS := 1.6

var map_id := ""
var version := 0
var inputs_digest := ""
var _stations: Dictionary = {}        # id -> {"multiplier": float, "floor": int, "pos": Vector3}
var _station_rows: Array = []         # 按 id 排序的站位行（按位对齐用）
var _patrols: Dictionary = {}         # route id -> multiplier
var throwable_tweak: Dictionary = {}  # 已触发且通过校验的投掷微调（可能为空）


## 开局装配：on=false 或计划无效 → 返回 false 且本对象为空计划。
func setup(p_map_id: String, on: bool) -> bool:
	map_id = p_map_id
	if not on:
		return false
	var path := DIR + p_map_id + ".json"
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return false
	return load_from_dict(parsed, p_map_id)


## 计划字典 → 本对象（setup 的后半段单列：verify 喂构造的坏计划验夹具，
## 不必往 res:// 里写临时文件）。
func load_from_dict(plan: Dictionary, p_map_id: String) -> bool:
	map_id = p_map_id
	if String(plan.get("format", "")) != FORMAT:
		return false
	if String(plan.get("map_id", "")) != p_map_id:
		return false
	version = int(plan.get("version", 0))
	if version < 1 or version > 2:
		return false
	inputs_digest = String((plan.get("audit", {}) as Dictionary).get("inputs_digest", ""))
	for row in plan.get("stations", []):
		if not row is Dictionary:
			continue
		var id := String(row.get("id", ""))
		if id == "":
			continue
		var mult := clampf(float(row.get("multiplier", 1.0)), MULT_LO, MULT_HI)
		if mult < FLOOR_MIN:
			mult = FLOOR_MIN
		if bool(row.get("floor_unknown", false)):
			mult = 1.0
		var pos_arr: Array = row.get("pos", [0.0, 0.0, 0.0])
		var entry := {
			"multiplier": mult,
			"floor": int(row.get("floor", -1)),
			"pos": Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])),
		}
		_stations[id] = entry
		_station_rows.append({"id": id, "multiplier": mult, "floor": entry["floor"], "pos": entry["pos"]})
	_station_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["id"]) < String(b["id"]))
	for row in plan.get("patrols", []):
		if row is Dictionary:
			_patrols[String(row.get("id", ""))] = clampf(float(row.get("multiplier", 1.0)), PATROL_LO, PATROL_HI)
	var tweak: Variant = plan.get("throwable_tweak", null)
	if tweak is Dictionary:
		var tw: Dictionary = tweak
		if String(tw.get("item", "")) == "flash" and absi(int(tw.get("delta", 0))) == 1:
			throwable_tweak = tw.duplicate(true)
	return not _stations.is_empty()


func active() -> bool:
	return not _stations.is_empty()


## 遥测/复盘用的计划身份（map/版本/digest/开关与生效状态）。
func describe() -> Dictionary:
	return {
		"map": map_id,
		"version": version,
		"inputs_digest": inputs_digest,
		"active": active(),
		"throwable_tweak": throwable_tweak,
	}


## 种子组成：sd ⊕ inputs_digest ⊕ 档案摘要（见头注）。
func seed_mix(mission_seed: int) -> int:
	var h := mission_seed
	h = h * 31 + int(inputs_digest.hash())
	h = h * 31 + Adaptive.digest(mission_seed, GameState.career)
	return h


func weight_for_id(id: String) -> float:
	var e: Variant = _stations.get(id, null)
	return float(e["multiplier"]) if e != null else 1.0


func floor_for_id(id: String) -> int:
	var e: Variant = _stations.get(id, null)
	return int(e["floor"]) if e != null else -1


## 按坐标对齐站位（derived 口径的图用）：最近站位在 MATCH_RADIUS 内才算命中。
## 返回 {"id": String, "multiplier": float, "floor": int}；未命中 id=""、倍率 1.0。
func match_by_pos(pos: Vector3) -> Dictionary:
	var best_id := ""
	var best_mult := 1.0
	var best_floor := -1
	var best_d := MATCH_RADIUS
	for row in _station_rows:
		var d := (row["pos"] as Vector3).distance_to(pos)
		if d <= best_d:
			best_d = d
			best_id = String(row["id"])
			best_mult = float(row["multiplier"])
			best_floor = int(row["floor"])
	return {"id": best_id, "multiplier": best_mult, "floor": best_floor}


func patrol_multiplier(route_id: String) -> float:
	return float(_patrols.get(route_id, 1.0))


## builder 统一入口：keys/weights 与站位池同序，amount 为本局要刷的人数。
## 未生效（关/无计划/格式不符）→ baseline_order；生效 → 加权抽选。
## count >= 池子大小时 select 返回全序（无人被选掉就无人被重排）。
func choose(keys: Array, weights: Array, amount: int, mix: int) -> Array:
	if not active():
		return baseline_order(keys.size(), amount)
	var cands: Array = []
	for i in keys.size():
		cands.append({"key": String(keys[i]), "weight": float(weights[i]) if i < weights.size() else 1.0})
	return select(cands, amount, mix)


## 原抽法（基线）：前 count 个下标，顺序不变。关开关时所有 builder 走这里，
## 与接线前的下标序列逐字一致——这是回退红线的实现本体，不是测试替身。
static func baseline_order(total: int, count: int) -> Array:
	var out: Array = []
	for i in mini(count, total):
		out.append(i)
	return out


## 决定性加权抽选（不放回）：candidates = [{"key": String, "weight": float}]，
## 返回入选下标并按原序排列（builder 按原序刷怪，kind/小队仍按刷怪序分配）。
## 算法 = 指数竞速（key = u^(1/w)，取最大 count 个），u 由种子散列派生；
## 单选（count==1）时概率恰为 w/Σw（verify 第 3 组按此验）。count>=总数返回全序。
func select(candidates: Array, count: int, mix: int) -> Array:
	var n := candidates.size()
	if count >= n:
		return baseline_order(n, n)
	if count <= 0:
		return []
	var scored: Array = []
	for i in n:
		var c: Dictionary = candidates[i]
		var u := _frac(mix, String(c.get("key", "")) + "#" + str(i))
		var w := maxf(float(c.get("weight", 1.0)), 0.0001)
		scored.append({"score": pow(u, 1.0 / w), "idx": i})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]))
	var picked: Array = []
	for j in count:
		picked.append(int(scored[j]["idx"]))
	picked.sort()
	return picked


## (mix, key) → (0,1) 均匀数：与 adaptive_director 同族的整数散列摊平。
static func _frac(mix: int, key: String) -> float:
	var h: int = mix ^ (int(key.hash()) * 0x9E3779B1)
	h = (h ^ (h >> 13)) * 0x85EBCA6B
	h = h ^ (h >> 16)
	return (float(absi(h) % 100000) + 0.5) / 100000.0
