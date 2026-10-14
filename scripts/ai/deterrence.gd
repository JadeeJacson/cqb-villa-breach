extends RefCounted
## 威慑度（2.4，2026-10-13 制作人拍板）：按**每次遭遇**算一次 0..1 的分数，
## 分数过性格阈值就进 HESITATE（犹豫：枪口下垂 0.5~1s），撑完就举手 ——
## 不再只有"士气磨到底线"一条路。
##
## 铁律（审查稿 2.4 原文）：**纯函数，参数集中在这一张表**；enemy.gd 只负责
## 收集情境真值，不许在状态机里散落加减分硬编码。改手感 = 改这张表。
##
## 目标区间（4A 量具口径，verify 钉住）：
##   A 背后当面喊话 ~80% ｜ B 闪光+突入+喊话 ~70% ｜ C 掩体后已戒备 ~15% ｜ 死硬 ≤5%

## 情境 → 加减分。键名即 enemy.gd `_deterrence_features()` 收集的特征名。
const TABLE := {
    "caught_off_guard": 0.35,    # 出其不意：他没戒备/背对，你突然出现在约 3m 内
    "player_advantage": 0.15,    # 人数优势：他看到的我方持枪人数 > 身边还在的同伴
    "flash_blinded": 0.25,       # 闪光致盲中
    "wounded_half": 0.12,        # 血量低于一半
    "wounded_quarter": 0.10,     # 低于四分之一（与半血叠加 = 0.22）
    "friend_down_recent": 0.15,  # 同伴 10s 内倒下或投降（传染）
    "shout_received": 0.20,      # 当面喊话（同一声喊里结算）
    "in_cover_alerted": -0.30,   # 已在掩体后且对玩家戒备
    "friends_firing": -0.20,     # 身边同伴还在开火
    # "last_room": -0.15         # 退到最后一间房（背水死扛）—— 要等地图数据描述给出
    #                            #  房间从属（第 5 批地基）才能判，先不启用。
}

## 性格阈值：分数 ≥ 阈值 → 进犹豫。
## 死硬 0.95：只有 闪光(0.25)+出其不意(0.35)+喊话(0.20)+半血(0.12) ≈ 0.92 的完整
## 组合贴着线 —— 实际上要再加人数优势才够，符合"基本不投降 ≤5%"。
## 普通 0.55：出其不意+喊话（0.55）恰好压线 —— A 场景全员（除死硬）举手 ≈ 75~80%。
## 动摇 0.35：一声出其不意的喊就跪，或者单纯"半血+传染"。
const TEMPER_THRESHOLD := {
    "hard": 0.95,
    "normal": 0.55,
    "wavering": 0.35,
}

## 性格占比（2026-10-13 制作人拍板默认 25/50/25）：死硬 / 普通 / 动摇。
## 占的是全局 RNG 流（builders 在 spawn_enemies 前已 seed(pending_seed)），
## 同一种子同一张图性格可复现。
const TEMPER_HARD_P := 0.25
const TEMPER_WAVER_P := 0.25     # 普通居中：roll < 0.25 死硬，< 0.75 普通，其余动摇

## 犹豫时长（秒）：举手前枪口下垂，玩家能读出来；这段里喊话=白捡，开枪=ROE。
const HESITATE_MIN := 0.5
const HESITATE_MAX := 1.0

## 掩体后已戒备时，被准心指着不再全额掉士气（他觉得墙挡得住）：
## aim_drain 乘这个系数 —— C 场景（对峙 4~6s 窗口）因此只有动摇者中段才可能磨穿。
const COVERED_AIM_DRAIN := 0.35

static func evaluate(features: Dictionary) -> float:
    var s := 0.0
    for k in features:
        if features[k] and TABLE.has(k):
            s += float(TABLE[k])
    return clampf(s, 0.0, 1.0)

## temper: 0=死硬 1=普通 2=动摇（enemy.Temper）
static func threshold(temper: int) -> float:
    match temper:
        0: return float(TEMPER_THRESHOLD["hard"])
        2: return float(TEMPER_THRESHOLD["wavering"])
        _: return float(TEMPER_THRESHOLD["normal"])

## 按占比 roll 一个性格（吃全局 RNG 流，调用方负责 seed）。
static func roll_temper() -> int:
    var r := randf()
    if r < TEMPER_HARD_P:
        return 0
    if r < TEMPER_HARD_P + 0.5:
        return 1
    return 2
