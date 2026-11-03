extends RefCounted
## S4 自适应导演（GAMEPLAY-SYSTEMS-PLAN 的三条硬约束，逐条落地）：
##
##   决定性：种子 = 关卡种子 ⊕ 档案摘要。同一局里每个杠杆每问必同值——
##           这里没有任何 randf，只有整数散列；两次进同一张图（同种子同档案）
##           得到同一组杠杆，回放与回归都复核得了。
##   公平：  只拨「感觉」类杠杆——听觉警觉、接敌犹豫、士气打击。不碰命中率、
##           不刷人不减人、不改任务契约：它调节的是压力曲线，永远不会替任何
##           一边扣扳机。
##   有上限：任一杠杆夹在 [0.7, 1.3]（±30%），clamp30 是唯一出口。
##
## 默认关（GameState.adaptive，O 热键切）：消费侧全部判开关，默认档逐字不变
## ——verify 的警觉精确值断言就是默认档的哨兵。杠杆的"值"没有回歸背书，
## 它们是手感，最终以制作人窗口里的判定为准。
##
## 消费点清单（2026-11-03 P4-3 S3 补账，五条调参通道的总账在 game_state.gd
## DIFF_PLAN 上方）：全部经 enemy.gd 的 _ad(key)，共三键五处——
##   hear     → enemy._on_heard 的警觉累加（与难度 hear、时段 hear 相乘）
##   morale   → enemy 的 shout_morale_hit 结算与两处目击同伴倒地
##   hesitate → enemy._enter_combat 的接敌开火冷却
## 新杠杆先在这里登记消费点，再去 enemy.gd 接线。

const CLAMP_LO := 0.7
const CLAMP_HI := 1.3

## 档案摘要：把"这个玩家最近打得怎么样"折成一个稳定整数。
## 取的都是跨局累计量（runs/wins/成就数/徽章数），不含单局随机量；
## 新存档档案全 0，摘要只由种子决定——一样公平。
static func digest(mission_seed: int, career: Dictionary) -> int:
    var h := mission_seed
    for k in ["runs", "wins", "badges", "ach"]:
        var v: Variant = career.get(k, 0)
        var n := int(v.size()) if v is Dictionary or v is Array else int(v)
        h = h * 31 + n
    return h

## 唯一的出口：任一杠杆永远在 ±30% 内
static func clamp30(v: float) -> float:
    return clampf(v, CLAMP_LO, CLAMP_HI)

## 杠杆值：(name, digest) 相同必同值。整数散列把 name 混进种子，摊平到 ±30%。
static func lever(name: StringName, digest_val: int) -> float:
    var base: int = String(name).hash() & 0xFFFF
    var h: int = digest_val ^ (base * 0x9E3779B1)
    h = (h ^ (h >> 13)) * 0x85EBCA6B
    h = h ^ (h >> 16)
    var frac := float(absi(h) % 10001) / 10000.0
    return clamp30(1.0 + (frac * 2.0 - 1.0) * 0.3)
