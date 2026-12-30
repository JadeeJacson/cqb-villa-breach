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
## DIFF_PLAN 上方）：全部经 enemy.gd 的 _ad(key)——
##   hear     → enemy._on_heard 的警觉累加（与难度 hear、时段 hear 相乘）
##   morale   → enemy 的 shout_morale_hit 结算与两处目击同伴倒地
##   hesitate → enemy._enter_combat 的接敌开火冷却
## 新杠杆先在这里登记消费点，再去 enemy.gd 接线。
##
## P1 后半新增两杠杆（Bot 学习设计 5.1）——与上面三键的本质区别：**不走
## lever() 的纯散列摊平**，值由玩家真实战绩算出的压力输入（pressure_input）
## 单调映射，样本不足恒 1.0：
##   press    → enemy._decide_combat_move 老路径有视线横移时的前压步长
##              （dist>10 的 +1.0m 前压分量 × press；战术层掩体路径不经此式，
##              压不到，口径见 P1_WIRING_REPORT）
##   relocate → enemy._tick_combat 的换位拍子间隔（randf_range(1.4,2.4) /
##              relocate：值越大拍子越短、换位越勤；仍是同一条 randf 流，
##              只缩放结果，不多消耗随机数）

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
    # P1 后半：技能分（career.skill，见 skill_estimate）也喂进摘要——只在
    # 档案里真有这个字段时才折入，旧档（无 skill 字段）摘要与接线前逐字
    # 一致；一旦 apply_career 写下首个技能分，同种子同档案的 hear/morale/
    # hesitate 值会随之变（影响面见 P1_WIRING_REPORT 的 digest 单列账）。
    if career.has("skill"):
        h = h * 31 + int(career.get("skill", 0))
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


## ============================================================
## P1 后半：压力输入（press / relocate 的值来源）与玩家技能估计（设计 5.4）
## ============================================================

## 逐局滚动账的窗口（与设计 5.4 的「最近 20 局」同口径）。
const RECENT_WINDOW := 20
## 压力输入的最小有效局数：不足时两杠杆恒 1.0（不拿样本不足装样子）。
const PRESSURE_MIN_ROUNDS := 5

static var _rank_order := {"S": 4, "A": 3, "B": 2, "C": 1, "F": 0}


## 滚动账里获胜局的速度分：time / par_s（par_s = 该图 S 线秒数，
## GameManager 结算时写进 result、apply_career 落进 recent_results）。
## 比值 <=0.4 → 1 分（远快于 S 线），>=1.2 → 0 分，中间线性。
## 无可用获胜局（没赢过或 par 缺失）返回 -1（该分量不计，见调用方口径）。
static func _speed_score(recent: Array) -> float:
    var sum := 0.0
    var n := 0
    for r in recent:
        if not r is Dictionary:
            continue
        if not bool(r.get("won", false)):
            continue
        var par := float(r.get("par_s", 0.0))
        var t := float(r.get("time", 0.0))
        if par > 0.0 and t > 0.0:
            sum += t / par
            n += 1
    if n == 0:
        return -1.0
    return clampf((1.2 - sum / float(n)) / 0.8, 0.0, 1.0)


## 压力输入 0..1：玩家最近打得越好（赢得多、清得快），守军越要前压/勤换位。
##   pressure = 0.65 × 胜率 + 0.35 × 速度分（速度分不可用时该项记 0）
## 数据源只有 career.recent_results（apply_career 维护的最近 20 局滚动账，
## 每条 {won, time, par_s, mission, rank}）——这是本仓库唯一真实的逐局账：
## career 的 runs/wins 是终身累计（不是「最近」），records 是 TOP5 佳绩榜
## （按评级排序、无 mission/par 字段），两者都不冒充最近战绩。
## 有效局（形状合格的条目）< PRESSURE_MIN_ROUNDS → 返回 -1.0 哨兵。
## 决定性：只读 career 内容，同档案必同值，无随机、无时钟。
static func pressure_input(career: Dictionary) -> float:
    var raw: Variant = career.get("recent_results", [])
    var recent: Array = raw if raw is Array else []
    var n := 0
    var wins := 0
    for r in recent:
        if r is Dictionary:
            n += 1
            if bool(r.get("won", false)):
                wins += 1
    if n < PRESSURE_MIN_ROUNDS:
        return -1.0
    var speed := _speed_score(recent)
    return clampf(0.65 * (float(wins) / float(n)) + 0.35 * maxf(speed, 0.0), 0.0, 1.0)


