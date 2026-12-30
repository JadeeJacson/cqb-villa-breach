extends RefCounted

const CLASSIC := "classic"
const MOBILE := "mobile"
const STYLES := [CLASSIC, MOBILE]
const DEFAULT := MOBILE


static func validated(value: Variant) -> String:
    return String(value) if value is String and value in STYLES else DEFAULT


static func display_name(style: String) -> String:
    return "经典 · CF" if style == CLASSIC else "机动 · COD"


static func description(style: String) -> String:
    if style == CLASSIC:
        return "无冲刺 / 无开镜 / 无投掷 · 腰射压枪 · 无属性特长和连杀支援"
    return "冲刺 / 开镜 / 滑铲（冲刺中按蹲） · 技能特长与连杀支援 · G 闪光 / B 破片"


static func movement_speed(kind: String, crouched: bool) -> float:
    if crouched:
        return 2.1
    match kind:
        "knife": return 5.6
        "pistol", "smg": return 5.0
        "shotgun", "launcher": return 4.3
        _: return 4.7


static func classic_spread(data: WeaponData, speed: float, airborne: bool) -> float:
    var movement := clampf(speed / movement_speed(String(data.model_kind), false), 0.0, 1.0)
    var spread := 0.18 + movement * 1.8 + (3.0 if airborne else 0.0)
    if data.pellets > 1:
        spread += data.spread_hip_deg * 0.7
    return spread


## 机动风格散布法（2026-12-08 制作人口径）：腰射收紧、举到位归零，代价全交给后坐。
## ads≥0.92 时为 0 度 —— 配合 spray_pattern 关闭，子弹严格沿准星走（指哪打哪）。
## 这条同时是 HUD 准星动态散布的算法（weapon_manager.current_spread_px 走同一个钩子），
## 准星显示的圈 = 真实锥，不再有两份口径。
static func mobile_spread(data: WeaponData, ads: float, speed: float,
        airborne: bool, sliding: bool) -> float:
    var hold := clampf((ads - 0.30) / 0.62, 0.0, 1.0)
    var off := 1.0 - hold
    var cone := data.spread_hip_deg * 0.55 * off
    cone += clampf(speed * 0.16, 0.0, 1.1) * off
    if airborne:
        cone += 1.3 * off
    if sliding:
        cone += 1.1 * off
    return cone


# 相机后坐倍率（弹道不再偏离准星后，"准星上抬"只能由相机抬量表达，所以按枪族补偿
# 射速差）。实测平台值（probe_player_feel，整匣扫射 2.6s）：AK ≈ 4.8°、AR15 ≈ 5.5°、
# VK9 ≈ 3.5°、P-17 ≈ 1.8°、M870 单发上跳 ≈ 4°（泵动靠恢复回落）。
# 抬的绝对量仍吃每把枪自己的 recoil_vert/horiz（含配件修正），枪与枪的差别不被抹平。
const MOBILE_RECOIL_VERT := {
    "rifle": 5.5, "smg": 4.8, "pistol": 2.0, "shotgun": 1.5, "sawed": 1.5, "launcher": 1.4,
}
# 横向只温和放大：随机游走没有恢复项，给到和垂直一样会把准星甩到方向上去。
const MOBILE_RECOIL_HORIZ := 3.0
const MOBILE_SHAKE := {
    "rifle": 1.8, "smg": 1.6, "pistol": 1.4, "shotgun": 1.6, "sawed": 1.6, "launcher": 1.5,
}


static func mobile_recoil_vert(kind: String) -> float:
    return float(MOBILE_RECOIL_VERT.get(kind, 3.0))


static func mobile_recoil_horiz(kind: String) -> float:
    return minf(mobile_recoil_vert(kind), MOBILE_RECOIL_HORIZ)


static func mobile_shake_scale(kind: String) -> float:
    return float(MOBILE_SHAKE.get(kind, 1.5))
