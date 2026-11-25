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
