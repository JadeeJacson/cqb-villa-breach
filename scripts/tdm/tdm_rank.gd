extends RefCounted
## TDM 本地段位（P2-3）：8 段（青铜→传奇），按每局表现分升降。
## 纯本地评级，走 TdmCareer 独立账，不碰主游戏平衡、不接联机。
## 段位由累计分推导（不单列字段存），明文改档也不会出现「段位与分数不符」。

const TIERS: Array[Dictionary] = [
    {"name": "青铜", "min": 0, "color": "a87b52"},
    {"name": "黑铁", "min": 120, "color": "8f9aa6"},
    {"name": "白银", "min": 300, "color": "c9d3dc"},
    {"name": "黄金", "min": 540, "color": "d9b44a"},
    {"name": "铂金", "min": 840, "color": "6fc9c2"},
    {"name": "钻石", "min": 1200, "color": "7fa9e8"},
    {"name": "大师", "min": 1650, "color": "c08fe0"},
    {"name": "传奇", "min": 2200, "color": "e8a44a"},
]


## 每局表现分：胜 +26 / 负 −12 / 平 +6，K-D 每净杀 +3（封顶 ±30），
## 连杀 5/8/10 额外 +6/+14/+24；单局净分钳在 [−18, 80]，防刷分一局跳段。
static func points_for(result: Dictionary) -> int:
    var winner := int(result.get("winner", -1))
    var team := int(result.get("player_team", 0))
    var base := 6
    if winner >= 0:
        base = 26 if winner == team else -12
    var kd := clampi((int(result.get("kills", 0)) - int(result.get("deaths", 0))) * 3, -30, 30)
    var streak := int(result.get("streak", 0))
    var bonus := 24 if streak >= 10 else 14 if streak >= 8 else 6 if streak >= 5 else 0
    return clampi(base + kd + bonus, -18, 80)


static func tier_for(points: int) -> Dictionary:
    var found: Dictionary = TIERS[0]
    for row: Dictionary in TIERS:
        if points >= int(row.min):
            found = row
    return found


static func name_for(points: int) -> String:
    return String(tier_for(points).name)


static func color_for(points: int) -> Color:
    return Color(String(tier_for(points).color))


## 下一段进度：{tier, next, have, need, pct}；满段 next 为空、pct=1。
static func progress(points: int) -> Dictionary:
    var index := 0
    for i in TIERS.size():
        if points >= int(TIERS[i].min):
            index = i
    var tier: Dictionary = TIERS[index]
    if index + 1 >= TIERS.size():
        return {"tier": String(tier.name), "next": "", "have": points,
            "need": points, "pct": 1.0, "index": index}
    var lo := int(tier.min)
    var hi := int(TIERS[index + 1].min)
    return {"tier": String(tier.name), "next": String(TIERS[index + 1].name),
        "have": points - lo, "need": hi - lo,
        "pct": clampf(float(points - lo) / float(maxi(hi - lo, 1)), 0.0, 1.0),
        "index": index}


## 结算单行摘要：段位 · 段内进度 · 表现分（与 TdmCareer.summary_line 拼接）。
static func summary_line(career: Dictionary) -> String:
    var points := int(career.get("rank_points", 0))
    if int(career.get("matches", 0)) <= 0 and points <= 0:
        return ""
    var p := progress(points)
    var head := "段位 · %s" % String(p.tier)
    if not String(p.next).is_empty():
        head += " %d/%d → %s" % [int(p.have), int(p.need), String(p.next)]
    else:
        head += " · 满段"
    return "%s（%d 分）" % [head, points]