## 压力 → 杠杆：以 pressure=0.5 为中性点 1.0，线性映射后过 clamp30 唯一出口。
## press 满幅（0→0.7 / 1→1.3）；relocate 稍钝（斜率 0.45，界内不触顶）。
## pressure < 0（样本不足哨兵）→ 恒 1.0。
static func pressure_lever(name: StringName, pressure: float) -> float:
    if pressure < 0.0:
        return 1.0
    var span := 0.6 if name == &"press" else 0.45
    return clamp30(1.0 + (pressure - 0.5) * span)


## 玩家技能估计 v1（设计 5.4）：0–100 分，只用真实可得的数据，分量缺失就
## 从公式里去掉并按在场分量权重归一化（不许用算不出来的指标凑数）：
##   胜率        权重 40  recent_results 胜率；无滚动账时回落 career 累计 wins/runs
##   清图速度    权重 25  _speed_score（需滚动账里有带 par 的获胜局，否则缺席）
##   最高评级    权重 15  career.best 的序数 / 4（S=1.0 … F=0）
##   成就存量    权重 20  career.ach 项数 / ach_of（分母缺失时以 20 项封顶计）
## 设计 5.4 列的其余指标——接敌交换比、受伤/击杀比、搜点覆盖率、投掷
## 有效率——在本仓库没有任何跨局数据源（逐局明细只存在于单局 result 与
## 遥测 JSONL，career/records 都不存），本版一律不计，待滚动账扩容后再议。
## 返回 {"score": int, "tier": String, "rounds": 有效局数, "win_rate": float}。
static func skill_estimate(career: Dictionary) -> Dictionary:
    var parts: Array = []  # [weight, value]
    var raw: Variant = career.get("recent_results", [])
    var recent: Array = raw if raw is Array else []
    var n := 0
    var wins := 0
    for r in recent:
        if r is Dictionary:
            n += 1
            if bool(r.get("won", false)):
                wins += 1
    var win_rate := -1.0
    if n > 0:
        win_rate = float(wins) / float(n)
    elif int(career.get("runs", 0)) > 0:
        win_rate = float(int(career.get("wins", 0))) / float(int(career.get("runs", 0)))
    if win_rate >= 0.0:
        parts.append([40.0, win_rate])
    var speed := _speed_score(recent)
    if speed >= 0.0:
        parts.append([25.0, speed])
    parts.append([15.0, float(int(_rank_order.get(str(career.get("best", "F")), 0))) / 4.0])
    var ach: Variant = career.get("ach", {})
    var ach_n := float((ach as Dictionary).size()) if ach is Dictionary else 0.0
    var ach_of := float(int(career.get("ach_of", 0)))
    parts.append([20.0, clampf(ach_n / ach_of, 0.0, 1.0) if ach_of > 0.0 else clampf(ach_n / 20.0, 0.0, 1.0)])
    var wsum := 0.0
    var vsum := 0.0
    for p in parts:
        wsum += float(p[0])
        vsum += float(p[0]) * float(p[1])
    var score := int(round(clampf(vsum / wsum, 0.0, 1.0) * 100.0)) if wsum > 0.0 else 0
    return {"score": score, "tier": skill_tier_name(score),
        "rounds": n, "win_rate": maxf(win_rate, 0.0)}


## 分数段 → 档名（与设计 6.5 的四档同名：新兵 / 老练 / 精英 / 王牌）。
static func skill_tier_name(score: int) -> String:
    if score >= 75:
        return "王牌"
    if score >= 50:
        return "精英"
    if score >= 25:
        return "老练"
    return "新兵"
