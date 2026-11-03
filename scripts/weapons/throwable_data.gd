class_name ThrowableData
extends RefCounted
## 投掷物数据表（与 WeaponData.CATALOG 同构的家底收口，2026-11-03 P4-1）：
## kind → 全部 gameplay 参数一处定义。此前引信/伤害曲线/致盲参数/初速/库存
## 散在 throwable / enemy / hud / weapon_manager / buddy 六个文件里写死，
## 加一种投掷物要改六处且无清单可依；此后 Throwable 与所有消费方只读这张表。
## 本轮只搬家不改数值（敌方安全门 FLUSH_* 是 enemy 自己的投放策略，不在此表）。

const CATALOG := {
	"flash": {
		"fuse": 1.7,                # 引信（秒，自撒手起算）
		"stock": 4,                 # 玩家默认携带量
		"throw_speed": 9.0,         # 直投初速（水平）+ throw_up 上抛分量
		"throw_up": 2.4,
		"gap_speed": 4.5,           # 门缝塞投初速 + gap_up
		"gap_up": 1.1,
		# 敌人受闪（enemy._on_explosion 读）
		"blind_radius": 9.5,        # 超过此距不致盲
		"blind_close": 3.0,         # 此距内不看面向、必盲
		"blind_dot": 0.05,          # 面向判定：视线与爆点方向点积门槛
		"blind_min": 3.8,           # 致盲时长随机带（秒）
		"blind_max": 4.8,
		# 玩家受闪（hud._on_explosion 读；白屏峰值等纯演出参数仍留在 hud）
		"player_radius": 7.0,
		"player_close": 3.0,
		"player_dot": 0.15,
	},
	"frag": {
		"fuse": 2.1,
		"stock": 3,
		"throw_speed": 9.0,
		"throw_up": 2.4,
		"gap_speed": 4.5,
		"gap_up": 1.1,
		# 破片结算曲线（explosion_damage 读）：敌人/人质走主曲线，
		# 玩家/搭档走 player 曲线（友伤较轻）；爆炸不分投掷者阵营。
		"dmg_peak": 95.0,           # 主曲线中心伤害，线性衰减到 dmg_floor
		"dmg_floor": 12.0,
		"lethal_radius": 6.5,       # 主曲线半径；之外到 suppress_radius 只压制
		"suppress_radius": 11.0,
		"suppress_amount": 0.7,
		"player_peak": 42.0,
		"player_floor": 4.0,
		"player_radius": 5.0,
		"hostage_safe_radius": 4.5, # 搭档破片命令的拒投半径（buddy 读）
	},
}


static func spec(kind: String) -> Dictionary:
	return CATALOG.get(kind, {})


static func fuse(kind: String) -> float:
	return float(spec(kind).get("fuse", 2.0))


static func stock(kind: String) -> int:
	return int(spec(kind).get("stock", 0))


static func kinds() -> Array:
	return CATALOG.keys()
