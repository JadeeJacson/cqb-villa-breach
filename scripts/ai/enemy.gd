class_name Enemy
extends CharacterBody3D
const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")
## L2 敌人 AI：状态机（巡逻/警觉/交战/搜索/投降/逮捕/死亡）+ 视觉/听觉感知 +
## NavMesh 寻路 + 掩体 + 小队喊话 + 闪光致盲 + 遇门自动开门。
## 碰撞：layer=8（敌人），mask=1|2|4|8。

## 掩体调查层：现场量出「这格掩体贴着哪件家具、那件东西有多高」。
## 新脚本不注册 class_name（headless 靠编辑器写的全局类表），一律 preload。
const Cover = preload("res://scripts/ai/cover_survey.gd")
const Det = preload("res://scripts/ai/deterrence.gd")
const Ai = preload("res://scripts/ai/ai_common.gd")
var _stair_hop := preload("res://scripts/ai/stair_stall_hop.gd").new()
const Floors = preload("res://scripts/world/floors.gd")
## 潜行规则的听觉介质（hears.gd）：enabled 关着时 eff_radius 恒等半径，逐字零成本
const Hears = preload("res://scripts/core/hears.gd")
## S4 自适应导演（决定性/公平/±30%）：GameState.adaptive 关着时 _ad() 恒 1.0
const Adaptive = preload("res://scripts/world/adaptive_director.gd")
const BotProf = preload("res://scripts/ai/bot_profile.gd")
## Bot 学习 P0 遥测（只记账不参与判定；无记录器时一行空转）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")
## --perf 时给本 tick 与 rig 子段计毫秒（scripts/dev/physics_probe.gd），平时一次布尔判断
const PhysProbe = preload("res://scripts/dev/physics_probe.gd")

enum State { PATROL, SUSPICIOUS, ALERT, COMBAT, SEARCH, SURRENDER, ARRESTED, DEAD, HESITATE }
enum Kind { RIFLE, RUSH, MARKSMAN }

const GRAVITY := ActorKit.GRAVITY   # 单一真值在 ActorKit（P4-3 S1）
const PATROL_SPEED := 1.15
const SUSPICIOUS_SPEED := 1.9
const ALERT_SPEED := 1.55
const COMBAT_SPEED := 3.1

## 路线图第二阶段「NavMesh 寻路 + 动态避让」里避让的那半。
## 只有寻路时，两个 AI 一旦对上就只会顶着彼此磨：挤在同一个哨位上、在门的两侧互相推。
## 开引擎的 RVO 之后，每物理帧会回一条「避开同伴的安全速度」，这里把它当转向输入用。
const AVOID_RADIUS := 0.34
## AVOID_KEEP_MIN / AVOID_STALL / AVOID_GIVE / UNSTUCK_T / UNSTUCK_GIVE 已收编进
## ai_common.gd（5.1 公共件第一批，数值逐字保留）；UNSTUCK_GIVEUP 是 enemy 独有，留在下面。
const UNSTUCK_GIVEUP := 2.2

## 整局统计：自救触发了几次、其中几次不得不放弃路径（回归测试读这两个数证明这套逻辑真在跑）
static var unstuck_runs := 0
static var nav_giveups := 0
## 成就「断腿谈判术」：打四肢（腿/胳膊）逼降的人数——2026-11-01 起只剩一条路径：
## 血见底那一发落在四肢，留 LIMB_MERCY_HP 一丝血跪地举手（旧的「断肢按概率举手」已撤）
static var limb_submits := 0

# --- 类型参数表 ---
# 伤害不写死数值（P4-2 S1 同源化）：每类只绑一把枪表里的枪（gun）+ 占其
# 伤害的比例带（dmg_frac，按绑定枪当前伤害校准：ak 27 / m870 每丸 13 / br01 32），
# 实际带宽由 damage_band() 从 WeaponData 派生——枪表调伤害，NPC 同步传导；
# 派生结果与旧写死带逐值相同（[10,14] / [7,11] / [24,32]），契约在回归里钉着。
# 其余字段（连发/停顿/散布/弹丸数）是行为参数，留在本表。
const KIND_CFG := {
    Kind.RIFLE:     {"hp": 100.0, "combat_speed": 3.1, "gun": "ak", "dmg_frac": [10.0 / 27.0, 14.0 / 27.0], "burst": [3, 5], "burst_cd": 0.11, "pause": [0.85, 1.6], "spread_base": 2.2, "shots": 1, "voice_pitch": 1.0},
    Kind.RUSH:       {"hp": 70.0,  "combat_speed": 4.1, "gun": "m870", "dmg_frac": [7.0 / 13.0, 11.0 / 13.0], "burst": [2, 4], "burst_cd": 0.35, "pause": [0.7, 1.3], "spread_base": 6.5, "shots": 6, "voice_pitch": 1.15},
    Kind.MARKSMAN:   {"hp": 85.0,  "combat_speed": 2.6, "gun": "br01", "dmg_frac": [24.0 / 32.0, 1.0], "burst": [1, 1], "burst_cd": 0.0, "pause": [1.8, 2.6], "spread_base": 0.7, "shots": 1, "voice_pitch": 0.9},
}


## 某兵种的实际伤害带：绑定枪的枪表伤害 × 比例带（难度缩放由 scaled_kind 在此之后施加）。
static func damage_band(cfg: Dictionary) -> Array:
    var gun_dmg := WeaponData.make(String(cfg["gun"])).damage
    var frac: Array = cfg["dmg_frac"]
    return [gun_dmg * float(frac[0]), gun_dmg * float(frac[1])]

var kind := Kind.RIFLE
## 语音包分组（按兵种）：分组名与 assets/voice/manifest.json 的 group 一致。
## **没有的键 = 这个兵种在这一语义上没有专属台词**，那一声走合成兜底，
## 不硬套别的兵种的嗓子：RUSH 不会像 RIFLE 那样先问一句「什么动静？」，
## MARKSMAN 更是话少到只留「瞄准了」。
const VOICE_GROUP := {
    Kind.RIFLE: {
        "suspect": "rifle_suspect",      # 听到动静、还不知道是谁
        "contact": "rifle_engage",       # 看见目标、报给同伙
        "reengage": "rifle_reengage",    # 追丢了又咬回来
        "threat": "enemy_threat",        # 锁定玩家、开口威胁
        "flush": "rifle_flush",          # 破门/扔雷前摇
        "man_down": "rifle_mandown",     # 看见同伙倒地
        "reload": "rifle_reload",
        "flank": "rifle_flank",
        "confirmed": "rifle_confirmed",
        "surrender": "rifle_surrender",
    },
    Kind.RUSH: {
        "threat": "rush_engage",         # 冲锋兵不预告，开口就是冲
        "flush": "rush_flush",
        "man_down": "rush_mandown",
    },
    Kind.MARKSMAN: {
        "threat": "marksman_engage",     # 狙击手一句「瞄准了」
        "flush": "marksman_flush",
        "man_down": "marksman_mandown",
    },
}

## 语义 → 合成兜底键（语音包缺这一组时仍保留原本的无线电哔声）。
## "threat" 留空：这一声是新增的接敌威胁，原本没有声音，
## 没装语音包时不该凭空多出一次哔声。
const VOICE_FALLBACK := {
    "suspect": "voice_contact",
    "contact": "voice_contact",
    "reengage": "voice_contact",
    "threat": "",
    "flush": "voice_contact",
    "man_down": "voice_man_down",
    "reload": "voice_reload",
    "flank": "voice_flank",
    "confirmed": "voice_confirmed",
    "surrender": "surrender",
}

## 语义 → 语音优先级（VoiceDirector 仲裁用）。
## 3 = 关键：立即播、不进队列、不受冷却 —— 破门前摇是公平窗口（听见才来得及闭眼/反打），
##     投降那一刻同理。2 = 重要：排队但不会被杂音挤掉。
## 1 = 次要：换弹/搜索/命中这类 chatter，队列满时先被丢。
const VOICE_PRIORITY := {
    "flush": 3,
    "surrender": 3,
    "threat": 2,
    "contact": 2,
    "reengage": 2,
    "man_down": 2,
    "suspect": 1,
    "reload": 1,
    "flank": 1,
    "confirmed": 1,
}
## 行为姿态："hold" 守掩体对射 / "patrol" 中距横移（默认）/ "rush" 冲锋贴脸。
## spawn 时由 depot_builder.spawn_enemies 按 kind 自动填默认（MARKSMAN→hold、RUSH→rush、RIFLE→patrol），
## SPAWN 字典里写了 "behavior" 字段可以显式覆盖——比如"院门口站个哨兵，但他是步枪兵"，
## 就可以写一个 behavior="hold" 的 RIFLE，让"行为"和"武器类型"解耦。
## 空字符串 = 老逻辑（spawn 时按 kind 填一次）。
var behavior: String = ""

## 兵种兜底出来的姿态。**2026-10-11 起默认是据守（hold），不是巡逻**：
## 制作者要的感觉是"敌人据守建筑、严阵以待，主角带着搭档进去逐屋清扫"，
## 所以"会自己找上门来"必须是**表里明写的例外**（每图 2~3 个外围巡逻 + 0~2 个反应小组），
## 而不是默认。谁 patrol / 谁 rush 一律写在 SPAWN 表里，见各 builder 的 `_behavior_at`。
static func behavior_of_kind(k: int) -> String:
    match k:
        Kind.RUSH:
            return "rush"
        _:
            return "hold"
## 本局这套类型的参数（KIND_CFG 按难度缩放后的副本）。开火、压制、停顿都读它，
## 所以难度只改这一处入口；const 原表不许运行时改（三个类型共用一份）。
var _cfg: Dictionary = {}
## BotProfile 本人兵种段（P2 参数收口）：_ready 时按 GameState.bot_profile_id
## 载入一次，局内不变。_pf 缺键回落代码现值——baseline_v0 与现值逐字相等，
## 所以默认档行为零漂移（verify_bot_profile 钉住关键参数对照表）。
var _prof: Dictionary = {}

func _prof_key() -> String:
    match kind:
        Kind.RUSH:
            return "rusher"
        Kind.MARKSMAN:
            return "marksman"
        _:
            return "infantry"

func _pf(key: String, default: float) -> float:
    return float(_prof.get(key, default)) if _prof.has(key) else default

## 巡逻视锥走档案，其余状态仍走 fov_cos_for 原表（档案只收了巡逻锥这一格）。
func _fov_cos(st: int) -> float:
    if st == State.PATROL:
        return _pf("vision_cone_cos", SIGHT_FOV_COS)
    return fov_cos_for(st)
const SIGHT_FOV_COS := cos(deg_to_rad(55.0))
## 起疑/戒备/搜索时视野放宽到 ±75°（端着枪四处扫），但**不是**全向。
## 以前只有 PATROL 限视角，其它状态都是 360° 透视 —— 背对玩家在搜房的人照样"看见"身后的你，
## 绕后/背刺的玩法因此不成立。COMBAT也以可见头向为中心±75°，不再有脑后视觉。
const SIGHT_FOV_ALERT_COS := cos(deg_to_rad(75.0))
## 贴身感知：这么近的人哪怕在背后也会察觉（脚步、呼吸、衣服摩擦）。蹲着走只算一半。
const SIGHT_NEAR_SENSE := 1.6


## 当前状态下的视野余弦门槛；-2 = 不限视角。纯函数，回归直接喂状态问。
static func fov_cos_for(st: int) -> float:
    match st:
        State.PATROL:
            return SIGHT_FOV_COS
        State.SUSPICIOUS, State.ALERT, State.SEARCH, State.COMBAT:
            return SIGHT_FOV_ALERT_COS
        _:
            return -2.0
## 时段不只是氛围：路线图要求「白天更容易被发现」得连 AI 视野与听觉一起改。
## V3.5 故意只改了氛围表，所以那句话当时其实没兑现。0 号「夜间」必须是逐字的 1.0 ——
## 制作人实机验过的那一版强度就是它，加一档不等于顺手把已验的那版重调一遍。
const PERC_VARIANTS := [
    {"see": 1.00, "hear": 1.00},     # 夜间
    {"see": 1.25, "hear": 1.00},     # 白天：开阔处更早被发现
    {"see": 0.80, "hear": 0.80},     # 雨夜：雾压视距，雨声盖掉脚步与枪声
]
const SIGHT_BASE_D := 15.0
const SIGHT_FLASH_D := 30.0
const SIGHT_CROUCH_K := 0.72
const SIGHT_FIRED_BONUS := 12.0


static func perc_for(v: int) -> Dictionary:
    return PERC_VARIANTS[clampi(v, 0, PERC_VARIANTS.size() - 1)]


## 本局敌人实际读到的感知倍率（取 GameState 的时段编号，不取氛围表）
func _perc() -> Dictionary:
    return perc_for(GameState.level_variant)


## 视距上限（纯函数，运行时与回归共用）：没照 15m、手电打亮 30m、蹲姿先打折、
## 最近开过火再 +12，**最后**才按时段缩放。顺序是有意的：那 12m 是枪声暴露位置换来的加成，
## 不该被蹲姿再乘一遍；而雾/日光该作用于最终结果，包括手电照出去的那一段。
static func sight_range(lit: bool, crouched: bool, fired_recently: bool, see_mult: float) -> float:
    var d := SIGHT_FLASH_D if lit else SIGHT_BASE_D
    if crouched:
        d *= SIGHT_CROUCH_K
    if fired_recently:
        d += SIGHT_FIRED_BONUS
    return d * see_mult


## 听见声音后"真的挪窝过去查"的半径（18m 是夜间的原值）
static func hear_move_r(hear_mult: float) -> float:
    return HEAR_MOVE_R * hear_mult


# --- 背刺判定（潜行片 B；2026-10-31 制作人简化：**只要是背身就能一刀处决**）---
## 背后 105° 锥内（cos 105° ≈ -0.26）才算"背后"；正面一刀 0.36s 就被抓，别想近身。
## 原先的状态/警觉/致盲三道闸按制作人口径全撤：戒备着的人背对你照样能处决——
## 他背身就是窗口，这才配得上"背刺"两个字。
const BLIND_SIDE_COS := -0.26
const BLIND_SIDE_RANGE := 2.2

## 纯函数：这一刀是不是背刺（运行时与回归问同一份代码）。
## facing_dot = 目标朝向 · (袭击者-目标) 归一化；< 0 即目标背对袭击者方向。
static func is_blind_side(dist: float, facing_dot: float) -> bool:
    if dist > BLIND_SIDE_RANGE:
        return false
    return facing_dot < BLIND_SIDE_COS


# --- 视觉确认计量（潜行片 E，制作人拍板：改成计量、面对面仍算快）---
## 锥内基准：2.8/s → 0.36s 开战（近距正面仍然"当场被抓"）
const SEE_RATE_CONE := 2.8
## 锥外（余光）：1.0/s → 1.0s——被看见不再以"看不见"为代价
const SEE_RATE_OFFCONE := 1.0
## 蹲着 ×0.62（与视距 ×0.72 是两个维度：更早进不了确认）；亮手电 ×1.35
const SEE_RATE_CROUCH_K := 0.62
const SEE_RATE_LIT_K := 1.35

## 确认速率（纯函数）：see_acc ≥ 1.0 才接敌。时段倍率乘现成的 _perc()["see"]。
static func see_rate(in_cone: bool, crouched: bool, lit: bool, see_mult: float) -> float:
    var r: float = SEE_RATE_CONE if in_cone else SEE_RATE_OFFCONE
    if crouched:
        r *= SEE_RATE_CROUCH_K
    if lit:
        r *= SEE_RATE_LIT_K
    return r * see_mult


## 开局静默（秒）：给玩家一段渗透进场的时间，否则敌人会立刻集火出生点
const OPENING_GRACE := 3.5

# --- 逼掩体（敌人手雷）---
## 玩家躲在掩体后不动时，打不到他的敌人会扔雷把他逼出来。三段：静止计时 → 安全门 → 前摇喊话。
## 前摇（FLUSH_TELEGRAPH）是公平窗口：听见喊声之后还能跑、能把人质拖走、或者先把投手打死。
const FLUSH_STILL := 2.6
const FLUSH_TELEGRAPH := 0.85
const FLUSH_CD := 15.0
const FLUSH_MIN_D := 3.5
const FLUSH_MAX_D := 15.0
const FLUSH_FRIEND_R := 3.0
const FLUSH_HOSTAGE_R := 5.0
const FLUSH_STILL_SPEED := 0.6    # 目标速度低于这个数才算"他没动"

# --- 躲雷（2026-11-03 P4-1 F2）：看见/听见活破片雷落近身就撤 ---
## 感知半径内、引信还够跑的破片雷，沿背离方向撤至多 FRAG_FLEE_DIST；
## 同一颗雷只触发一次。致盲中只剩听觉：FRAG_FLEE_NEAR 内才反应。
const FRAG_FLEE_R := 8.0
const FRAG_FLEE_NEAR := 3.0
const FRAG_FLEE_MIN_LEFT := 0.45
const FRAG_FLEE_DIST := 4.2
const FRAG_FLEE_TIME := 1.4
## 整局统计：扔了几次、被安全门拦下几次、落点都在哪（回归读这三个数）
static var flush_throws := 0
static var flush_refused := 0
static var flush_landings: Array = []   # 每发记 {"from": 出手点, "to": aim 点}
## 「触发门开着但没有动手」累计了多少物理秒 —— 这是密度账的分母：
## 一场里到底有多少个"该扔"的瞬间，与到底扔了几次，是两件事，以前只能报后者。
static var flush_gate_s := 0.0


## 触发门（纯函数）：看得见就不该扔、太近太远都不该扔、他在动也不该扔。
## 运行时的逐帧判定与回归里的观测账共用这一条，改数值只改这里的常量。
static func flush_gate(has_los: bool, dist: float, target_speed: float) -> bool:
    return not has_los and dist >= FLUSH_MIN_D and dist <= FLUSH_MAX_D \
        and target_speed <= FLUSH_STILL_SPEED


## 这条投掷路线能不能走：从出手到落点取三段采样，自己人和人质都必须在安全半径外。
## 纯函数，回归可以直接喂坐标问"人质站在弹道上时它拦不拦"，不必重开一局。
static func flush_clear(from_p: Vector3, to_p: Vector3, friends: Array, hostages: Array) -> bool:
    for i in range(1, 4):
        var pt: Vector3 = from_p.lerp(to_p, float(i) / 3.0)
        for f in friends:
            if pt.distance_to(f as Vector3) < FLUSH_FRIEND_R:
                return false
        for h in hostages:
            if pt.distance_to(h as Vector3) < FLUSH_HOSTAGE_R:
                return false
    return true
## 俘虏反水：玩家背对且距离够近时，每秒按概率重新开战——别对着举手的人转身
const REBEL_RADIUS := 7.0
const REBEL_CHANCE := 0.22
const EYE_OFFSET := Vector3(0, 1.55, 0)

var state := State.PATROL
var hp := 100.0
var target: Node3D = null          # 当前交战目标：Player 或 Buddy
## 警觉值 0~100：所有声音事件按「距离/半径」往里累加，30 起疑去看、70 举枪戒备、看见玩家直接交战
var alertness := 0.0
## 警觉阈值与衰减（原先裸字面量散在 _react_to_sound 三处与衰减行，P4-3 M2 收口；
## 阈值与头注的「30 起疑 / 70 戒备」是同一组数）
const ALERT_WARY := 30.0
const ALERT_ALARM := 70.0
const ALERT_DECAY := 2.6          # 警觉回落（/秒）
const ALERT_DECAY_VIGIL := 1.3    # 噩梦档回落更慢
const SUPPRESSION_DECAY := 0.22   # 压制回落（/秒）
## ============================================================
##  士气参数表（2026-10-11 收口）
##  原来这 14 个数散在 6 个函数里（_ready / shout_morale_hit / _on_explosion /
##  _on_other_died / _update_morale / _rebel），改一个平衡值要满文件找。
##  **这一轮只是搬家，一个数值都没动** —— 搬家前后同一批固定场景跑出的士气曲线逐帧一致。
##  下一步（审查稿 2.4 威慑度）要加"性格三档"与"难度乘数"，都只改这张表。
## ============================================================
const MORALE := {
    "start": 100.0,                   # 出生士气
    "floor_default": 34.0,            # 扛压底线的占位值（_ready 里会被随机覆盖）
    "floor_min": 30.0,                # 随机带下沿
    "floor_max": 48.0,                # 随机带上沿：各人扛压不同，避免一屋子人整齐划一地同时举手
    "aim_drain": 12.0,                # 被玩家准心指着：每秒
    "recover": 3.0,                   # 没被指着：每秒缓回
    "suppression_drain": 8.0,         # 弹雨压制：每秒按 _suppression 倍数扣
    "wound_half": 0.5,                # 血量低于半 → 士气上限压到 cap_wounded
    "wound_quarter": 0.25,            # 血量低于四分之一 → 压到 cap_critical
    "cap_wounded": 55.0,
    "cap_critical": 20.0,             # 半条命都没了：撑不住几秒就会举手
    "shout_face": 20.0,               # 当面喊话（有视线或 6m 内）
    "shout_caught": 45.0,             # 当面且他还没进入交战（出其不意）
    "shout_through_wall": 6.0,        # 隔墙喊话：只掉一点，刷不动一整栋楼
    "shout_face_dist": 6.0,           # "当面"的距离门槛
    "witness_death": 25.0,            # 目击队友倒下
    "flashbang": 40.0,                # 闪光致盲
    "rebel_bonus": 45.0,              # 反水：士气抬回 底线 + 这个数
}

## 难度对士气增减的缩放（2026-10-11 只留接口）：DIFF_PLAN 里还没有 `morale_scale` 这个键，
## 所以今天恒等于 1.0 —— 搬家前后行为完全一致，而审查稿 2.4 要的"难度体现在反应而不是人多"
## 落地时只往 game_state.gd 的难度表里加一个数即可，不必再动 enemy.gd。
func _morale_scale() -> float:
    return float(GameState.diff_cfg().get("morale_scale", 1.0))


## 士气 0~100：被枪口指着、被压制、队友倒下、挨闪光、听玩家喊话都会磨掉；磨到 `_morale_floor` 就举手
var morale: float = MORALE["start"]

var is_dead: bool:
    get:
        return state == State.DEAD
var squad_id := 0
var patrol_points: Array[Vector3] = []
var _home_pos := Vector3.ZERO          # 没有巡逻点时当作哨位的出生位置（懒取）
var last_hit_head := false
## 命中时固化，死亡信号发出时 state 已是 DEAD；不能用“曾投降”替代当前责任。
var last_hit_surrendered := false
var last_hit_by_player := false
var surrendered := false


## 举手或已上铐 = 这人已经不用管了：不感知、不转向、队友也不会再朝他开枪
func out_of_fight() -> bool:
    return state == State.SURRENDER or state == State.ARRESTED


## 保护态不等于退出 AI：HESITATE 仍要计时/听再次喊话，不能并进 out_of_fight。
func is_protected_target() -> bool:
    return state == State.HESITATE or out_of_fight()


func can_be_engaged() -> bool:
    return state != State.DEAD and not is_protected_target()


var _player: Player
var _nav: NavigationAgent3D
## 引擎避让给的安全速度。回调比本帧 _physics_process 晚一拍，用的是上一物理帧算出的那条。
var _avoid_vel := Vector3.ZERO
var _avoid_fresh := false
var _avoid_side := 1.0
var _avoid_stall := 0.0
## 让路还剩多少秒（>0 就继续侧着走）、这一轮固定往哪一侧
var _avoid_give := 0.0
var _avoid_side_now := 1.0
## 自救还剩多少秒、往哪个方向挪；以及「想走却走不动」累计了多久（一走通就清零）
var _unstuck := 0.0
var _unstuck_dir := Vector3.ZERO
var _stuck_total := 0.0
var _door_retreat_left := 0.0
var _door_retreat_dir := Vector3.ZERO
var _door_retreat_origin := Vector3.ZERO
var _frag_flee_left := 0.0
var _frag_flee_dir := Vector3.ZERO
var _frag_flee_origin := Vector3.ZERO
var _flee_scan := 0.0
var _flee_seen := {}
## 逼掩体：目标静止了多久、冷却还剩多久、前摇还剩多久（>0 就是已经喊过"手雷"了）
var _flush_still := 0.0
var _flush_cd := 4.0
var _flush_windup := 0.0
var _visual: Node3D            # 身体根（倒地时整体旋转用；就是关节树本身）
var _rig: HumanoidRig          # 关节树：姿势、走路、后坐力、受击都由它驱动
var _gun: Node3D
var _gun_world: Node3D

var _patrol_index := 0
var _nav_active := false
var _has_los := false
var _los_lost_time := 0.0
## 潜行规则（片 E）的视觉确认计量：see_acc ≥ 1.0 才接敌。只在 Hears.enabled 时累积。
var see_acc := 0.0
## S4 杠杆摘要（出生时钉死：关卡种子 ⊕ 档案摘要，局内决定性）
var _ad_digest := 0
## P1 压力输入（出生时按 career.recent_results 算定，局内不变；
## -1 = 有效局不足 5，press/relocate 恒 1.0）
var _ad_pressure := -1.0

func _ad(name: StringName) -> float:
    if not GameState.adaptive:
        return 1.0
    if name == &"press" or name == &"relocate":
        return Adaptive.pressure_lever(name, _ad_pressure)
    return Adaptive.lever(name, _ad_digest)
var _last_seen_pos := Vector3.ZERO
var _last_seen_valid := false
var _suspicious_pos := Vector3.ZERO
var _suspect_look_timer := 0.0
var _blood_anchor: Node3D = null
var _blood_local := Vector3.ZERO

var _witness_deaths := 0
var _blind_timer := 0.0
var _player_fired_timer := 0.0
## 视觉检查相位错峰也回退了（2026-10-24）：_enter_combat 的喊话 randf 在同一条
## 全局流上，检查时刻偏移会挪动流位置，verify 巡逻位移断言对这类时序变化混沌敏感
## （同代码两次运行因实例 id 布局不同而一绿一红）。感知检查的发生时刻不许动。
var _vision_timer := 0.0
var _fire_cooldown := 1.0      # 首次接敌前的犹豫
var _burst_left := 0
var _reposition_cd := 0.0
var _strafe_sign := 1.0
var _strafe_flip_cd := 0.0      # 换边冷却：横移方向至少保持 3s，防止逐拍随机换边的左右横跳
var _used_cover := false
var _hp_max := 100.0             # 士气上限随「剩余血量占比」打折，需要知道满血是多少
var _morale_floor: float = MORALE["floor_default"]        # 各人扛压能力不同，见 _ready 里的随机
## ---- 4B/4C 威慑系统（deterrence.gd 是纯函数表，这里只存状态）----
var temper: int = 1                # 0 死硬 / 1 普通 / 2 动摇（_ready 里按种子 roll）
var _hesitate_t := 0.0             # 犹豫剩余秒数：举手前枪口下垂的可读窗口
var _friend_down_t := 0.0          # 同伴 10s 内倒下/投降的传染余温
var _caught_t := 0.0               # 被打措手不及的余温（接敌瞬间背对/没在看 & 近距离）
var _stuck_time := 0.0
var _door_check_cd := 0.0
const SURRENDER_LAYER := 64      # 举手/上铐的人所在层：只被"点名要能找到他"的射线读到，不参与任何移动碰撞
var _door_in_hand: Door = null      # 我刚弄开的那扇门：穿过去之后随手带上（切断身后视线）
var _hand_side := 0
var _aim_pitch := 0.0          # 当前枪口俯仰（度），交给关节树做上半身叠加
var _muzzle: Node3D
var _gun_pitch := 0.0          # 枪在「手链基底」之上的额外俯仰（弧度）
var _dead_frozen := false
# --- 压制 / 换弹 / 硬直 ---
var _suppression := 0.0       # 0..1，被弹雨压制程度
var _stun_timer := 0.0         # 近战硬直（无法行动）
var _mag := 0                  # 弹匣余量
var _reload_timer := 0.0       # 换弹剩余时间
var _shouted_contact := false  # 接敌喊话（每人一次）
## 本轮交火的第一枪有没有喊过威胁（每轮一次，_enter_combat 重置）
var _threat_shouted := false
var _grace := 0.0              # 开局静默剩余时间
var _rebel_cd := 1.0           # 俘虏反水判定倒计时
var _face_pos := Vector3.ZERO  # 最近一次要转头去看的位置（声音/情报）
var _face_timer := 0.0


# ============================================================
#  战术层：掩体／蹲／探头（GameState.enemy_tactics ≥ 1 才生效，默认关＝逐字老行为）
# ============================================================
## 交战**内部**的姿态层。刻意不进 `State` 枚举：
## 新开一个 State 会连坐 `out_of_fight()`、HUD 播报、`GameManager._handled` 的清剿判据、
## `rank()`、成就结算字典 —— 潜行线定过同一条纪律（非致命制服也复用 SURRENDER，不新开状态）。
## 玩家读的仍然是那七个状态，这里只决定"他在状态机里怎么动"。
enum Tack { OPEN, TO_COVER, HOLD, PEEK, FLANKING }
## 协同角色（≥2 档才分配）。刻意不叫 "Suppress/Maneuver" 的缩写：
## 这套代码里已经有 `Kind.RUSH` 与 `behavior="rush"`，再加一个 rush 会读成三件事。
enum Role { SUPPRESS, MOVE, FLANK }

## 探头：走出去 0.55m、停 0.55s 打一个点射、再走回来。
## 时间常量分两头的理由：`PEEK_OUT` 要**够打完一个连发**（步枪 burst 3~5 发 × burst_cd 0.11s
## ≈ 0.45s），缩回去比出手快就成了"抖一下"，读不出战术动作。
const PEEK_STEP := 0.55         # 侧移出去多少米
const PEEK_OUT := 0.55          # 探出去之后停留多久（秒）
const PEEK_CD_LO := 1.1         # 缩回后的最短等待
const PEEK_CD_HI := 2.8         # 等待上限：欲望高的人更常探头
const PEEK_SPEED_K := 0.45      # 侧移时的速度倍率（探头不是冲锋）
const COVER_RELEAVE := 7.0      # 同一格最多蹲这么久（防龟缩；也是 V3.4 手雷的解药）
const COVER_STALE_M := 1.5      # 目标离"进掩体时看到的位置"超过它 → 这格不再成立
const COVER_CLAIM_TTL := 3.5    # 掩体认领过期（秒），没人续占就当他走了
const SQUAD_ROLE_TTL := 4.5     # 协同角色多久重新分配一次（≥2 档才用）

## 本局的战术档（0 关 / 1 掩体蹲探头 / 2 再加小队协同）
func _tac() -> int:
    return GameState.tactics_level_of(GameState.enemy_tactics)


func _tactics_cover() -> bool:
    return _tac() >= GameState.TACTICS_COVER


func _tactics_squad() -> bool:
    return _tac() >= GameState.TACTICS_SQUAD


## ============================================================
##  噩梦档警戒行为层（vigilant 门控，2026-10-25）
## ============================================================
##  与战术层（enemy_tactics 设置）是两件事：战术层是"怎么打"，这层是"这局有多硬"。
##  只有 DIFF_PLAN 噩梦行带 vigilant=true；其余档读不到该键，下面每个分支都进不去，
##  逐字保持老行为 —— 与「标准档 scaled_kind 逐字等价」是同一条契约。
##  行为清单：开局全警戒（无人背对门）、开局静默减半、警觉垫底与衰减减半、
##  声音警觉增益 ×hear、瞄住声源 12s（老 1.2s）、据守者不离岗概率归零、
##  戒备时就近贴掩体、探头节奏加快，外加进攻性闪光（见 _tick_stun）。
func _vigilant() -> bool:
    return bool(GameState.diff_cfg().get("vigilant", false))


## 本局听觉增益倍率（噩梦行 hear=1.35；其余档 1.0 = 老数值逐字不变）
func _hear_mult() -> float:
    return float(GameState.diff_cfg().get("hear", 1.0))


## 噩梦档：瞄住声源的时长（秒）。老行为 1.2s 只够"回头看一眼"，
## 制作人要的是"始终瞄着声音方向、保持谨慎" —— 12s 内没有新信息（新声/看见目标）就缓慢收回。
const VIGIL_FACE_T := 12.0
## 噩梦档：据守者听到动静真的离岗去查的概率归零（连巡逻兵都不被枪声引走，
## 只有表里明写的反应小组例外 —— 见 _may_leave_post 的老语义，这里只收概率不赶人）。
const VIGIL_HOME_R := 5.5        # 哨位活动半径收紧：7.5 → 5.5，"守在自己区域"的体感来源
const VIGIL_GRACE := 1.5         # 开局静默减半（3.5s 是给渗透留的；噩梦档只留进门那口气）
const VIGIL_ALERT_BASE := 25.0   # 开局警觉垫底：一声轻响（≥5 增益）就过 30 起疑线


## 交战内部的姿态。`HOLD` 是"蹲在掩体里不出枪"，`PEEK` 是"探出去打"。
var _tack := Tack.OPEN
## 当前认领的那格掩体与它的顶面高度（米）
var _cover_cp: Node3D = null
var _cover_h := 0.0
## 在这格蹲了多久 / 探出去还剩多久 / 缩回后还要等多久
var _cover_hold := 0.0
var _peek_timer := 0.0
var _peek_cd := 1.0
## 平滑后写进关节树的两个连续量（蹲与探头侧倾）
var _crouch_amt := 0.0
var _lean_amt := 0.0
## 这一轮往哪一侧探（-1 左 / +1 右），HOLD 期间保持同一侧，别一次左一次右像抽搐
var _peek_side := 1.0
## 协同角色、换岗时限、接敌时刻（≥2 档才分配；角色按接敌先后排，不是按 instance_id 奇偶）
var _role := 0
var _role_until := 0.0
var _combat_at := 0.0
## 整场统计（回归读这几个数证明这套逻辑真在跑，而不是"分支写了没人调"）。
## **static 跨关卡重开仍然累计**，打印与文档都要按"整场"解释，不能当单局数读。
static var cover_uses := 0
static var peeks := 0
static var crouch_secs := 0.0
static var flanks := 0
## 进这格掩体时目标站在哪儿 —— 他挪了就说明这格挡不住他了
var _cover_ref_pos := Vector3.ZERO
## 攻击欲望 0~1：由类型、行为与个体差合成，第一次用到时才算（见 `_aggro()`）。
## **-1 是"还没算"的哨兵**，不是"欲望为零"：这里刻意不在 `_ready()` 里抽 `randf()` ——
## 布点／巡逻／物证共用同一条随机流，`_ready` 多抽一次等于把整局布点重洗
## （V2.8 就这么洗掉过「着陆区 9m 内无敌人」那条断言）。改用与避让同源的 instance_id 盐。
var aggression := -1.0


func _ready() -> void:
    collision_layer = 8
    collision_mask = 1 | 2 | 4 | 8
    # 角色不是移动地台，不能继承同伴碰撞产生的垂直平台速度。
    platform_floor_layers = 1 | 4
    add_to_group("enemies")
    _ad_digest = Adaptive.digest(GameState.pending_seed, GameState.career)
    _ad_pressure = Adaptive.pressure_input(GameState.career)
    # 判定体积在 _build_body() 里随关节树一起挂 —— 见 Hitboxes.attach
    _prof = BotProf.segment(_prof_key())
    var base_cfg: Dictionary = KIND_CFG[kind].duplicate(true)
    base_cfg["dmg"] = damage_band(base_cfg)
    _cfg = GameState.scaled_kind(base_cfg, GameState.diff_cfg())
    # BotProfile 交战参数覆盖（在难度缩放之后、档案层与难度层分开记账）：
    # burst_len 是连发数中枢——保持原带宽、只移中枢；burst_gap 直接换间隔。
    if _prof.has("burst_len"):
        var bw: Array = _cfg["burst"]
        var bwid := int(bw[1]) - int(bw[0])
        var bcen := int(round(_pf("burst_len", float(int(bw[0]) + int(bw[1])) / 2.0)))
        var blo := maxi(1, bcen - bwid / 2)
        _cfg["burst"] = [blo, blo + bwid]
    if _prof.has("burst_gap_ms"):
        _cfg["burst_cd"] = _pf("burst_gap_ms", float(_cfg["burst_cd"]) * 1000.0) / 1000.0
    hp = _cfg["hp"]
    _hp_max = hp
    # 每个人扛压能力不同：阈值带随机，避免一屋子人整齐划一地同时举手
    _morale_floor = randf_range(float(MORALE["floor_min"]), float(MORALE["floor_max"]))
    # 性格三档（4B，25/50/25 制作人拍板）：占全局 RNG 流（builders 已 seed），同种子可复现。
    # 底线按性格调：死硬几乎磨不穿（连 cap_critical 20 都够不着 6），动摇比普通人先垮。
    temper = Det.roll_temper()
    match temper:
        0: _morale_floor = 6.0
        2: _morale_floor = randf_range(48.0, 58.0)
        _: pass                          # 普通：保持 30~48
    # BotProfile 投降阈值倍率：作用在性格结算后的最终底线（基线 1.0 不变）
    _morale_floor *= _pf("surrender_threshold", 1.0)
    _mag = _mag_size()

    var shape := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.height = 1.75
    cap.radius = 0.32
    shape.shape = cap
    shape.position.y = 0.875
    add_child(shape)

    _nav = NavigationAgent3D.new()
    _nav.path_desired_distance = 0.7
    _nav.target_desired_distance = 1.2
    _nav.avoidance_enabled = true
    _nav.radius = AVOID_RADIUS
    _nav.height = 1.75
    _nav.use_3d_avoidance = false
    # 每人优先级差一点、各固定往一侧让：门口对上时总有一个先侧身，不会俩人互相等对方让路。
    # 这两个数不能从全局 randf() 抽：布点与巡逻路线都从同一条随机流里取数，避让去抽它
    # 等于把整局布点重洗一遍（实测就把「着陆区 9m 内无敌人的初始布点」洗成了失败）。
    var salt := absi(hash(get_instance_id()))
    _avoid_side = 1.0 if (salt & 1) == 0 else -1.0
    _nav.avoidance_priority = 0.72 + float(salt % 28) / 100.0
    _nav.velocity_computed.connect(_on_avoidance_velocity)
    add_child(_nav)

    _build_body()

    SoundBus.heard.connect(_on_heard)
    EventBus.explosion.connect(_on_explosion)
    EventBus.breach_opened.connect(_on_breach_opened)
    EventBus.enemy_died.connect(_on_other_died)
    EventBus.alert_share.connect(_on_alert_share)
    EventBus.run_started.connect(func() -> void:
        _grace = VIGIL_GRACE if _vigilant() else OPENING_GRACE
        # 噩梦档垫底警觉：不是"已被惊动"（不触发状态切换），是阈值更近 ——
        # 任何一声轻响就跨过 30 起疑线。其余档逐字 0.0。
        alertness = VIGIL_ALERT_BASE if _vigilant() else 0.0
        morale = MORALE["start"]
    )


# ============================================================
#  外观（纯几何：黑衣 + 红眼 + 步枪）
# ============================================================

func _build_body() -> void:
    # 类型配色：步枪黑 / 冲锋橙 / 狙击深蓝
    var cloth_col := Color(0.13, 0.13, 0.16)
    match kind:
        Kind.RUSH:
            cloth_col = Color(0.32, 0.14, 0.08)
        Kind.MARKSMAN:
            cloth_col = Color(0.06, 0.1, 0.24)
    var eye_col := Color(0.5, 0.05, 0.05)
    var eye_em := Color(4.0, 0.4, 0.4)
    if kind == Kind.MARKSMAN:
        eye_col = Color(0.05, 0.3, 0.5)      # 狙击手冷蓝镜片
        eye_em = Color(0.3, 1.6, 3.0)
    elif kind == Kind.RUSH:
        eye_col = Color(0.6, 0.25, 0.02)    # 冲锋兵橙红
        eye_em = Color(4.5, 1.6, 0.3)

    # --- 关节树：20 个关节，躯干/四肢都是真正的关节，原地旋转的整块方框没有了
    _visual = preload("res://scripts/characters/locomotion/gameplay_rig.gd").new()
    _visual.name = "Rig"
    add_child(_visual)
    _rig = _visual
    _rig.build({
        "cloth": CharacterMaterials.fabric(cloth_col),
        "skin": Effects.mat(Color(0.55, 0.42, 0.34), Color.BLACK, 0.8),
        "vest": CharacterMaterials.fabric(cloth_col.darkened(0.35), true),
        "helmet": CharacterMaterials.rigid(cloth_col.lightened(0.12)),
        "boots": CharacterMaterials.rigid(Color(0.09, 0.09, 0.1), true),
    })

    # 眼睛挂在头关节上 —— 抬头低头时眼睛跟着走，不会像原来那样钉在固定高度
    var eye_mat := Effects.mat(eye_col, eye_em, 0.3)
    var head := _rig.joint("Head")
    for side in [-1.0, 1.0]:
        var eye := _part(eye_mat, HumanoidRig.EYE_SIZE, Vector3(
            HumanoidRig.EYE_LOCAL_X * side, HumanoidRig.EYE_LOCAL_Y, HumanoidRig.EYE_LOCAL_Z))
        eye.name = "Eye_L" if side < 0 else "Eye_R"
        head.add_child(eye)

    # --- 枪：挂在**右手**上。躯干前倾时枪跟着走，手举起来时枪也跟着举起来 ——
    # 挂 Chest 的老问题是手由姿势独立算出、枪却钉在胸口，两者毫无约束，
    # 「人已经双手举过头、枪还扶在胸口」这种矛盾迟早复现。挂到手上就消失了。
    # 挂点常量由 solve_gunhand.gd 反解，保证持枪姿势下枪的世界位置和挂 Chest 时一致。
    _gun = Node3D.new()
    _gun.name = "WeaponMount"
    _gun.transform = HumanoidRig.weapon_hand_local()
    _rig.joint("Hand_R").add_child(_gun)
    _gun_pitch = 0.0
    _muzzle = Node3D.new()
    _gun.add_child(_muzzle)
    # 按配枪上正式枪模：KIND_CFG 绑定的枪经 NpcWeaponVisual 烘成共享网格挂进来
    # （一把枪全场一份网格），枪口位置随真枪管锚点走。资产不可用时回落到
    # 下面的方块枪，尺寸/枪口与旧版逐字一致。
    var gun_id := String(KIND_CFG[kind].get("gun", ""))
    var visual := NpcWeaponVisual.held_instance(gun_id)
    if visual != null:
        _gun.add_child(visual)
        _muzzle.position = Vector3(0.0, 0.0, NpcWeaponVisual.muzzle_z(gun_id))
    else:
        var gun_mat := Effects.mat(Color(0.15, 0.15, 0.17), Color.BLACK, 0.5, 0.5)
        var gun_len := 0.55 if kind != Kind.MARKSMAN else 0.85
        var gun_body := _part(gun_mat, Vector3(0.05, 0.08, gun_len), HumanoidRig.WEAPON_BODY_OFFSET)
        _gun.add_child(gun_body)
        var gun_mag := _part(gun_mat, Vector3(0.04, 0.12, 0.05),
            HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, -0.08, 0.05))
        _gun.add_child(gun_mag)
        if kind == Kind.MARKSMAN:
            # 瞄准镜
            var scope := _part(gun_mat, Vector3(0.045, 0.045, 0.22),
                HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, 0.075, -0.05))
            _gun.add_child(scope)
        # 枪口贴在枪管最前端：偏移量 = 枪身中心 + 半长。写死 -0.32 会在改枪长后
        # 把火光浮在枪管中间十几厘米。
        _muzzle.position = HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, 0, -gun_len * 0.5)

    # 判定框挂到关节上：以前是写死的局部坐标，跪下/倒地后判定框还停在站立的高度
    Hitboxes.attach(self, _rig)


func _part(mat: StandardMaterial3D, size: Vector3, pos: Vector3) -> MeshInstance3D:
    return HumanoidRig.box_part(mat, size, pos)


# ============================================================
#  感知
# ============================================================

## Rendering does not advance root facing, aim inputs or the visible skeleton.
func _process(_delta: float) -> void:
    pass


## 逻辑层（固定 60Hz 物理帧）：感知、状态机、寻路与 move_and_slide。
## 以前整套 AI 都跑在 _process 里：move_and_slide 在渲染帧里调用（帧率越高越抖、
## 物理与导航避让回调对不上拍），144Hz 显示器上每秒的射线/寻路请求还是 60Hz 的 2.4 倍。
func _physics_process(delta: float) -> void:
    PhysProbe.enter("enemy")
    _apply_flinch(delta)
    if state not in [State.DEAD, State.ARRESTED]:
        _update_gun_aim(delta)
    PhysProbe.enter("enemy.rig")
    _update_rig(delta) # fixed-step source for visible head/LOS and hitbox poses
    PhysProbe.leave("enemy.rig")
    if state == State.DEAD or state == State.ARRESTED:
        PhysProbe.leave("enemy")
        return
    if not _post_set:
        _setup_post()                 # 岗位朝向：等 builder 把 patrol/behavior 写完的那一帧
    if _blind_timer > 0.0:
        _blind_timer -= delta
        _caught_t = maxf(0.0, _caught_t - delta)
        _friend_down_t = maxf(0.0, _friend_down_t - delta)
    if _player_fired_timer > 0.0:
        _player_fired_timer -= delta
    # 压制衰减 / 近战硬直倒计时
    if _suppression > 0.0:
        _suppression = maxf(0.0, _suppression - delta * SUPPRESSION_DECAY)
    if _stun_timer > 0.0:
        _stun_timer -= delta

    if _rig.pickup.active():
        if state != State.SURRENDER:
            _cancel_weapon_pickup("state_changed")
        else:
            _tick_weapon_pickup(delta)
            PhysProbe.leave("enemy")
            return

    if _player == null or not is_instance_valid(_player):
        _player = get_tree().get_first_node_in_group("player") as Player
        if _player == null:
            PhysProbe.leave("enemy")
            return

    if _grace > 0.0:
        _grace = maxf(0.0, _grace - delta)

    # 警觉值随时间回落：没人再出声，慢慢放回巡逻。
    # 噩梦档回落减半（"始终保持谨慎"）：同样一声枪响，老档 38 秒忘干净，噩梦档 77 秒还端着枪。
    alertness = maxf(0.0, alertness - delta * (ALERT_DECAY_VIGIL if _vigilant() else ALERT_DECAY))
    if _face_timer > 0.0:
        _face_timer -= delta
        var to_f := _face_pos - global_position
        to_f.y = 0.0
        if to_f.length_squared() > 0.04:
            rotation.y = lerp_angle(rotation.y, atan2(to_f.x, to_f.z) + PI, delta * 3.6)
    if state in [State.SUSPICIOUS, State.ALERT] and alertness < 12.0:
        # 以前这条还要求 not _nav_active，可人只要在走路 _nav_active 就一直是真 ——
        # 结果听见枪声跑出来的人永远回不到巡逻，整栋房子越聚越多。
        _set_state(State.PATROL)
        alertness = 0.0
        if global_position.distance_to(_home()) > 2.0:
            _nav_to(_home())           # 走回自己的哨位再恢复巡逻

    _vision_timer -= delta
    if _vision_timer <= 0.0:
        _vision_timer = 0.12
        # 静默期内不做视觉识别（枪声等听觉事件仍可惊醒他们）。
        # 被闪光致盲同样不跑视觉（片 D 顺手修）：瞎着的敌人原来照样 _update_vision
        # 并能把你切成 COMBAT——只是开火被挡，读起来是"他瞎了却盯着我"。
        if _grace <= 0.0 and _blind_timer <= 0.0:
            _update_vision()

    _update_state(delta)
    PhysProbe.leave("enemy")


func _update_vision() -> void:
    var was_los := _has_los
    var node := _pick_visible_target()
    _has_los = node != null
    if _has_los:
        target = node
        _los_lost_time = 0.0
        _last_seen_pos = node.global_position
        _last_seen_valid = true
        var cbv := node as CharacterBody3D
        _last_seen_vel = Vector3(cbv.velocity.x, 0.0, cbv.velocity.z) if cbv != null else Vector3.ZERO
        if state in [State.PATROL, State.SUSPICIOUS, State.ALERT, State.SEARCH]:
            # 潜行规则（片 E，制作人拍板：改成计量、面对面仍算快）：看见不再瞬间开战——
            # 确认计量 ≥1.0 才接敌；期间枪口转向目标（_face_pos 既有机制）。锥内 0.36s、
            # 锥外 1.0s、蹲更慢、手电更快；对非玩家目标（队友）保持瞬间（计量的靶子是玩家）。
            if Hears.enabled and GameState.mission == 0 and node is Player:
                var p := node as Player
                var to_p := p.global_position + Vector3.UP * 1.15 - _eye_pos()
                var dist_p := to_p.length()
                var dir_p := to_p / maxf(dist_p, 0.001)
                var facing: Vector3 = _rig.gaze_forward() if _rig != null else -global_transform.basis.z
                var in_cone := facing.dot(dir_p) >= _fov_cos(state) or dist_p <= SIGHT_NEAR_SENSE
                see_acc += see_rate(in_cone, p.is_crouched(), p.flashlight_exposure_at(_eye_pos()) > 0.02,
                    float(_perc()["see"])) * (1.0 if in_cone else _pf("peripheral_alert", 1.0)) * 0.12
                _face_pos = p.global_position
                _face_timer = 1.2
                if see_acc >= 1.0:
                    see_acc = 0.0
                    _enter_combat(true)
            else:
                _enter_combat(true)
    else:
        _los_lost_time += 0.12
        # 潜行规则：没看见时确认计量半速回落（"差一眼"的记忆会消退，不是永久仇恨）
        if Hears.enabled and GameState.mission == 0:
            see_acc = maxf(0.0, see_acc - 0.5 * see_rate(true, false, false, 1.0) * 0.12)
        if state == State.COMBAT and _los_lost_time > 4.0 and _last_seen_valid:
            _enter_search()


## 候选目标（玩家+队友）里选最近的可见者
func _pick_visible_target() -> Node3D:
    var best: Node3D = null
    var best_d := INF
    if _player != null and is_instance_valid(_player) and not _player.is_dead:
        if _can_see_node(_player):
            best = _player
            best_d = global_position.distance_squared_to(_player.global_position)
    for b in get_tree().get_nodes_in_group("buddies"):
        if not is_instance_valid(b) or b.is_dead or _is_downed(b):
            continue
        if not _can_see_node(b):
            continue
        var d := global_position.distance_squared_to(b.global_position)
        if d < best_d:
            best_d = d
            best = b
    return best


## 视线起点。以前这里是 `global_position + EYE_OFFSET`（写死 1.55m），而 V5.2 之后
## 眼睛网格挂在 Head 关节上、判定框也挂关节（`hitboxes.gd:33-44`）—— 跪姿实测头高约 0.94m。
## 也就是说：身体一旦低于站立高度，"他的眼睛"还留在 1.55m 的半空里，
## 蹲在 0.75m 沙发后他会认为自己照样看得见你。矮掩体那条("蹲下才挡得住")要成立，
## 起点必须先跟着头走，否则掩体是假的。
##
## 为什么取头关节的**水平轴心**而不是眼睛网格那份局部偏移（`EYE_LOCAL_Z = -0.185`，脸前 18.5cm）：
## 贴在关着的门板上时，往前提 18.5cm 会把射线起点落进门板内部，
## 而 `intersect_ray` 默认 `hit_from_inside = false` —— 起点在几何体内部的射线什么都打不到，
## 他就成了"能看穿关门"的那类 bug。高度跟着头走、水平留在身体轴线上，两头都要。
func _eye_pos() -> Vector3:
    if _rig == null:
        return global_position + EYE_OFFSET
    return _rig.gaze_origin()


func _can_see_node(n: Node3D) -> bool:
    var eye := _eye_pos()
    var aim := n.global_position + Vector3.UP * 1.15
    var to_p := aim - eye
    var dist := to_p.length()
    var dir := to_p / dist

    # 朝向限制：巡逻 ±55°、起疑/戒备/搜索/交战 ±75°（中心跟实际头向）；贴身 1.6m 内不看朝向（蹲行减半）
    var facing: Vector3 = _rig.gaze_forward() if _rig != null else -global_transform.basis.z
    var near_r := SIGHT_NEAR_SENSE
    if n is Player and (n as Player).is_crouched():
        near_r *= 0.5
    if facing.dot(dir) < _fov_cos(state) and dist > near_r:
        return false

    # 视距：夜间 15m，手电打亮那段 30m，蹲着更近，最近开过火 +12，再按时段缩放
    var lit := false
    var crouched := false
    if n is Player:
        var p := n as Player
        lit = p.flashlight_exposure_at(eye) > 0.02
        crouched = p.is_crouched()
    var max_dist := sight_range(lit, crouched, _player_fired_timer > 0.0, float(_perc()["see"])) * (_pf("vision_range_m", SIGHT_BASE_D) / SIGHT_BASE_D)
    if dist > max_dist:
        return false

    var hit := _ray(eye, dir, dist, 1 | 2 | 4)
    if not hit.is_empty() and hit.collider == n:
        return true
    # 胸口被矮掩体挡住时再看一眼头：探出半个脑袋的人是看得见的（玩家看敌人也是这个规则）。
    # 只在胸口不通时才多打这一条射线，开销只落在"掩体后"的少数情况上。
    var head := (n as Player).eye_position() if n is Player else n.global_position + Vector3.UP * 1.55
    var to_h := head - eye
    var dh := to_h.length()
    if dh < 0.05 or dh > max_dist:
        return false
    var hit2 := _ray(eye, to_h / dh, dh + 0.3, 1 | 2 | 4)
    return not hit2.is_empty() and hit2.collider == n


## 当前交战目标（无效则回退玩家）
func _tgt() -> Node3D:
    if target != null and is_instance_valid(target) and not target.is_dead and not _is_downed(target):
        return target
    return _player


## 倒地呼救的队友不再是"能打的目标"，别让敌人凑上去补枪
static func _is_downed(n: Node3D) -> bool:
    return n is Buddy and (n as Buddy).is_downed


func _tgt_eye() -> Vector3:
    var t := _tgt()
    if t is Player:
        return (t as Player).eye_position()
    return t.global_position + Vector3.UP * 1.55


func _ray(from: Vector3, dir: Vector3, dist: float, mask: int) -> Dictionary:
    var q := PhysicsRayQueryParameters3D.create(from, from + dir * dist, mask)
    return get_world_3d().direct_space_state.intersect_ray(q)


# ---- 听觉：订阅声音事件总线，按 距离/半径 折算警觉值 ----

func _on_heard(pos: Vector3, radius: float, kind: StringName, source: Node) -> void:
    if state == State.DEAD or out_of_fight() or source == self:
        return
    if source is Enemy:
        return                       # 同伙的枪声不该把他们吓一跳；情报走 alert_share
    var d := global_position.distance_to(pos)
    # 潜行规则（片 A1）：听觉加介质 —— 半径沿房间图衰减折算到听者侧。Hears.enabled 关着
    # 时这一行恒等原值，「距离即听到」的默认档逐字不变（verify 3887 那条就是它的哨兵）。
    # 「拿不准就一定不挡」在 hears.gd 里兜底；踹的那扇门不挡自己（规矩 2）。
    var radius_eff: float = radius
    if Hears.enabled:
        radius_eff = Hears.eff_radius(get_tree().get_nodes_in_group("doors"), pos, global_position, radius)
    if d > radius_eff:
        return
    var closeness := clampf(1.0 - d / maxf(radius_eff, 0.001), 0.0, 1.0)
    # 噩梦档听觉灵敏：同样的声音事件按 hear 倍率放大警觉增益（其余档 ×1.0 逐字不变）
    alertness = clampf(alertness + SoundBus.alert_gain(kind) * (0.45 + 0.55 * closeness) * _hear_mult() * _ad(&"hear") * _pf("hear_gain", 1.0), 0.0, 100.0)
    if kind == SoundBus.GUNSHOT or kind == SoundBus.GUNSHOT_SUPPRESSED:
        _player_fired_timer = 5.0
    # 玩家喊「警察！放下武器！」：听得见就得掉士气，这是招降而不是暴露位置
    # 但只有"当面喊"才是招降：看得见喊话的人或 6m 内才整额 -20；隔墙听见只算 -6。
    # 以前隔着三面墙每 2.5s 喊一次，20m 内所有人一起掉士气，刷喊话就能劝降整栋楼。
    if kind == SoundBus.SHOUT:
        # 还没进入交战就被人当面喝住 = 被打了个措手不及，额外再掉一截（CQB 的"出其不意"）
        # 措手不及 = 没进入交战（巡逻/起疑）**或正被闪光致盲** —— 睁不开眼的人只会更措手不及
        # （B 场景"闪光+突入+喊话 ~70%"靠的就是这一条：闪 → 警觉，但盲着挨喊仍是措手不及）。
        var caught := state == State.PATROL or state == State.SUSPICIOUS or _blind_timer > 0.0
        var face := _has_los or (_player != null and is_instance_valid(_player) and _can_see_node(_player))
        morale -= shout_morale_hit(face, d, caught) * _ad(&"morale")
        # 4B：喊话本身就是一次遭遇评估。**"当面"的判据是喊话距离（<6m），不是他的视线**——
        # CQB 的出其不意恰恰是"你看得见他、他看不见你"（背后清房）：敌人 LOS 在这里必为 false，
        # 拿它做门控会把 A 场景（背后喊话 ~80%）整个锁死成 0%（实测踩过）。
        # 已在犹豫中的再喊一声 = 当场拿下（见 _maybe_hesitate）。
        var close_shout := d < float(MORALE["shout_face_dist"])
        if caught and close_shout:
            _caught_t = maxf(_caught_t, 4.0)   # 措手不及 = 近距离 + 没进入交战，缺一不算
        _maybe_hesitate(close_shout)
    # 队友的枪声不是玩家的位置：给他一点警觉、枪口转向那边，但人不离哨位。
    # 以前 Buddy 的枪声和玩家的一模一样，等于玩家一开火整栋房子都知道了。
    if source is Buddy:
        _face_pos = pos
        _face_timer = 1.2
        return
    _react_to_sound(pos, kind)


## 喊话的士气打击（纯函数）：当面（有视线或 6m 内）20，隔墙 6；当面且他还没进入交战（措手不及）45。
static func shout_morale_hit(face_to_face: bool, dist: float, caught_off_guard: bool = false) -> float:
    var close := face_to_face or dist < float(MORALE["shout_face_dist"])
    if not close:
        return float(MORALE["shout_through_wall"])
    return float(MORALE["shout_caught"]) if caught_off_guard else float(MORALE["shout_face"])


## 声音的响应半径（离声源多远才值得离开口）与「自家区域」的半径。
## 别墅纵深约 34m，而步枪枪声的广播半径 46m —— 所以每一枪全场都听得见，
## 原来又总是把「声源原点」当作导航目标（那就是玩家开火时站的真实位置），
## 于是一开火所有人都往这儿跑（制作人的第 1 条）。
## 现在：远处只戒备，近处才移动；而移动的目标点夹在自己的哨位周围。
const HEAR_MOVE_R := 18.0
const HOME_R := 7.5
## 听见声音后，只有这么高比例的个体会真的离开自家区域去追。
## 2026-10-11 从 0.25 收到 0.05：制作者的口径是"听到动静 ≠ 去找"，枪声/破门/喊话只该让人
## 进入戒备（就近掩体、枪口预瞄本房门口），而不是离岗。剩下那一点概率是给"总有个人沉不住气"
## 留的意外感 —— 而且从 2B 起这条只对**明写的巡逻兵与反应小组**生效，据守者由 `_may_leave_post()`
## 直接拦住，抽到什么概率都不动。
## ROAM_R 保持 20m 没有收到 HOME_R：能走到这条分支的人本来就已经过了闸门（patrol/rush），
## 对他们 20m 的追击是合法的；把它压成 7.5m 等于让"离岗"和"就地戒备"变成同一件事。
const ROAM_CHANCE := 0.05
const ROAM_R := 20.0


## 哨位：巡逻路线的第一个点就是他的岗位；没有巡逻点的退回到出生位置
func _home() -> Vector3:
    if not patrol_points.is_empty():
        return patrol_points[0]
    if _home_pos == Vector3.ZERO:
        _home_pos = global_position
    return _home_pos


## ============================================================
##  哨位朝向与"开局松懈"（2026-10-12 第 3 批 3B）
## ============================================================
## 审查稿 2.2 要的两件事并存：已戒备的人**枪口预瞄本房间的门口**，
## 开局则有一部分人背对门在做事（给潜入与突袭留空间）。
## 这两件都不需要新的地图数据：门在 group `doors` 里、`opening_center()` 给洞中心，
## 同层现在问楼层表（floors.gd，2026-10-13 统一）：门口的层号得和哨位对得上。
## 旧写法是 `|dy| < 2.2` 近似，四张图六个阈值各写各的时代就此结束。
const LOOSE_PCT := 30               # 开局背对门的比例（按哨位坐标哈希定，可复现）
const POST_DOOR_R := 12.0           # 找"本房间那道门"的搜索半径
var home_yaw := 0.0                 # 岗位朝向：alert = 朝门，loose = 背门
var stance := "alert"
var _post_set := false


## 离这个点最近、且在同一层的那道门的洞中心；找不到返回 Vector3.INF。
## 运行时与测试共用这一个入口 —— 测试另写一套等价判断是档案里点名的错。
func nearest_door(from: Vector3, max_d: float = POST_DOOR_R) -> Vector3:
    var best := Vector3.INF
    var best_d := max_d
    for n in get_tree().get_nodes_in_group("doors"):
        var d := n as Door
        if d == null:
            continue
        var c := d.opening_center()
        # 洞中心比地板高 1m；地下层矮时会跨区间边界。楼层问门脚点，瞄准仍用洞中心。
        if not Floors.same_floor(GameState.mission, d.global_position, from):
            continue
        var dd := Vector2(c.x - from.x, c.z - from.z).length()
        if dd < best_d:
            best_d = dd
            best = c
    return best


## 岗位朝向在第一次物理帧里定：那时 builder 才把 pos / patrol / behavior 全写完。
## （`spawn_enemies` 的顺序是 add_child → position → patrol_points → behavior，
##  而 `_ready` 跑在 add_child 那一步，看不到 patrol_points。）
func _setup_post() -> void:
    _post_set = true
    var h := _home()
    var d := nearest_door(h)
    if d == Vector3.INF:
        home_yaw = rotation.y         # 孤房：没有门可瞄，保持出生朝向（账里单独数出来）
    else:
        var to := d - h
        home_yaw = atan2(to.x, to.z) + PI     # 与 `_face_timer` 那条同一套角度约定
    # 用坐标哈希而不是 randf()：抽全局随机流会重洗整局布点（档案里那条坑）。
    # 噩梦档无人松懈：门后做事的"意外感"是留给低难度的渗透空间，这档全员枪口对门。
    if not _vigilant() and int(hash("%s|%d" % [str(h), GameState.mission])) % 100 < LOOSE_PCT:
        stance = "loose"
        home_yaw += PI                # 背对门
    rotation.y = home_yaw


## ============================================================
##  据守闸门（2026-10-11 第 2 批 2B）—— 制作者那句「听到动静 ≠ 去找」在代码里的唯一落点
## ============================================================
## 只有表里明写的巡逻兵（patrol）与反应小组（rush）会真的挪窝。据守者（hold，现在的默认）
## 被枪声、破门、警报、同伴倒下惊动的是**朝向与戒备**，不是目的地：就近掩体、枪口转向，
## 人不离开房间。下面这些调用点统一问这一个函数，别的地方不许再判 `behavior`：
##   _tick_patrol（站着不走巡逻线）、_alert_to、_enter_alert、_enter_search、
##   _on_alert_share（同层才传，见该函数）、_on_other_died（不冲尸）、
##   _decide_combat_move 里"追最后见到的位置"那一条、_squad_flank_turn（不参与包抄）。
func _may_leave_post() -> bool:
    return behavior == "patrol" or behavior == "rush"


## 把「因为声音而去查看」的目标点夹在哨位周围 reach 米内：隔三间房的枪声只会让他朝那边端着枪，
## 不会让他横穿整栋别墅。真看见玩家（alert_share / COMBAT）不受这个限制 —— 那是情报不是猜测。
func _anchored(pos: Vector3, reach: float = HOME_R) -> Vector3:
    var h := _home()
    var to := pos - h
    to.y = 0.0
    if to.length() <= reach:
        return pos
    return h + to.normalized() * reach


## 声音把状态推到哪一档：≥70 举枪戒备，≥30 起疑过去看看
func _react_to_sound(pos: Vector3, kind: StringName) -> void:
    if state == State.HESITATE:
        return        # 4B：犹豫（枪口下垂、正要举手）的人不被声音重新调度 ——
                      # 否则闪光的 alertness≥70 会让 _enter_alert 把 HESITATE 覆盖回 ALERT，
                      # 犹豫就永远走不完（B 场景 1/12 的真凶，实测 2026-10-14）
    if state == State.COMBAT:
        _last_seen_pos = pos
        _last_seen_valid = true
        return
    var loud := kind == SoundBus.DOOR_KICK or kind == SoundBus.EXPLOSION
    if not (loud or alertness >= 30.0):
        return
    # 离得远就只转身戒备，原地不动；离得近才真的过去查。
    # 而"过去查"能查多远是个体差异：少数个体会离开自家区域（小概率被枪声引走），
    # 大多数仍被夹在哨位附近 —— 制作者要的正是这个分布。
    # 噩梦档：离岗概率归零（听见动静 ≠ 去找，谁都不沉不住气）、哨位半径收紧。
    # 指名查证类（MATE_DOWN 同伴倒下；片 C 的诱饵罐走同一条）：跳过锚点收束直奔声源 ——
    # 对这两类，「被拽开 7.5m 然后他扭头回来了」不是谨慎，是读不懂现场。
    var directed := kind == SoundBus.MATE_DOWN or kind == SoundBus.NOISE_LURE
    var reach := ROAM_R if (not _vigilant() and randf() < ROAM_CHANCE) else (VIGIL_HOME_R if _vigilant() else HOME_R)
    var at := (pos if directed else _anchored(pos, reach)) \
        if global_position.distance_to(pos) <= hear_move_r(float(_perc()["hear"])) else global_position
    # 破门/爆炸这种动静，直接进戒备状态并把枪口对准声源
    if loud or alertness >= ALERT_ALARM:
        if alertness >= ALERT_ALARM and state != State.ALERT:
            _enter_alert(at)
        elif state == State.ALERT:
            _nav_to(at)
            _suspicious_pos = at
        elif state == State.PATROL or state == State.SUSPICIOUS:
            _alert_to(at)
        _face_pos = pos          # 枪口指向真实声源，哪怕人不走过去
        # 噩梦档"始终瞄着声音方向"：老 1.2s 只够回头看一眼，噩梦档钉住 12s，
        # 直到新信息（新声源/看见目标）覆盖它
        _face_timer = VIGIL_FACE_T if _vigilant() else 1.2
    elif alertness >= ALERT_WARY:
        _alert_to(at)


## P3 计划-突袭：墙体破洞 → 守方按动静重新布防。
## 与瞬态声音反应（_react_to_sound）的区别：破洞是结构性改变（新通路 opened），
## 附近守方扩大活动半径朝破洞方向重新部署，而不只是转头看一眼。
## 只影响非战斗/非犹豫的附近敌人；远处敌人不受影响（不横穿整栋楼）。
const BREACH_RELOCATE_R := 18.0     # 听到破洞并响应的最大距离
const BREACH_REACH := 12.0          # 重新布防的活动半径（大于 HOME_R 7.5）
func _on_breach_opened(pos: Vector3) -> void:
    if state == State.COMBAT or state == State.HESITATE or state == State.DEAD:
        return
    if not pos.is_finite():
        return
    var dist := global_position.distance_to(pos)
    if dist > BREACH_RELOCATE_R:
        return
    # 破洞是大动静：警觉抬到戒备线以上，朝破洞方向重新布防（扩大半径）。
    alertness = maxf(alertness, ALERT_ALARM)
    var at := _anchored(pos, BREACH_REACH)
    if state == State.ALERT:
        _nav_to(at)
        _suspicious_pos = at
    else:
        _enter_alert(at)
    _face_pos = pos
    _face_timer = VIGIL_FACE_T if _vigilant() else 2.5


# ============================================================
#  语音：这一声属于谁、在什么语义下喊
# ============================================================

## 按兵种 + 语义取一条台词播出去。
## 组在 VOICE_GROUP 里没有 = 这个兵种在这一语义上不说话（留白，不是 bug）。
## 合成兜底键由 VOICE_FALLBACK 给；pitch 只作用于兜底的合成音 ——
## 真人语音的音高/语速已经烘在 mp3 里，再叠一次就是二次变调。
## fallback 参数可覆盖表里的兜底键（留空 = 用表里的）；它不是"不要兜底"的意思，
## 想要"这一声没有兜底"就把表里那一项改成空串。
## source 传自己的 instance_id：同一个敌人不会在冷却期内反复开口。
## priority 传 0 = 用 VOICE_PRIORITY 表里的；传正数 = 这一声特别重要（立即播）。
func _say(semantic: String, pos: Vector3, vol_db: float, max_dist: float, fallback: String = "", priority: int = 0) -> void:
    var per: Dictionary = VOICE_GROUP.get(kind, {})
    var key := fallback if fallback != "" else String(VOICE_FALLBACK.get(semantic, ""))
    AudioManager.play_voice_3d(String(per.get(semantic, "")), pos, vol_db, max_dist, key, {
        "pitch": float(KIND_CFG[kind]["voice_pitch"]),
        "priority": priority if priority > 0 else int(VOICE_PRIORITY.get(semantic, 1)),
        "source": get_instance_id(),
    })


func _enter_alert(pos: Vector3) -> void:
    if state == State.HESITATE or out_of_fight() or state == State.DEAD:
        return        # 4B：不覆盖犹豫/已举手（兜底；_react_to_sound 已挡主路）
    _set_state(State.ALERT)
    stance = "alert"                  # 被惊动之后不再"松懈"：从此进入预瞄账（2026-10-12 3B）
    _suspicious_pos = pos
    _suspect_look_timer = 0.0
    # 据守者不发导航目标：他原地举枪、朝声源方向缓步扫视（`_tick_alert` 只在 _nav_active 时才走）
    if _may_leave_post():
        _nav_to(pos)
    elif _vigilant_cover(pos):
        # 噩梦档"始终保持在掩体周围"：被惊动的据守者就近挑一格**挡得住声源方向**的掩体贴过去，
        # 而不是站在原地当靶子。贴不到（附近没有格/都被人认领）就维持老的原地举枪。
        _nav_to(pos)
    if randf() < 0.5:
        _say("suspect", global_position, -8.0, 20.0)


## 噩梦档戒备贴掩体：以声源为威胁方向挑一格掩体（夹在哨位半径内），挑不到返回 false。
## 单独成函数是因为 _enter_alert 的老语义（据守者绝不动窝）在其余档逐字保留。
func _vigilant_cover(pos: Vector3) -> bool:
    if not _vigilant() or not _tactics_cover() or kind == Kind.RUSH or behavior == "rush":
        return false
    var pick := _pick_cover_threat(pos)
    if pick.is_empty():
        return false
    var cp: Node3D = pick["cp"]
    var at := _anchored(cp.global_position, VIGIL_HOME_R)
    if at.distance_to(cp.global_position) > 0.5:
        return false          # 这格在哨位圈外，过去等于离岗 —— 不许
    _cover_cp = cp
    _cover_h = float(pick["h"])
    _cover_ref_pos = pos
    _cover_hold = 0.0
    _tack = Tack.TO_COVER
    _claim(cp)
    cover_uses += 1
    _nav_to(cp.global_position)
    return true


## 与 _pick_cover 同一套判据，但威胁方向用声源（不是交战目标）：戒备时人还没露面，
## 挡得住"声音来的那个方向"就是好掩体。挑不出来回空表，调用方维持老行为。
func _pick_cover_threat(from_pos: Vector3) -> Dictionary:
    var best: Dictionary = {}
    var best_score := -1e9
    var eye := from_pos + Vector3.UP * 1.55
    for c in get_tree().get_nodes_in_group("cover_points"):
        var cp := c as Node3D
        if cp == null:
            continue
        Cover.ensure_surveyed(cp)
        if not bool(cp.get_meta(Cover.M_USABLE, false)):
            continue
        var h := float(cp.get_meta(Cover.M_BLOCK_H, 0.0))
        if not cover_allowed(kind, behavior, h):
            continue
        if absf(cp.global_position.y - global_position.y) > Cover.COVER_FLOOR:
            continue
        var d_self := Vector2(cp.global_position.x - global_position.x,
                cp.global_position.z - global_position.z).length()
        if d_self > VIGIL_HOME_R:
            continue            # 只看哨位圈内的格子：贴掩体不许变成离岗
        var occ := _occlusion(cp.global_position, eye)
        if occ <= 0.0:
            continue
        var score := occ * 2.4 * _pf("cover_score_w_angle", 1.0) - d_self * 0.12 * _pf("cover_score_w_dist", 1.0)
        if _claimed(cp):
            score -= 0.9
        if score > best_score:
            best_score = score
            best = {"cp": cp, "h": h, "score": score}
    return best


func _on_explosion(pos: Vector3, is_flash: bool) -> void:
    # 闪光致盲：范围内且面向爆点（参数读 ThrowableData 的 flash 表）
    var fs := ThrowableData.spec("flash")
    var d := global_position.distance_to(pos)
    if is_flash and d < float(fs["blind_radius"]):
        var facing := -global_transform.basis.z
        var dir := (pos - global_position).normalized()
        if d < float(fs["blind_close"]) or facing.dot(dir) > float(fs["blind_dot"]):
            var cover := EffectCover.sample(get_world_3d().direct_space_state, pos,
                PackedVector3Array([_eye_pos()]), [], EffectCover.SOLID_MASK, true)
            if not cover.ok or float(cover.exposure) <= 0.0:
                return
            _blind_timer = maxf(_blind_timer, randf_range(float(fs["blind_min"]), float(fs["blind_max"])))
            morale -= float(MORALE["flashbang"])
            alertness = clampf(alertness + 40.0, 0.0, 100.0)
            _maybe_hesitate(false)          # 4B：闪得睁不开眼 = 遭遇评估（B 场景 ~70% 的来源）


func _on_alert_share(from: Node, target_pos: Vector3) -> void:
    if from == self or state == State.DEAD or out_of_fight():
        return
    # 同层才算"听见同伴喊"（问楼层表，floors.gd）。这是最后一个还在穿楼板的判定：
    # 2026-10 第 3 批把目击死亡那条修成同层（`_on_other_died` 里的 2.2m 高差门）时，
    # 这一条漏了 —— 于是二楼一个人发现玩家，一楼整栋楼的人都被广播过来。
    # 「同区域」这一半要等地图数据描述给出房间归属表才能做，现在先按同层 + 20m 收口。
    if global_position.distance_to(from.global_position) < _pf("callout_radius_m", 20.0) \
            and Floors.same_floor(GameState.mission, from.global_position, global_position):
        alertness = clampf(alertness + 55.0, 0.0, 100.0)
        # 据守者从这里往下只会被 `_alert_to` 改成"转身抬枪"，目的地不动（见该函数的闸门）
        _alert_to(target_pos)


func _on_other_died(enemy: Node) -> void:
    if enemy == self or state == State.DEAD or out_of_fight():
        return
    var e := enemy as Enemy
    var d := global_position.distance_to(e.global_position)
    # 潜行规则（片 A1）：同伴死亡必须「目击或听见」——14m 全知撤掉。目击（14m 内 +
    # 同层 + 到尸位无墙遮挡）保留原整套；否则只剩一声闷响，ping 一直没调用者的
    # MATE_DOWN（30m/+50）走遮挡听觉。「在搭档背后动刀」第一次成立：隔壁听声来查，
    # 两门之外什么都不知道。目击不走 _can_see_node：尸体碰撞层已关（尸体不该挡子弹
    # 的既有纪律），射线打不到他本人；目击同伴倒下靠点到点的墙遮挡，不问视锥。
    if Hears.enabled and GameState.mission == 0:
        if d < 14.0 and Floors.same_floor(GameState.mission, e.global_position, global_position) \
                and _sees_corpse(e):
            _witness_deaths += 1
            alertness = clampf(alertness + 35.0, 0.0, 100.0)
            if randf() < 0.35:
                _say("man_down", global_position, -6.0, 24.0)
            # 目击队友死亡：立即警觉，冲向队友倒下处
            if state == State.PATROL or state == State.SUSPICIOUS:
                _alert_to(e.global_position)
            morale -= float(MORALE["witness_death"]) * _ad(&"morale") * _pf("morale_hit", 1.0)
            _friend_down_t = 10.0               # 4B：传染余温（10s 内的遭遇评估带 +0.15）
            _maybe_hesitate(false)
        else:
            # source=null：_on_heard 的「同伙枪声不吓人」守卫会丢掉 Enemy 声源；闷响本就匿名。
            # gain 是半径乘数（clamp 0.02~4.0），1.0 = MATE_DOWN 全径 30m 再走介质衰减。
            SoundBus.ping(e.global_position + Vector3.UP * 1.0, SoundBus.MATE_DOWN, 1.0, null)
        return
    # 隔层不算"目击"：楼上倒了一个人，楼下的人听得见枪声（那走听觉），但没看见、也不该冲过去。
    # 以前 14m 球形半径穿楼板，二楼开一枪一楼整队"冲向队友倒下处"。
    # 层号问楼层表（floors.gd），不再各自比高差。
    if d < 14.0 and Floors.same_floor(GameState.mission, e.global_position, global_position):
        _witness_deaths += 1
        alertness = clampf(alertness + 35.0, 0.0, 100.0)
        if randf() < 0.35:
            _say("man_down", global_position, -6.0, 24.0)
        # 目击队友死亡：立即警觉，冲向队友倒下处
        if state == State.PATROL or state == State.SUSPICIOUS:
            _alert_to(e.global_position)
        morale -= float(MORALE["witness_death"]) * _ad(&"morale") * _pf("morale_hit", 1.0)
        _friend_down_t = 10.0               # 4B：传染余温（10s 内的遭遇评估带 +0.15）
        _maybe_hesitate(false)


## 到尸位的无墙遮挡（潜行规则的「目击」判据）：眼 → 尸位胸口一条只问墙的射线，
## 没有墙就算看见。不问视锥、不问视距档 —— 同伴在你眼角倒下，不需要"正看着他"。
func _sees_corpse(e: Enemy) -> bool:
    var eye := _eye_pos()
    var aim := e.global_position + Vector3.UP * 1.0
    var to := aim - eye
    var dist := to.length()
    if dist < 0.001:
        return true
    return _ray(eye, to / dist, dist, 1).is_empty()


# ============================================================
#  状态机
# ============================================================

func _enter_combat(shout: bool) -> void:
    _set_state(State.COMBAT)
    var _fc_target: Node3D = target if target != null and is_instance_valid(target) else _player
    Telemetry.evt("first_contact", {"enemy": Telemetry.actor_id(self), "pos": Telemetry.v3(global_position), "target": Telemetry.actor_id(_fc_target), "target_role": Telemetry.role_of(_fc_target), "target_pos": Telemetry.v3(_fc_target.global_position) if _fc_target != null else []})
    _threat_shouted = false        # 新一轮交火：威胁那句重新备着
    # 4B：接敌瞬间他背对/没在看、而且玩家就在近处 = 被打了个措手不及（8s 余温）。
    # 这是 A 场景（背后当面喊话 ~80%）里 caught_off_guard 分的另一半来源。
    if _player != null and is_instance_valid(_player):
        var to_p := _player.global_position - global_position
        if to_p.length() < 5.0:
            var facing := -global_transform.basis.z
            if facing.dot(to_p.normalized()) < 0.2:
                _caught_t = 8.0
    _fire_cooldown = randf_range(0.35, 0.8) * _ad(&"hesitate") * (_pf("reaction_ms", 575.0) / 575.0)   # 接敌犹豫（S4 ±30%）× BotProfile 反应中枢（现行带中枢 575ms 归一）
    _burst_left = 0
    _reposition_cd = 0.0
    # 新一轮交战从"站在原地"开始：上一格掩体是按上一个位置挑的，人挪了它就不挡了
    _leave_cover()
    _peek_cd = randf_range(0.4, 1.2)
    # 接敌时刻是角色分配的唯一排序键（谁先撞上玩家谁先压制）；置零换岗时限 → 立刻重排
    _combat_at = float(Time.get_ticks_msec()) / 1000.0
    _role_until = 0.0
    if shout:
        # 报的是"我看见的那个人在哪"：看见的是队友就报队友的位置。
        # 以前固定报玩家坐标 —— 等于队友一露头，全楼都知道了玩家藏在哪。
        var seen: Node3D = target if target != null and is_instance_valid(target) else _player
        # 潜行规则（片 A1）：情报不再瞬移。8m 内的近旁直接给点（近处听得清，就该知道）；
        # 其余人只能「听见我喊了一声」—— CONTACT 走遮挡听觉，拿到的是锚点收束后的
        # 「那一片」，不是脸前坐标。source=null：同伙声源会被 _on_heard 的枪声守卫丢掉。
        if Hears.enabled and GameState.mission == 0:
            if seen != null and is_instance_valid(seen):
                for n in get_tree().get_nodes_in_group("enemies"):
                    var other := n as Enemy
                    if other != null and other != self and not other.is_dead \
                            and other.global_position.distance_to(global_position) < 8.0:
                        other.alertness = clampf(other.alertness + 55.0, 0.0, 100.0)
                        other._alert_to(seen.global_position)
            SoundBus.ping(global_position + Vector3.UP * 1.5, SoundBus.CONTACT, 1.0, null)
        else:
            EventBus.alert_share.emit(self, seen.global_position)
        if not _shouted_contact:
            _shouted_contact = true
            _say("contact", global_position, -5.0, 26.0)
        else:
            # 追丢了又咬回来：换一句「还没完呢」，不重复第一声
            _say("reengage", global_position, -6.0, 26.0)


## 搜索不是"走到最后看见的点转一圈就回家"：
## ① 最后看见的位置 → ② 顺着他当时的移动方向往前 3.5m（人是会跑的）→ ③ 附近一个随机角落。
## 每到一个点停下环顾 1.2s 再去下一个；三处都扑空才回巡逻。点都先吸附到导航面，落不上就跳过。
const SEARCH_LOOK := 1.2
const SEARCH_LEAD := 3.5
var _last_seen_vel := Vector3.ZERO
var _search_pts: Array[Vector3] = []


static func search_plan(last_pos: Vector3, last_vel: Vector3, jitter: Vector3) -> Array[Vector3]:
    var pts: Array[Vector3] = [last_pos]
    var v := Vector3(last_vel.x, 0.0, last_vel.z)
    if v.length() > 0.4:
        pts.append(last_pos + v.normalized() * SEARCH_LEAD)
    pts.append(last_pos + Vector3(jitter.x, 0.0, jitter.z))
    return pts


func _enter_search() -> void:
    # 离岗去搜是巡逻兵与反应小组的事（审查稿 2.2：「SEARCH 会离岗去追，只该留给少数巡逻兵和反应小组」）。
    # 据守者失去视线之后不进 SEARCH：他进戒备、朝最后见到的方向原地扫视，4.5s 后回岗位站着。
    # 这一条比"给搜索点夹一根绳"更贴近规格 —— 夹绳会把巡逻兵的"推进"也夹没，
    # 而 2.2 明写只有少数人会推进或绕侧，那些人本来就该走远。
    if not _may_leave_post():
        _set_state(State.ALERT)
        _suspicious_pos = _home()
        _suspect_look_timer = 0.0
        _face_pos = _last_seen_pos
        _face_timer = 2.0
        return
    _set_state(State.SEARCH)
    _suspect_look_timer = 0.0
    var ang := randf() * TAU
    var plan := search_plan(_last_seen_pos, _last_seen_vel, Vector3(cos(ang), 0.0, sin(ang)) * randf_range(2.5, 4.5))
    _search_pts.clear()
    for i in plan.size():
        var p := plan[i] if i == 0 else _nav_snap(plan[i])
        if p != Vector3.INF:
            _search_pts.append(p)
    _nav_to(_search_pts.pop_front() if not _search_pts.is_empty() else _last_seen_pos)


func _alert_to(pos: Vector3) -> void:
    if state == State.HESITATE or state == State.COMBAT or state == State.DEAD or out_of_fight():
        return
    if alertness >= 70.0:
        _enter_alert(pos)
        return
    _set_state(State.SUSPICIOUS)
    stance = "alert"                  # 同上：惊动过一次，就不再算"松懈"（3B）
    _suspicious_pos = pos
    _suspect_look_timer = 0.0
    _face_pos = pos
    _face_timer = 1.2
    # 据守者：记下"朝哪儿看"，但不发导航目标 —— 听到动静不等于去找（闸门见 _may_leave_post）
    if _may_leave_post():
        _nav_to(pos)


## 状态转移的唯一写回点（P4-3 S2 第一步）：此前 15 处裸 state = 散在各 tick、
## 回调与受击路径里，转移图无从审计；此后本类新代码一律走这里。本体只赋值
## （+ 将来要加转移日志/契约钩子就加在这里），不改任何转移条件——条件仍在各
## _enter_* 与 tick 里，变的只是「写回」收成一处。测试与子类直接写 state
## 字段是另一回事（夹具口径），不在此限。
func _set_state(to: State) -> void:
    state = to


func _update_state(delta: float) -> void:
    if _stun_timer > 0.0:
        if state == State.SURRENDER:
            # Surrender disables body collisions. A hit must not route this
            # stationary body through _hold() gravity and move it through floors.
            # Clear residual fall speed too, so repeated hits cannot accumulate it.
            velocity = Vector3.ZERO
            _nav.velocity = Vector3.ZERO
        else:
            _move(0.0, delta)      # Active actors still resolve gravity/contacts.
        return
    match state:
        State.PATROL:
            _tick_patrol(delta)
        State.SUSPICIOUS:
            _tick_suspicious(delta)
        State.ALERT:
            _tick_alert(delta)
        State.COMBAT:
            _tick_combat(delta)
        State.SEARCH:
            _tick_search(delta)
        State.HESITATE:
            _tick_hesitate(delta)
        State.SURRENDER:
            _tick_surrender(delta)


func _tick_patrol(delta: float) -> void:
    if patrol_points.is_empty():
        return
    if not _may_leave_post():
        # 据守：站在岗位上，**不沿巡逻线走**。这条才是"默认姿态改成 hold"真正的落地——
        # 2A 只换了姿态名，腿还是照走（`_tick_patrol` 谁都不问 behavior），
        # 所以那一步跑完全绿恰恰说明它什么都没改。
        # 这里刻意**不做"离岗太远就走回去"**：第一版写了 >1.5m 回位，结果它和"打完回岗"
        # 不是一回事 —— 夹具（以及任何把他搬动的机制）把人摆到哪儿，他就被拽回哨位，
        # 贴脸射击那条断言因此连续打空（人在枪响的路上）。"打完回岗"要等 2C 的
        # home_post（位置+朝向）一起做，那才有资格谈"回哪个岗"。
        _hold(delta)
        return
    var target := patrol_points[_patrol_index]
    # 「到站」的阈值必须宽过导航自己的收尾阈值，否则实测到的这条死锁会把哨位钉死：
    # `_nav.target_desired_distance = 1.2` 意味着路径在离目标 1.2m 处就算走完，
    # 而这里原来写的是 <1.0m —— 停在 1.0~1.2m 之间的人，按巡逻算"还没到站"，
    # 按导航算"已经走完"：`_nav_to` 发出去下一帧就被 `is_navigation_finished()` 取消，
    # 他对着 1.17m 外的下一个点站着不动，这个哨位整局再也不迈步。
    # 别墅躲过去了是因为它的巡逻点排得密（相邻两点不到 1.0m，到站判定先成立了）；
    # 旅舍按「腿要够长」把点拉开到 2~3m 之后，12 名嫌犯 15 秒只有 2 人挪过窝，才把这条量出来。
    var arrive := maxf(1.0, _nav.target_desired_distance + 0.15)
    if global_position.distance_to(target) < arrive:
        _patrol_index = (_patrol_index + 1) % patrol_points.size()
        if randf() < 0.3:
            _nav_to(patrol_points[_patrol_index])
        return
    if not _nav_active:
        _nav_to(target)
    _move(PATROL_SPEED, delta)


func _tick_suspicious(delta: float) -> void:
    if _nav_active:
        _move(SUSPICIOUS_SPEED, delta)
    else:
        _hold(delta)
        _suspect_look_timer += delta
        # 原地缓慢环顾
        rotation.y += delta * 1.2
        if _suspect_look_timer > 2.6:
            _set_state(State.PATROL)


func _tick_search(delta: float) -> void:
    if _nav_active:
        _move(COMBAT_SPEED * 0.75, delta)
    else:
        _hold(delta)
        _suspect_look_timer += delta
        rotation.y += delta * 1.8
        if _suspect_look_timer > SEARCH_LOOK and not _search_pts.is_empty():
            _suspect_look_timer = 0.0
            _nav_to(_search_pts.pop_front())
        elif _suspect_look_timer > 3.0:
            _set_state(State.PATROL)
            _suspect_look_timer = 0.0


## 戒备：枪已抬起，慢速压向声源；看得见玩家才开火（反应延迟照旧）
func _tick_alert(delta: float) -> void:
    if _nav_active:
        _move(ALERT_SPEED, delta)
        return
    _hold(delta)
    _suspect_look_timer += delta
    if _face_timer <= 0.0:
        rotation.y += delta * 1.5
    # 举枪缓步搜索：比"去看看"更警觉，但没锁定目标前不开枪
    if _suspect_look_timer > 4.5:
        _set_state(State.SUSPICIOUS)
        _suspect_look_timer = 0.0
        alertness = minf(alertness, 45.0)


func _tick_combat(delta: float) -> void:
    if _rig.pickup.active():
        _cancel_weapon_pickup("state_changed")
        return
    _update_morale(delta)
    # 4B：举手不再是"磨到底线瞬间跪"，改成**过程** —— 底线磨穿只触发遭遇评估，
    # 走 HESITATE（枪口下垂 0.5~1s）再跪。血条开关（D 场景 0.3s 举手 → ≤5%）由此消失。
    if morale <= _morale_floor:
        _maybe_hesitate(false)
        if state == State.HESITATE:
            return

    if _player.is_dead:
        _set_state(State.SEARCH)
        _nav_to(_player.global_position)
        return

    # 开火
    if _blind_timer <= 0.0:
        _tick_firing(delta)
    # 打不到就逼出来
    _tick_flush(delta)
    # 噩梦档：他在掩体后蹦来蹦去咬不死 → 朝他面前扔闪光（vigilant 门控，其余档直接返回）
    _tick_stun(delta)
    # 躲雷感知（撤离动作在下面的移动段执行，优先于导航移动）
    _tick_frag_flee(delta)
    # 战术层每帧走一遍计时器与蹲/探的连续量（决策仍按下面 _reposition_cd 的拍子）
    _tick_tack(delta)

    # 移动决策
    _reposition_cd -= delta
    _strafe_flip_cd = maxf(0.0, _strafe_flip_cd - delta)
    if _reposition_cd <= 0.0:
        # relocate 杠杆（P1）：换位拍子间隔按杠杆缩放——仍是同一条 randf 流
        # 只缩放这一次抽样结果，不多消耗随机数；导演关时 _ad 恒 1.0 逐字不变。
        _reposition_cd = randf_range(1.4, 2.4) / _ad(&"relocate")
        _decide_combat_move()
    # 决策只给目标，执行还得有人每帧走。这一行以前不存在：COMBAT 从头到尾没调过 _move，
    # 于是找掩体/包抄的 path 请求了却没人走（敌人只转身不开步），重力也不积分，
    # 而 nav.velocity 留着上一条路径的方向 —— 观察账把这种"站着开枪"读成
    # 「想走却走不动、前面没东西」（实测那 2.13s 就是这么来的）。
    if _frag_flee_left > 0.0:
        # 躲雷撤离中：直给速度步进（Ai.step_flee），不走导航、不等决策拍子。
        _frag_flee_left = maxf(0.0, _frag_flee_left - delta)
        _stair_hop.pause()
        if not Ai.step_flee(self, _frag_flee_dir, _frag_flee_origin, FRAG_FLEE_DIST,
                float(KIND_CFG[kind]["combat_speed"]) * _pf("advance_speed_pref", 1.0), delta):
            _frag_flee_left = 0.0
    elif _nav_active:
        # 探头那半步要慢下来（0.45 倍），否则读起来是"冲出去"而不是"探出去"。
        # 转移与老行为都按 KIND_CFG 的原速 —— 速度是 V3.1 定过的手感，难度表不缩放它。
        _move(float(KIND_CFG[kind]["combat_speed"]) * _pf("advance_speed_pref", 1.0) * _tack_speed(), delta)
    else:
        _hold(delta)


## 躲雷感知：0.15s 一扫活着的破片雷。看得见（_sees_point）或已经贴脸
## （FRAG_FLEE_NEAR 内、听得见落地）才算察觉；察觉后置 _frag_flee_* 状态，
## 实际撤离在 _tick_combat 的移动段以 Ai.step_flee 执行。
func _tick_frag_flee(delta: float) -> void:
    if _frag_flee_left > 0.0:
        return
    _flee_scan -= delta
    if _flee_scan > 0.0:
        return
    _flee_scan = 0.15
    for t in get_tree().get_nodes_in_group("throwables"):
        var g := t as Throwable
        if g == null or g.kind != "frag" or not g.is_live():
            continue
        var gid := g.get_instance_id()
        if _flee_seen.has(gid):
            continue
        if g.time_left() < FRAG_FLEE_MIN_LEFT:
            continue
        var gp := g.global_position
        var d := global_position.distance_to(gp)
        if d > FRAG_FLEE_R:
            continue
        if d > FRAG_FLEE_NEAR and (_blind_timer > 0.0 or not _sees_point(gp)):
            continue
        _flee_seen[gid] = true
        var away := global_position - gp
        away.y = 0.0
        if away.length_squared() < 0.04:
            away = -global_transform.basis.z
            away.y = 0.0
        _frag_flee_dir = away.normalized()
        _frag_flee_origin = global_position
        _frag_flee_left = minf(g.time_left(), FRAG_FLEE_TIME)
        return


func _tick_flush(delta: float) -> void:
    _flush_cd -= delta
    # 已经喊过"手雷"了：前摇走完就撒手（这段时间玩家可以跑、可以把人质拖走、可以先打死我）
    if _flush_windup > 0.0:
        _flush_windup -= delta
        if _flush_windup <= 0.0:
            _release_grenade()
        return
    if kind == Kind.RUSH or _flush_cd > 0.0:
        _flush_still = 0.0
        return
    var t := _tgt()
    if not (t is Player):
        _flush_still = 0.0
        return
    var d := global_position.distance_to(t.global_position)
    var tv := 0.0
    var tcb := t as CharacterBody3D
    if tcb != null:
        tv = tcb.velocity.length()
    # 只在"知道他在哪但打不到、而且他不动"时扔：这才是躲在掩体后卡住的那局死局
    var open := flush_gate(_has_los, d, tv)
    if open:
        flush_gate_s += delta
    if not open:
        _flush_still = 0.0
        return
    _flush_still += delta
    if _flush_still < FLUSH_STILL:
        return
    _flush_still = 0.0
    var aim_pt: Vector3 = t.global_position
    if not flush_clear(global_position, aim_pt, _friend_positions(), _hostage_positions()):
        flush_refused += 1
        _flush_cd = _pf("grenade_cooldown_s", FLUSH_CD) * 0.5
        return
    flush_throws += 1
    flush_landings.append({"from": global_position, "to": aim_pt})
    _flush_cd = _pf("grenade_cooldown_s", FLUSH_CD)
    _flush_windup = FLUSH_TELEGRAPH
    _say("flush", global_position, -6.0, 26.0)
    SoundBus.ping(global_position, SoundBus.SHOUT, 1.0, self)


## 观测用（不改任何状态）：玩家要是此刻站在这个点上不动，我会不会决定扔雷。
## 密度账靠它把"整场一次都没扔"这种结果拆成"根本没有这种站位"还是"有，但脚本玩家没走到"。
## 不看朝向（交战中身体是朝玩家的，朝向门在这里只会把答案糊掉），只看遮挡、距离与安全门。
func flush_opportunity(at_p: Vector3) -> bool:
    if kind == Kind.RUSH or is_dead:
        return false
    if not flush_gate(_sees_point(at_p), global_position.distance_to(at_p), 0.0):
        return false
    return flush_clear(global_position, at_p, _friend_positions(), _hostage_positions())


# --- 噩梦档：进攻性闪光（vigilant 门控）---
## 与逼掩体（frag）互补的一手：frag 治"他蹲死不动"，闪光治"他在掩体间蹦、探头节奏咬不死"。
## 扔完趁玩家白屏推进（推进本身走正常 COMBAT 移动决策，不新开逻辑）。
## 公平性三件：前摇喊话 0.9s（听得见就来得及闭眼/反打）、全局冷却 10s（不会被连闪白屏到死局）、
## 落点安全门（同伙 4.5m 内不扔 —— 闪光不认敌我）。全程无 randf：触发是纯条件，不扰动布点流。
const STUN_CD := 24.0            # 单人两次进攻闪光的最小间隔
const STUN_GLOBAL_CD := 10.0     # 全场任意两人扔闪光的最小间隔（玩家侧"约每 10s 最多一次"）
const STUN_MIN_D := 4.5
const STUN_MAX_D := 13.0
const STUN_TELEGRAPH := 0.9      # 前摇喊话窗口
const STUN_FRIEND_R := 6.0       # 落点这么近有同伙就不扔（致盲不认敌我；敌侧致盲半径 9.5，取 6 折中：贴脸必护、远端面向偶发误闪是真实战术的一部分）
const STUN_STILL_T := 1.5        # 触发门要连续开着这么久才动手（防一帧 LOS 抖动就扔）
## 整局统计：扔了几发进攻闪、被安全门拦几次（回归读这两个数证明这套逻辑真在跑）
static var stun_throws := 0
static var stun_refused := 0
static var _stun_global_cd := 0.0     # 全场共享的冷却（Time.get_ticks_msec 口径）
var _stun_cd := 0.0
var _stun_open := 0.0
var _stun_windup := 0.0

## 触发门（纯函数）：看不见他（他在掩体后）+ 距离带 + 冷却好。
## 与 flush_gate 的关键差异：**不要求他静止** —— 他正在掩体间移动/探头才是闪光的甜点区。
static func stun_gate(has_los: bool, dist: float, cd_left: float, global_cd_left: float) -> bool:
    return not has_los and dist >= STUN_MIN_D and dist <= STUN_MAX_D \
        and cd_left <= 0.0 and global_cd_left <= 0.0

## 落点安全门：落点附近有同伙就不扔。闪光弹炸不开墙，弹道采样省了，只看落点半径。
static func stun_clear(at_p: Vector3, friends: Array) -> bool:
    for f in friends:
        if at_p.distance_to(f as Vector3) < STUN_FRIEND_R:
            return false
    return true

func _tick_stun(delta: float) -> void:
    if not _vigilant() or is_dead:
        return
    _stun_cd = maxf(0.0, _stun_cd - delta)
    # 喊过"闪光"了：前摇走完就撒手（这段玩家可以闭眼跑位、可以反打投手）
    if _stun_windup > 0.0:
        _stun_windup -= delta
        if _stun_windup <= 0.0:
            _release_stun()
        return
    var t := _tgt()
    if not (t is Player) or kind == Kind.RUSH or behavior == "rush":
        _stun_open = 0.0
        return
    var d := global_position.distance_to(t.global_position)
    var now := float(Time.get_ticks_msec()) / 1000.0
    if not stun_gate(_has_los, d, _stun_cd, _stun_global_cd - now):
        _stun_open = 0.0
        return
    _stun_open += delta
    if _stun_open < STUN_STILL_T:
        return
    _stun_open = 0.0
    # 落点=他最后露面的位置外推半秒（人看不见，扔的是"他将要探出来的地方"）
    var at: Vector3 = _last_seen_pos + _last_seen_vel * 0.5 if _last_seen_valid else t.global_position
    if not stun_clear(at, _friend_positions()):
        stun_refused += 1
        _stun_cd = STUN_CD * 0.5
        return
    stun_throws += 1
    _stun_cd = STUN_CD
    _stun_global_cd = now + STUN_GLOBAL_CD
    _stun_windup = STUN_TELEGRAPH
    _say("flush", global_position, -6.0, 26.0)
    SoundBus.ping(global_position, SoundBus.SHOUT, 1.0, self)

func _release_stun() -> void:
    var t := _tgt()
    if t == null or not is_instance_valid(t):
        return
    var at: Vector3 = _last_seen_pos + _last_seen_vel * 0.5 if _last_seen_valid else t.global_position
    var h := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
    if h.length_squared() < 0.2:
        return
    var dir_h := h.normalized()
    var fs := ThrowableData.spec("flash")
    var tb := Throwable.new()
    tb.kind = "flash"
    tb.instigator = self
    tb.launch_dir = dir_h * clampf(h.length() / float(fs["fuse"]), 3.0, float(fs["throw_speed"])) + Vector3.UP * float(fs["throw_up"])
    Effects.root().add_child(tb)
    tb.global_position = global_position + Vector3(0, 1.5, 0) + dir_h * 0.45


## "这个点上的身体我看得见于吗"：与 _can_see_node 同一条射线，只是终点是坐标而不是节点
func _sees_point(at_p: Vector3) -> bool:
    # 点可视判定已收口到 Ai.ray_clear（与其它「看点」判定共用，P4-3 F2）。
    return Ai.ray_clear(get_world_3d().direct_space_state, _eye_pos(), at_p + Vector3.UP * 1.15, 1 | 2 | 4)


## 撒手：复用玩家那套 Throwable（破片雷 2.1s 引信、走 EventBus.explosion 的既有范围伤害）
func _release_grenade() -> void:
    var t := _tgt()
    if t == null or not is_instance_valid(t):
        return
    var to_p: Vector3 = t.global_position
    var h := Vector3(to_p.x - global_position.x, 0.0, to_p.z - global_position.z)
    if h.length_squared() < 0.2:
        return
    var dir_h := h.normalized()
    var fs := ThrowableData.spec("frag")
    var tb := Throwable.new()
    tb.kind = "frag"
    tb.instigator = self
    tb.launch_dir = dir_h * clampf(h.length() / float(fs["fuse"]), 3.0, float(fs["throw_speed"])) + Vector3.UP * float(fs["throw_up"])
    Effects.root().add_child(tb)
    tb.global_position = global_position + Vector3(0, 1.5, 0) + dir_h * 0.45


func _friend_positions() -> Array:
    var out: Array = []
    for n in get_tree().get_nodes_in_group("enemies"):
        var e := n as Enemy
        if e == null or e == self or e.is_dead or e.out_of_fight():
            continue
        out.append(e.global_position)
    return out


func _hostage_positions() -> Array:
    var out: Array = []
    for n in get_tree().get_nodes_in_group("hostages"):
        var body := n as Node3D
        if body != null:
            out.append(body.global_position)
    return out


func _tick_firing(delta: float) -> void:
    var cfg: Dictionary = _cfg
    # 换弹中：缩在掩体后不出枪
    if _reload_timer > 0.0:
        _reload_timer -= delta
        if _reload_timer <= 0.0:
            _mag = _mag_size()
        return
    # 重度压制：缩头不敢开火
    if _suppression > 0.65:
        return
    # 蹲在掩体里不还手，只有探出来的那一下才打（`_quiet_in_cover`）。
    # 这条把"掩体"从一个站着开枪的位置变成一套节奏：他不出来你打不到他、他也打不疼你。
    # 顺带兑现 README:154 那句"打空后 2.3 秒换弹并主动找掩体"——换弹这一拍会走
    # `_decide_combat_move()` → `_tack_decide()`，≥1 档时真有掩体可找（老代码里那条分支
    # 只有受伤或 hold 兵才够得到，满血的步枪兵换弹全程站在空地，实测与文档不符）。
    if _quiet_in_cover():
        return
    # 交替掩护（≥2 档）：我在挪、同队有人正替我打着 → 我不还手。
    # 省子弹是一半，另一半是不在自己人的枪口前面晃 —— 玩家那边读到的就是"他们轮换着压上来"。
    if _covered_by_mate():
        return
    _fire_cooldown -= delta
    if _fire_cooldown > 0.0:
        return
    if _burst_left <= 0:
        var b: Array = cfg["burst"]
        _burst_left = randi_range(b[0], b[1])
        _fire_cooldown = 0.0
        return
    if not _has_los:
        return
    if _rig != null and not _rig.weapon_aligned(_tgt_eye()):
        return # no sideways shots while feet/hips/weapon are still turning
    _fire_one_shot()
    _mag -= 1
    _burst_left -= 1
    if _mag <= 0:
        # 打空弹匣 → 换弹 + 主动找掩体
        _reload_timer = 2.8 if kind == Kind.RUSH else 2.3
        _fire_cooldown = _reload_timer
        AudioManager.play_3d("enemy_reload", global_position, -10.0, randf_range(0.9, 1.1), 22.0)
        if randf() < 0.5:
            _say("reload", global_position, -8.0, 22.0)
        _decide_combat_move()
    else:
        var pause: Array = cfg["pause"]
        var cd: float = cfg["burst_cd"]
        _fire_cooldown = (cd if _burst_left > 0 else randf_range(pause[0], pause[1])) * (1.0 + _suppression * 0.7)


func _mag_size() -> int:
    match kind:
        Kind.RUSH:
            return 6
        Kind.MARKSMAN:
            return 5
        _:
            return randi_range(18, 26)


func _decide_combat_move() -> void:
    # 战术层接管这一拍。关着（默认）或冲锋兵时 `_tack_decide()` 直接返回 false，
    # 下面那套老路径一个字都不改 —— 制作人验过的手感因此不会被动到。
    if _tack_decide():
        return
    var tgt := _tgt()
    var to_p := tgt.global_position - global_position
    to_p.y = 0.0
    var dist := to_p.length()

    # 受伤优先找掩体（每次交战只找一次）
    # 按满血比例判"受伤"，不写死 70：休闲档满血 80（挨一枪就算重伤）、硬核档 125（掉一半才算）。
    if (hp < _hp_max * 0.7 or _witness_deaths > 0) and not _used_cover:
        var cover := _find_cover()
        if cover != Vector3.INF:
            _used_cover = true
            _nav_to(cover)
            return

    # 类型个性
    match kind:
        Kind.MARKSMAN:
            # 狙击手：拉开距离站桩架点
            if dist < 10.0 and not _nav_active:
                _nav_to(global_position - to_p.normalized() * 4.5)
            return
        Kind.RUSH:
            # 冲锋兵：直冲目标脸上（霰弹近距离才是死神）
            if dist > 3.0:
                _nav_to(tgt.global_position - to_p.normalized() * 2.2)
            return

    # 据守兵：守掩体不压上。第一次交战找一次掩体，之后就在掩体后对射。
    # 判据从 `behavior == "hold"` 换成问闸门 —— 姿态这件事只许 `_may_leave_post()` 一处说了算，
    # 否则以后加一档（比如"半据守"）就得满文件找谁在比字符串。
    if not _may_leave_post():
        if not _used_cover:
            var cover := _find_cover()
            if cover != Vector3.INF:
                _used_cover = true
                _nav_to(cover)
                return
        return                                          # 不横移、不压上

    # 贴脸（<3.2m 有视线）不横移：小半径下同样步速的角速度翻好几倍，身体还会顶着
    # 玩家胶囊触发让路/自救侧移 —— 读起来就是"面对面快速左右抽搐"。
    # 快速后撤拉开架势（与 MARKSMAN 拉距离同一手法），朝向仍由瞄准逻辑锁着玩家。
    if _has_los and dist < 3.2:
        _nav_to(global_position - to_p.normalized() * 4.5)
        return

    # 小队协同：同小队多人交战时，一半压制一半包抄侧翼
    if _squad_flank_turn():
        var side := Vector3(-to_p.z, 0.0, to_p.x).normalized()
        if side.length_squared() > 0.5:
            _nav_to(tgt.global_position + side * _strafe_sign * randf_range(5.0, 7.0))
            return

    # 有视线：保持中距离横移。换边带迟滞（≥3s 才准换）：决策每 1.4~2.4s 一拍、
    # 60% 概率换边，无迟滞时连续几拍左右横跳，近距半径下就是高频抽搐。
    if _has_los and dist > 3.0 and dist < 18.0:
        if _strafe_flip_cd <= 0.0 and randf() < 0.6:
            _strafe_sign = -_strafe_sign
            _strafe_flip_cd = 3.0
        var side := Vector3(-to_p.z, 0.0, to_p.x).normalized() * _strafe_sign
        # press 杠杆（P1）：只缩放 dist>10 时的那 1.0m 前压分量（接敌后前压
        # 倾向在本式的唯一标量出处）；导演关时 _ad 恒 1.0 逐字不变。
        _nav_to(global_position + side * randf_range(1.2, 2.2) + to_p.normalized() * ((1.0 * _ad(&"press")) if dist > 10.0 else -1.0))
    elif not _has_los and _last_seen_valid:
        if randf() < 0.3:
            _say("flank", global_position, -7.0, 24.0)
        # 失去视线就追"最后见到的位置"是巡逻兵与反应小组的事。据守者看不见玩家时
        # 只把枪口转向那个方向等着（审查稿 2.2：被压制时往里撤，不往外压）。
        # 走到这里还不许走的人，说明上面那条 hold 分支被绕过了 —— 留着这道兜底。
        if _may_leave_post():
            _nav_to(_last_seen_pos)
        else:
            _face_pos = _last_seen_pos
            _face_timer = 1.5


## 同小队交战成员按稳定序分配：偶数位压制、奇数位包抄
func _squad_flank_turn() -> bool:
    # 包抄 = 离开自己的岗位绕到玩家侧翼 5~7m。据守者不参与（他要绕的是自家门口，不是玩家）。
    if not _may_leave_post():
        return false
    var mates: Array = []
    for e in get_tree().get_nodes_in_group("enemies"):
        var o := e as Enemy
        if o == null or o == self or o.state != State.COMBAT:
            continue
        if o.squad_id == squad_id:
            mates.append(o)
    if mates.is_empty():
        return false
    mates.append(self)
    mates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
        return a.get_instance_id() < b.get_instance_id())
    var idx := mates.find(self)
    return idx % 2 == 1


## 老路径（战术档 0）也用"此刻是否真挡住威胁"挑掩体。
## 原来按 meta normal 打分 —— 但四张表 normal 的约定一半相反（见 `_occlusion` 注释），
## 等于一半时候挑中的是"背后朝敌"的格子。现在与战术层共用 `_pick_cover()` 的判据。
func _find_cover() -> Vector3:
    var pick := _pick_cover()
    if pick.is_empty():
        return Vector3.INF
    return (pick["cp"] as Node3D).global_position


# ============================================================
#  战术层：找掩体 → 蹲 → 探头 → 失效重找（≥1 档才生效）
# ============================================================

## 攻击欲望，第一次用到时才算一次：类型打底 + 行为修正 + 个体盐 ±0.15。
func _aggro() -> float:
    if aggression < 0.0:
        var base := 0.45
        match kind:
            Kind.RUSH:
                base = 0.85
            Kind.MARKSMAN:
                base = 0.30
        if behavior == "hold":
            base -= 0.20
        var salt := absi(hash(get_instance_id()))
        aggression = clampf(base - 0.15 + float(salt % 13) / 40.0, 0.0, 1.0)
    return aggression


## 谁能进掩体（制作人 2026-10-09 拍板；纯函数，回归直接喂参数问）。
## RUSH 一条分支都不给：他的定位就是冲脸，给他掩体等于废掉 V3.1 定过的手感
## —— 与「RUSH 永远不投雷」是同一条纪律。MARKSMAN 只认站着就藏得住的高掩体（架点的人）。
static func cover_allowed(k: int, beh: String, block_h: float) -> bool:
    if k == Kind.RUSH or beh == "rush":
        return false
    if not Cover.usable_cover(block_h):
        return false
    if k == Kind.MARKSMAN:
        return Cover.hides_standing(block_h)
    return true


## 探头许可（纯函数真值表）。三条"不探"各有各的理由：
## 换弹中探出去是送、被压得抬不起头时探不出去、贴脸时探不探都在对方枪口下。
static func peek_gate(reloading: bool, suppression: float, dist: float, cd_left: float,
        has_los: bool, in_cover: bool) -> bool:
    if not in_cover or reloading or not has_los or cd_left > 0.0:
        return false
    if suppression > 0.65:
        return false
    return dist >= 2.6


## 缩在掩体里还不还手？—— 不。这是探头节奏的另一半：他不出来你就打不到他，
## 出来了才还手。老行为是无条件对射，所以"掩体"只是一个站着开枪的位置。
## 注意只在**已经到位蹲好**（HOLD 且不再移动）时才哑火；正在转移的路上照打，
## 否则一整段路不还手会被读成"他怂了"而不是"他在走位"。
func _quiet_in_cover() -> bool:
    if not _tactics_cover() or _cover_cp == null:
        return false
    return _tack == Tack.HOLD and not _nav_active


## 这格掩体**此刻**挡不挡住那个威胁：三层采样问射线，不看 meta normal。
## 为什么不用 normal：四张表里两种相反的约定混着（别墅"朝开阔方向"、北仓"指向那件掩体"），
## 上一轮 verify.log 自己印的是「25 格里 11 格指着掩体、14 格指离」——
## 同一个 `normal·指向玩家` 打分读两张表，其中一半格子"选中它的时机"和"它挡得住的方向"是反的。
## 三层高度（0.95/1.30/1.65）是把 V3.2 那条「只按胸口打会漏掉矮掩体」的教训搬过来。
func _occlusion(base: Vector3, tgt_eye: Vector3) -> float:
    var blocked := 0
    var total := 0
    for k in [0.95, 1.30, 1.65]:
        var from := base + Vector3.UP * float(k)
        var to := tgt_eye - from
        var d := to.length()
        total += 1
        if d < 0.35:
            continue
        if not _ray(from, to / d, d, 1 | 2 | 4).is_empty():
            blocked += 1
    if total == 0:
        return 0.0
    return float(blocked) / float(total)


## 这格被同伴占着吗。认领记在**掩体点自己的 meta** 上，不用 static 字典：
## static 跨关卡重开仍然累计（V3.4 那批账就是靠这条要求打印"整场而非单局"的），
## 用它就会出现"上一局蹲过的格子，这一局还写着被别人占着"。
func _claimed(cp: Node3D) -> bool:
    var c: Dictionary = cp.get_meta(M_CLAIM_KEY, {})
    if c.is_empty():
        return false
    if float(c["until"]) < Time.get_ticks_msec() / 1000.0:
        return false
    return int(c["by"]) != int(get_instance_id())


const M_CLAIM_KEY := "claim"        # 与 cover_survey 的 M_CLAIM 同一个键名


func _claim(cp: Node3D) -> void:
    cp.set_meta(M_CLAIM_KEY, {"by": int(get_instance_id()),
        "until": Time.get_ticks_msec() / 1000.0 + COVER_CLAIM_TTL})


## 选掩体：可达、同层、够高、**此刻真挡住那个威胁**、没被同伴占着。
## 返回空 = 这一带没有他能用的掩体（商场 1F 眼下就是：48 格里 24 格贴在半埋货垛后面、
## 其余都在 2F）—— 调用方必须回落到老行为，不能站着发呆。
func _pick_cover() -> Dictionary:
    var t := _tgt()
    if t == null or not is_instance_valid(t):
        return {}
    var tgt_eye := _tgt_eye()
    var best: Dictionary = {}
    var best_score := -1e9
    for c in get_tree().get_nodes_in_group("cover_points"):
        var cp := c as Node3D
        if cp == null:
            continue
        Cover.ensure_surveyed(cp)
        if not bool(cp.get_meta(Cover.M_USABLE, false)):
            continue
        var h := float(cp.get_meta(Cover.M_BLOCK_H, 0.0))
        if not cover_allowed(kind, behavior, h):
            continue
        if absf(cp.global_position.y - global_position.y) > Cover.COVER_FLOOR:
            continue
        var d_self := Vector2(cp.global_position.x - global_position.x,
                cp.global_position.z - global_position.z).length()
        if d_self > 9.0:
            continue
        if cp.global_position.distance_to(t.global_position) < 3.5:
            continue
        var occ := _occlusion(cp.global_position, tgt_eye)
        if occ <= 0.0:
            continue            # 为挡不住的格子跑过去，等于背着枪穿过院子
        var score := occ * 2.4 * _pf("cover_score_w_angle", 1.0) - d_self * 0.12 * _pf("cover_score_w_dist", 1.0)
        if Cover.hides_crouched(h):
            score += 0.35 * _pf("cover_score_w_height", 1.0)
        if _claimed(cp):
            score -= 0.9
        if cp == _cover_cp:
            score += 0.5        # 滞回：已经在这格就别为一点噪声换点（换来换去像喝醉）
        if score > best_score:
            best_score = score
            best = {"cp": cp, "h": h, "score": score}
    return best


## 一拍决策（由 `_decide_combat_move()` 现成的 1.4~2.4s 节拍调用，不新开计时器）。
## 返回 true = 这一拍归战术层，老那套横移/包抄不要再接手。
func _tack_decide() -> bool:
    if not _tactics_cover() or kind == Kind.RUSH or behavior == "rush":
        return false
    var t := _tgt()
    if t == null or not is_instance_valid(t):
        return false
    # 贴脸时找掩体是自杀：交回老路径（步枪兵此时的老行为是原地转身，本来也不该跑）
    if global_position.distance_to(t.global_position) < 2.6:
        _leave_cover()
        return false

    # ≥2 档先分角色。包抄的人这一拍去走包抄线，而不是蹲进掩体 ——
    # 全队都蹲下就没有人推进了，"掩体"反而会变成集体龟缩。
    if _tactics_squad():
        _refresh_role(float(Time.get_ticks_msec()) / 1000.0)
        if _role == Role.FLANK:
            var fp := _flank_point(t)
            if fp != Vector3.INF:
                _leave_cover()
                _tack = Tack.FLANKING
                _nav_to(fp)
                flanks += 1
                return true
            # 找不到能落地的包抄点就老实回去找掩体，不许朝一个不存在的点走位

    if _tack == Tack.TO_COVER:
        if _nav_active:
            return true                     # 正在路上，别打断自己
        _tack = Tack.HOLD
        _cover_hold = 0.0
        cover_uses += 1
        _peek_cd = _next_peek_cd()
        return true

    if _tack == Tack.HOLD or _tack == Tack.PEEK:
        var stale := _cover_cp == null or _cover_hold > COVER_RELEAVE \
            or _cover_ref_pos.distance_to(t.global_position) > COVER_STALE_M \
            or _occlusion(_cover_cp.global_position, _tgt_eye()) <= 0.0
        if not stale:
            _claim(_cover_cp)               # 续认领：不续就 3.5s 后被同伴抢走
            return true
        _leave_cover()

    var pick := _pick_cover()
    if pick.is_empty():
        _leave_cover()
        return false                        # 没掩体 → 老行为原样，不许站着不动
    _cover_cp = pick["cp"]
    _cover_h = float(pick["h"])
    _cover_ref_pos = t.global_position
    _cover_hold = 0.0
    _tack = Tack.TO_COVER
    _claim(_cover_cp)
    _nav_to(_cover_cp.global_position)
    return true


func _next_peek_cd() -> float:
    var a := _aggro()
    var lo := lerpf(PEEK_CD_HI, PEEK_CD_LO, a) * (_pf("peek_cooldown_s", 1.95) / 1.95)   # BotProfile 探头冷却（以现行带中枢 1.95s 归一）
    # 压制角色探头更勤（他就是那挺 base of fire），包抄的人专心走位、少露头
    if _tactics_squad():
        if _role == Role.SUPPRESS:
            lo *= 0.7
        elif _role == Role.FLANK:
            lo *= 1.5
    # 噩梦档"丰富的掩体动作"：探头节奏整体加快三成 —— 探得更勤、蹲得更活，
    # 玩家读到的就是"这人一直在掩体后动"。其余档数值逐字不变。
    if _vigilant():
        lo *= 0.7
    return randf_range(maxf(0.15, lo * 0.6), lo)


## 每帧走一遍：计时器、探头那三步、以及写进关节树的两个连续量。
func _tick_tack(delta: float) -> void:
    if not _tactics_cover() or _cover_cp == null:
        _crouch_amt = lerpf(_crouch_amt, 0.0, minf(1.0, delta * 7.0))
        _lean_amt = lerpf(_lean_amt, 0.0, minf(1.0, delta * 8.0))
        return
    _cover_hold += delta
    _peek_cd = maxf(0.0, _peek_cd - delta)
    _peek_timer = maxf(0.0, _peek_timer - delta)

    if _tack == Tack.HOLD and not _nav_active and _peek_cd <= 0.0:
        var t := _tgt()
        var d := 999.0
        if t != null and is_instance_valid(t):
            d = global_position.distance_to(t.global_position)
        if peek_gate(_reload_timer > 0.0, _suppression, d, 0.0, _has_los, true):
            _start_peek()
    elif _tack == Tack.PEEK and _peek_timer <= 0.0:
        # 缩回：走回那一格，回去之后由 HOLD 等下一次冷却
        _tack = Tack.HOLD
        _peek_cd = _next_peek_cd()
        if is_instance_valid(_cover_cp):
            _nav_to(_cover_cp.global_position)

    # 蹲：矮掩体（B/C 档）才蹲，A 档站着就已经藏住头，蹲反而慢半拍
    var want_crouch := 0.0
    if _cover_cp != null and Cover.needs_crouch(_cover_h):
        want_crouch = 1.0
    _crouch_amt = lerpf(_crouch_amt, want_crouch, minf(1.0, delta * 7.0))
    if _crouch_amt > 0.02:
        crouch_secs += delta
    var want_lean := 0.0
    if _tack == Tack.PEEK:
        want_lean = _peek_side
    _lean_amt = lerpf(_lean_amt, want_lean, minf(1.0, delta * 8.0))


## 探出去：往偏离威胁轴的那一侧走半步，打一个点射再回来。
## 左右哪一边不是掷硬币 —— 用现成的 `_clear_side()`（胯部与胸口各打一条、取空位大的方向），
## 否则会出现"探出去结果探进墙里/探到同伴枪口前面"。
func _start_peek() -> void:
    var t := _tgt()
    if t == null or not is_instance_valid(t):
        return
    var to := t.global_position - global_position
    to.y = 0.0
    if to.length_squared() < 0.04:
        return
    var side := Vector3(-to.z, 0.0, to.x).normalized()
    var gl := _gap(side)
    var gr := _gap(-side)
    peeks += 1
    # 两侧都塞不下半步（沙发两端都顶着墙、货架夹在柱子中间）就**原地探头**：
    # 不横移，只解除哑火。没有这一条的话他会朝一堵墙要一条路径，
    # 撞上去之后由 V2.9 的自救层接管 —— 玩家看到的就变成"对着墙挣扎的人"。
    if maxf(gl, gr) < 0.45:
        _peek_side = 0.0
        _tack = Tack.PEEK
        _peek_timer = _pf("peek_time_s", PEEK_OUT) + 0.30
        return
    var sgn := -1.0 if gl > gr else 1.0
    _peek_side = sgn
    _tack = Tack.PEEK
    _peek_timer = _pf("peek_time_s", PEEK_OUT) + 0.30       # 走出去那 0.3m 的时间也算在窗口里
    _nav_to(global_position + side * sgn * PEEK_STEP)


func _leave_cover() -> void:
    _cover_cp = null
    _cover_h = 0.0
    _cover_hold = 0.0
    _peek_timer = 0.0
    _tack = Tack.OPEN


## 转移时的速度倍率：探头要慢（读得出"探"而不是"冲"），其余按原速。
func _tack_speed() -> float:
    if _tack == Tack.PEEK:
        return PEEK_SPEED_K
    return 1.0


# ---- 协同（≥2 档）：角色轮换 / 交替掩护 / 火力轴分离 ----

## 同小队正在交战的同伴，按**接敌先后**排序。
## 排序键换成 `_combat_at` 是这一片的全部要点：V1.3 那套按 instance_id 奇偶分岗，
## 让同一个人每局都包抄、另一个人每局都压制 —— 那只是分工，不是配合；
## 按接敌时刻排则天然轮换，而且死一个就自动补位。
func _squad_combat_ranking() -> Array:
    var mates: Array = []
    for m in get_tree().get_nodes_in_group("enemies"):
        var o := m as Enemy
        if o == null or o.state != State.COMBAT or o.squad_id != squad_id:
            continue
        mates.append(o)
    mates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
        return a._combat_at < b._combat_at)
    return mates


## 该我干什么（纯函数，回归直接喂 (idx,total) 问真值表）。
## 1 人 → 没人可掩护，就地对射；2 人 → 先接敌的压制、后来者包抄；
## ≥3 人 → 一个包抄、一个转移找掩体、其余压制。
static func squad_role_of(idx: int, total: int) -> int:
    if idx < 0 or total <= 1:
        return Role.SUPPRESS
    if total == 2:
        return Role.SUPPRESS if idx == 0 else Role.FLANK
    if idx == 1:
        return Role.FLANK
    if idx == 2:
        return Role.MOVE
    return Role.SUPPRESS


## 从目标看过去的水平方位角（纯函数）
static func azimuth(from: Vector3, at: Vector3) -> float:
    var v := at - from
    return atan2(v.x, v.z)


## 这个候选点是否与某个同伴挤在同一条火力轴上（夹角小于 min_deg 就算挤）。
## 两个人站同一轴线 = 玩家探一次头同时看见两个、一发子弹可能穿两个；分开才有交叉火力，
## 这也是"配合"这件事在画面上唯一读得出来的方式。
static func axis_conflict(cand: Vector3, peers: Array, tgt: Vector3, min_deg: float) -> bool:
    var a := azimuth(tgt, cand)
    for pv in peers:
        var p2 := pv as Vector3
        var diff := absf(rad_to_deg(a - azimuth(tgt, p2)))
        if diff > 180.0:
            diff = 360.0 - diff
        if diff < min_deg:
            return true
    return false


## 候选点吸附到导航网格。老写法是 `tgt + side * randf_range(5,7)`，完全不验落点：
## 那个点可能在墙里、楼下、院子里，于是包抄的人"转身就走"却走进沙发里磨到本局结束
## （V2.9 自救那批现场里就有他的份）。`map_get_closest_point` 不认楼层，
## 所以还要自己再比一次 y —— 同层判据在这个项目里已经第三次被迫补上了。
func _nav_snap(p: Vector3) -> Vector3:
    var nm := get_world_3d().navigation_map
    var q: Vector3 = NavigationServer3D.map_get_closest_point(nm, p)
    if q.distance_to(p) > 1.5 or absf(q.y - p.y) > Cover.COVER_FLOOR:
        return Vector3.INF
    return q


## 同小队同伴现在各站在哪儿（火力轴判据的输入）
func _squad_positions() -> Array:
    var out: Array = []
    for m in _squad_combat_ranking():
        var o := m as Enemy
        if o != self:
            out.append(o.global_position)
    return out


## 有没有同伴正替我打着（只有我在挪动的时候才需要他掩护）
func _peer_suppressing() -> bool:
    for m in _squad_combat_ranking():
        var o := m as Enemy
        if o == self:
            continue
        if int(o.get("_role")) != int(Role.MOVE) and bool(o.get("_has_los")):
            return true
    return false


## 角色换岗。节拍沿用 `_reposition_cd` 那一拍，另挂 SQUAD_ROLE_TTL 的时限：
## 到点就重排 —— 不给时限的话，角色又会像奇偶制那样钉在同一个人身上。
func _refresh_role(now: float) -> void:
    if _role_until > now:
        return
    var mates := _squad_combat_ranking()
    _role = squad_role_of(mates.find(self), mates.size())
    _role_until = now + SQUAD_ROLE_TTL


## 包抄落点：目标侧向 6m 起，依次退让 4.5 / 8m，左右两个方向各试一遍；
## 每个候选先过导航吸附、再过火力轴分离。全都不行返回 INF → 调用方老实回去找掩体，
## 不许"朝一个不存在的点走位"。
func _flank_point(t: Node3D) -> Vector3:
    var to := t.global_position - global_position
    to.y = 0.0
    if to.length_squared() < 0.04:
        return Vector3.INF
    var side := Vector3(-to.z, 0.0, to.x).normalized()
    var peers := _squad_positions()
    for sgn in [1.0, -1.0]:
        for d in [6.0, 4.5, 8.0]:
            var cand: Vector3 = t.global_position + side * float(sgn) * float(d)
            if axis_conflict(cand, peers, t.global_position, 20.0):
                continue
            var snapped := _nav_snap(cand)
            if snapped != Vector3.INF:
                return snapped
    return Vector3.INF


## 交替掩护：我在挪、而同队有人在替我打 → 我不还手。
## 老代码里开火与移动互不知情（`_tick_firing` 只看视线与冷却），
## "一半压制一半包抄"因此只是两个人各自站着对射、第三个人在旁边慢慢走位，读不出配合。
func _covered_by_mate() -> bool:
    if not _tactics_squad():
        return false
    if _role == Role.SUPPRESS:
        return false
    if _tack != Tack.TO_COVER and _tack != Tack.FLANKING:
        return false
    return _peer_suppressing()


# ============================================================
#  开火（对目标：玩家或队友）
# ============================================================

func _fire_one_shot() -> void:
    var cfg: Dictionary = _cfg
    # 这一轮交火的第一枪：开口威胁一句（每个兵种一句自己的嗓子）。
    # 放在开火这一刻而不是接敌那一刻：接敌喊的是「发现他们了」（报给同伙），
    # 开火喊的是「站住！」（冲着玩家），两件事分开说，玩家才听得出局势变了。
    if not _threat_shouted:
        _threat_shouted = true
        _say("threat", global_position, -6.0, 26.0)
    var t := _tgt()
    var muzzle := _muzzle.global_position
    var eye := _tgt_eye()
    var aim := (eye - muzzle)
    var dist := aim.length()
    aim = aim.normalized()

    # 后坐力：交给关节树，双臂后顶 + 上身后仰，随后自己衰减。
    # 冲锋兵一梭子多发会连续顶几次，看着像连发后坐。
    if _rig != null:
        _rig.recoil = 1.0

    # 散布：类型基础 + 距离 + 目标移动 + 蹲姿
    var spread_deg: float = cfg["spread_base"]
    if kind != Kind.MARKSMAN:
        spread_deg = clampf(spread_deg + dist * 0.34, 2.0, 12.0)
    var cb := t as CharacterBody3D
    var p_speed: float = cb.velocity.length() if cb != null else 0.0
    spread_deg += clampf(p_speed * 0.55, 0.0, 3.5)
    if t is Player and (t as Player).is_crouched():
        spread_deg += 1.6
    spread_deg *= 1.0 + _suppression * 1.2   # 被压制 → 手抖

    var dmg_lo: float = cfg["dmg"][0]
    var dmg_hi: float = cfg["dmg"][1]
    var shots: int = cfg["shots"]
    var last_end := muzzle + aim * 40.0
    for i in shots:
        var dir := Ballistics.cone_dir(aim, spread_deg)
        var hit := _ray(muzzle, dir, 50.0, 1 | 2 | 4)
        var end_pos := muzzle + dir * 50.0
        if not hit.is_empty():
            end_pos = hit.position
            # 打中的是"我们这边"的任何人都算数：以前只认当前目标，于是瞄着队友打时
            # 玩家站在弹道上也毫发无伤（子弹穿人）。倒地的队友不再吃伤害（他已经在等救援）。
            var victim: Object = hit.collider
            var hittable: bool = victim == t or victim is Player \
                or (victim is Buddy and not (victim as Buddy).is_downed)
            if hittable:
                var dmg := randf_range(dmg_lo, dmg_hi)
                if shots > 1:
                    dmg *= clampf(1.0 - dist / 16.0, 0.35, 1.0)   # 霰弹距离衰减
                if victim is Player:
                    (victim as Player).take_damage(dmg, false, muzzle, self)
                    if randf() < 0.2:
                        _say("confirmed", global_position, -8.0, 22.0)
                else:
                    # 搭档走同一受击协议（原先这里是无类型的 call("damage") 分叉）
                    (victim as Buddy).take_damage(dmg, false, muzzle, self)
            else:
                Effects.impact(hit.position, hit.normal, Effects.surf_of(hit))
        last_end = end_pos
        # 擦身弹道：呼啸声（落点贴近目标就响）
        if end_pos.distance_to(eye) < 2.8 or (hit.is_empty() and randf() < 0.5):
            if t is Player:
                AudioManager.play_2d("whiz", -8.0, randf_range(0.9, 1.15))

    var snd := "enemy_shot" if kind != Kind.MARKSMAN else "sniper_shot"
    AudioManager.play_3d(snd, muzzle, -6.0, randf_range(0.94, 1.06) * cfg["voice_pitch"], 55.0)
    # 曳光画到真实落点（以前固定画瞄准线 40m —— 打偏/打在掩体上时曳光却穿墙飞向你）
    Effects.tracer(muzzle, last_end)
    Effects.muzzle_flash(muzzle)
    Telemetry.evt("shot", {"shooter": Telemetry.actor_id(self), "shooter_role": "enemy", "weapon": String(_cfg.get("gun", "")), "pos": Telemetry.v3(muzzle), "target": Telemetry.actor_id(t), "target_role": Telemetry.role_of(t), "pellets": shots})





# ============================================================
#  士气
# ============================================================

## 交战中每帧结算：被枪口指着、被弹雨压着，勇气一点点掉；
## 松一口气能缓回来，但挂了彩的人再也回不到当初的胆量。
func _update_morale(delta: float) -> void:
    var scale := _morale_scale()      # 今天恒 1.0：DIFF_PLAN 里还没有 morale_scale 这个键
    var cap := float(MORALE["start"])
    if hp < _hp_max * _pf("retreat_hp_frac", float(MORALE["wound_half"])):
        cap = float(MORALE["cap_wounded"])
    if hp < _hp_max * float(MORALE["wound_quarter"]):
        cap = float(MORALE["cap_critical"])        # 半条命都没了：撑不住几秒就会举手
    if _player_aiming_me():
        var drain := float(MORALE["aim_drain"])
        # 4B：掩体后已戒备 —— 墙挡得住子弹也挡得住一部分恐慌（C 场景 ~15% 的来源之一）
        if state == State.COMBAT and _cover_cp != null and alertness >= 60.0:
            drain *= Det.COVERED_AIM_DRAIN
        morale -= drain * scale * delta
    else:
        morale += float(MORALE["recover"]) * float(MORALE["recover"]) / maxf(_pf("morale_recover_s", float(MORALE["recover"])), 0.01) * delta
    morale -= _suppression * float(MORALE["suppression_drain"]) * scale * delta
    morale = clampf(morale, 0.0, cap)


## 玩家的准心线是不是正落在我身上：从他的眼睛打一条射线，第一个撞到的就是我
func _player_aiming_me() -> bool:
    if _player == null or not is_instance_valid(_player) or _player.is_dead:
        return false
    var hit := _ray(_player.eye_position(), _player.eye_forward(), 22.0, 1 | 4 | 8 | 64)
    return hit.get("collider") == self


# ============================================================
#  投降
# ============================================================

## ------------------------------------------------------------
##  4B/4C 威慑与犹豫（deterrence.gd 是纯函数表，这里只收集情境、走状态）
## ------------------------------------------------------------

## 遭遇评估入口：任何威慑事件（当面喊话/闪光/目击伤亡/士气磨穿）都汇到这里。
## 分数过性格阈值（或士气磨穿底线）→ 进 HESITATE；已在犹豫中的再喊一声 = 当场举手。
func _maybe_hesitate(shouted: bool) -> void:
    if state == State.DEAD or out_of_fight():
        return
    if state == State.HESITATE:
        if shouted:
            _surrender()             # 犹豫中喊话：当场拿下（2.4 原文"这段时间喊话就能拿下"）
        return
    var score := Det.evaluate(_deterrence_features(shouted))
    # 士气磨穿只对普通/动摇生效 —— 死硬的底线 6 点本意是"几乎磨不穿"，但三声喊话
    # 就能把士气打到 0，OR 旁路会让他照样跪（A/B 100% 的来源）。死硬只认威慑分：
    # 只有闪光+出其不意+喊话+挂彩的完整组合（≈0.92+）才够得着 0.95 的阈值。
    var by_morale := morale <= _morale_floor and temper != 0
    if score >= Det.threshold(temper) or by_morale:
        _set_state(State.HESITATE)
        _hesitate_t = randf_range(Det.HESITATE_MIN, Det.HESITATE_MAX)
        _nav_active = false
        velocity = Vector3.ZERO
        # 枪口下垂的可读信号：把瞄准姿势松成戒备（玩家看得见他"松了"）
        _rig.set_pose_named("relaxed")
        _leave_cover()


## 犹豫：枪口下垂 0.5~1s。撑完举手；被玩家打中在 take_damage 里打醒（记 ROE）。
func _tick_hesitate(delta: float) -> void:
    _hesitate_t -= delta
    if _hesitate_t <= 0.0:
        _surrender()
        return
    # 面向威胁来源（跪下之前最后盯着他）
    if _player != null and is_instance_valid(_player) and not _player.is_dead:
        var look := _player.global_position - global_position
        look.y = 0.0
        if look.length_squared() > 0.01:
            rotation.y = lerp_angle(rotation.y, atan2(-look.x, -look.z), 6.0 * delta)


## 收集情境真值给 deterrence.gd —— 这里只准读现场，加减分一律在表里。
func _deterrence_features(shouted: bool) -> Dictionary:
    var f := {}
    f["caught_off_guard"] = _caught_t > 0.0
    f["flash_blinded"] = _blind_timer > 0.0
    f["wounded_half"] = hp < _hp_max * 0.5
    f["wounded_quarter"] = hp < _hp_max * 0.25
    f["shout_received"] = shouted
    f["friend_down_recent"] = _friend_down_t > 0.0
    # 人数优势：我方还拿枪的人（玩家+活着的搭档）vs 身边 12m 同层还在战的同伴
    var my_side := 0
    if _player != null and is_instance_valid(_player) and not _player.is_dead:
        my_side += 1
    for b in get_tree().get_nodes_in_group("buddies"):
        var ob := b as Node
        if ob != null and "is_dead" in ob and not ob.is_dead:
            my_side += 1
    var friends := 0
    var firing := false
    for o in get_tree().get_nodes_in_group("enemies"):
        var om := o as Node
        if om == null or om == self or not (om is Enemy):
            continue
        var oe := om as Enemy
        if oe.state == State.DEAD or oe.out_of_fight():
            continue
        if oe.global_position.distance_to(global_position) < 12.0 \
                and Floors.same_floor(GameState.mission, oe.global_position, global_position):
            friends += 1
            if oe.state == State.COMBAT:
                firing = true
    f["player_advantage"] = my_side > friends
    f["friends_firing"] = firing
    # 掩体后且已戒备：有分配的掩体点 + 正在交战 + 警觉度高（"已戒备"的最弱代理；
    # 真正的"对门预瞄"判定等 2C 的 home_post/预瞄状态落地后替换）
    f["in_cover_alerted"] = _cover_cp != null and state == State.COMBAT and alertness >= 60.0
    return f


## 同伴投降的传染（2.4）：14m 同层还在战的人记 10s 余温。
func note_friend_down() -> void:
    _friend_down_t = 10.0


## 「非致命部位可能倒地/投降，而不是永远死战」里被漏掉的那一半：以前四肢打空血照样走 _die()。
## 现在血条见底这一枪如果落在四肢，他不死，只留 LIMB_MERCY_HP 一丝血跪地举手 —— 铐走他算逮捕，
## 想打死他得改打头或躯干。规则做成绝对的一句话（打腿永远打不死人），玩家能学、也能被断言两头钉住。
const LIMB_MERCY_HP := 1.0


static func is_less_lethal_hit(part: String, is_head: bool) -> bool:
    return not is_head and part.begins_with("limb")


## 低致命弹（IR-40）的落点：**不扣血、不判死，直接跪地举手**。
## 复用现成的 `State.SURRENDER` 而不是新造一个"倒地"状态——与 V4.4「四肢这一枪不带走人」同构：
## 上铐、HUD 播报、`arrests`／处决记账一处都不用改，多一档状态只会多一处漏判的系统。
## `force` 只决定"顿得多狠"（中弹动作），带不走命；爆头也一样迫降——
## 「逮捕枪里藏着一颗处决键」会让玩家误杀还找不到原因，这条边界是制作人拍的。
func submit(from_pos: Vector3, attacker: Node3D = null, force: float = 20.0, part: String = "") -> void:
    if state == State.DEAD or out_of_fight():
        return                      # 已经举手／戴铐的人不被重复"迫降"，否则举手播报会被刷
    var p := part
    if p == "":
        p = "torso"
    _suppression = 1.0
    _stun_timer = maxf(_stun_timer, 0.22)
    if attacker != null and is_instance_valid(attacker) and not attacker.is_dead:
        target = attacker
    _flinch = maxf(_flinch, flinch_rad(p, force))
    _flinch_side = flinch_roll(global_transform.basis.x, from_pos - global_position)
    _last_seen_pos = from_pos
    _surrender()


func _surrender() -> void:
    if state == State.SURRENDER:
        return
    _set_state(State.SURRENDER)
    _door_retreat_left = 0.0
    surrendered = true
    # 举手的人换到 SURRENDER_LAYER：玩家的"上铐射线"和枪托近战照样找他（他仍可被打、可被处决），
    # 但没有任何移动 mask 包含这一层 —— 跪在门口的人不该把整条通路堵死（制作人的第 1 条）。
    collision_layer = SURRENDER_LAYER
    collision_mask = 0
    velocity = Vector3.ZERO
    _nav_active = false

    # Rule protection is immediate; presentation lowers the real rifle before
    # handing it to physics. Hands cannot rise until that drop is acknowledged.
    _rig.begin_surrender(_gun != null and _gun.visible)
    _rig.set_pose_named("kneel")

    # 头顶白旗（反水时要摘掉，故命名）。挂在头关节上，跪着的时候旗也跟着低下来。
    var head := _rig.joint("Head")
    var flag := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = Vector3(0.22, 0.14, 0.01)
    flag.mesh = b
    flag.name = "WhiteFlag"
    flag.material_override = Effects.mat(Color(0.92, 0.92, 0.92))
    head.add_child(flag)
    flag.position = Vector3(0, 0.46, 0)
    var pole := MeshInstance3D.new()
    var pb := BoxMesh.new()
    pb.size = Vector3(0.02, 0.3, 0.02)
    pole.mesh = pb
    pole.name = "FlagPole"
    pole.material_override = Effects.mat(Color(0.8, 0.75, 0.65))
    head.add_child(pole)
    pole.position = Vector3(0.11, 0.36, 0)

    _say("surrender", global_position, -2.0, 60.0)
    # 4B 传染（2.4）：同伴看见有人跪了，10s 内的遭遇评估带 friend_down_recent 分
    for o in get_tree().get_nodes_in_group("enemies"):
        var om := o as Node
        if om == null or om == self or not (om is Enemy):
            continue
        var oe := om as Enemy
        if oe.state == State.DEAD or oe.out_of_fight() or oe.state == State.HESITATE:
            continue
        if oe.global_position.distance_to(global_position) < 14.0 \
                and Floors.same_floor(GameState.mission, oe.global_position, global_position):
            oe.note_friend_down()
    EventBus.enemy_surrendered.emit(self)


## 举手不等于安全：玩家背对且靠近时，按秒掷骰决定反水重新交战
func _tick_surrender(delta: float) -> void:
    if _rig.pickup.active():
        _tick_weapon_pickup(delta)
        return
    if _rig.restraint.phase() != "surrender_hold":
        return # no mid-kneel snap back into armed combat
    _rebel_cd -= delta
    if _rebel_cd > 0.0:
        return
    _rebel_cd = 1.0
    if _player == null or not is_instance_valid(_player) or _player.is_dead:
        return
    var to_me := global_position - _player.global_position
    var dist := to_me.length()
    if dist > REBEL_RADIUS or dist < 0.4:
        return
    # 玩家视线没落在我身上 = 背对我
    if _player.eye_forward().dot(to_me / dist) > -0.15:
        return
    if randf() < REBEL_CHANCE:
        _rebel()


func _rebel() -> void:
    if state != State.SURRENDER or _rig.restraint.phase() != "surrender_hold":
        return
    # Validate before crossing the typed RigidBody API: a freed instance cannot
    # be passed to begin(), even though begin itself validates null/live props.
    if not is_instance_valid(_gun_world) or _gun_world.is_queued_for_deletion():
        return
    if not _rig.pickup.begin(self, _gun_world, _rig):
        return
    _rig.cancel_restraint()
    collision_mask = 1 | 2 | 4 | 8
    _nav.target_desired_distance = .12
    _nav.path_desired_distance = .18
    # Remain surrender-protected and cuffable until the complete physical action.
    # Gun stays hidden; only the actual discarded prop is visible.
    EventBus.enemy_rebelled.emit(self)   # 成就「上过当」：只有真正拿起枪的反水才广播


func _cancel_weapon_pickup(reason: String) -> void:
    if not _rig.pickup.active():
        return
    _rig.pickup.abort(reason)
    _rig.pickup.restore_nav(self)
    collision_mask = _rig.pickup.old_mask
    if state == State.SURRENDER:
        _rig.begin_surrender(false)
    _rebel_cd = 3.0


func _tick_weapon_pickup(delta: float) -> void:
    var action = _rig.pickup
    if not action.valid():
        _cancel_weapon_pickup("missing_or_claim_lost")
        return
    if not action.held and (action.prop.global_position.distance_to(action.target_origin) > .24 or action.prop.linear_velocity.length() > .65):
        _cancel_weapon_pickup("prop_moved")
        return
    if action.elapsed > 16.0:
        _cancel_weapon_pickup("timeout")
        return
    action.advance(delta)
    if action.phase == "approach":
        var flat: Vector3 = action.prop.global_position - global_position
        flat.y = 0.0
        if flat.length() <= .57:
            _nav_active = false
            action.enter("settle")
        else:
            var desired: Vector3 = action.prop.global_position - flat.normalized() * .42
            desired.y = global_position.y
            if not _nav_active:
                var snapped := _nav_snap(desired)
                if not snapped.is_finite() or snapped.distance_to(desired) > .45:
                    _cancel_weapon_pickup("unreachable")
                    return
                action.target_goal = snapped
                _nav_to(snapped)
            _move(1.55, delta)
            if global_position.distance_to(action.last_position) < .002:
                action.stuck_time += delta
            else:
                action.stuck_time = 0.0
            action.last_position = global_position
            if action.stuck_time > 1.6 or action.expired():
                _cancel_weapon_pickup("blocked")
            return
    _hold(delta)
    if action.phase in ["settle", "kneel", "reach"]:
        var toward: Vector3 = action.prop.global_position - global_position
        toward.y = 0.0
        if toward.length() > .02:
            rotation.y = rotate_toward(rotation.y, atan2(-toward.x, -toward.z), delta * 3.8)
    if not action.expired():
        return
    match action.phase:
        "observe": action.enter("rise")
        "rise": action.enter("approach")
        "settle":
            var origin := global_position + Vector3.UP * .60
            var ray := PhysicsRayQueryParameters3D.create(origin, action.grip_world().origin, 1 | 4, [get_rid(), action.prop.get_rid()])
            if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
                _cancel_weapon_pickup("occluded")
            else: action.enter("kneel")
        "kneel": action.enter("reach")
        "reach":
            var shoulder: Vector3 = _rig.actor.skeleton.to_global(_rig.actor.skeleton.get_bone_global_pose(_rig.actor.skeleton.find_bone("upperarm01.R")).origin)
            var contact_ray := PhysicsRayQueryParameters3D.create(shoulder, action.grip_world().origin, 1 | 4, [get_rid(), action.prop.get_rid()])
            if not get_world_3d().direct_space_state.intersect_ray(contact_ray).is_empty():
                _cancel_weapon_pickup("grip_occluded")
            elif action.contact_error <= .035:
                action.grab(_rig.actor.skeleton)
            elif action.clock > 1.15:
                _cancel_weapon_pickup("out_of_reach")
        "grasp": action.enter("lift")
        "lift": action.enter("support")
        "support": action.enter("stand")
        "stand": action.enter("ready")
        "ready":
            # Reclaim only after grip, lift, support and stand. Aim alignment
            # remains the existing combat firing gate on subsequent frames.
            action.restore_nav(self)
            action.prop.remove_meta("pickup_owner")
            action.prop.queue_free()
            action.prop = null
            action.phase = "none"
            action.held = false
            _gun_world = null
            _gun.visible = true
            surrendered = false
            collision_layer = 8
            collision_mask = 1 | 2 | 4 | 8
            _remove_flag()
            _rig.set_pose_named("relaxed")
            morale = _morale_floor + float(MORALE["rebel_bonus"])
            _enter_combat(false)
            # 反水那一下他要开口：这一轮的第一句威胁就是他喊的，
            # 所以先把「本轮已喊过」置上，别等开第一枪时再喊一遍。
            _threat_shouted = true
            _say("threat", global_position, -5.0, 26.0)


# ============================================================
#  逮捕
# ============================================================

## 白旗和旗杆现在挂在头关节上（跪着的时候旗要跟着低下来），
## 所以两处「撤旗」都走这一个函数，别再各自去 _visual 底下找。
func _remove_flag() -> void:
    var head := _rig.joint("Head")
    if head == null:
        return
    for n in [head.get_node_or_null("WhiteFlag"), head.get_node_or_null("FlagPole")]:
        if n != null:
            n.queue_free()

## 玩家按住交互键把人铐上：撤白旗、手绕到背后，之后不再感知也不再反水。
## 判定体积故意留着 —— 上铐的人仍能被一枪打死，打死他算「处决」，评分要付代价。
func arrest() -> void:
    if state != State.SURRENDER:
        return
    _cancel_weapon_pickup("arrested")
    _set_state(State.ARRESTED)
    _door_retreat_left = 0.0
    velocity = Vector3.ZERO
    _nav_active = false
    _stun_timer = 0.0

    _remove_flag()

    # Early arrest remains immediately protected, but hands finish their safe
    # drop/down/behind path rather than teleporting behind a still-held rifle.
    _rig.begin_cuff(_gun != null and _gun.visible)
    _rig.set_pose_named("cuffed")

    var cuffs := MeshInstance3D.new()
    var cm := BoxMesh.new()
    cm.size = Vector3(0.30, 0.07, 0.09)
    cuffs.mesh = cm
    cuffs.name = "Cuffs"
    cuffs.visible = false
    cuffs.material_override = Effects.mat(Color(0.35, 0.32, 0.28))
    _rig.joint("Hips").add_child(cuffs)
    # 挂在**身后**的腰窝（与人质束带共用 HumanoidRig.BIND_LOCAL）—— 手就并在那儿。
    # 原来这行是身前 -0.20，于是手铐浮在小腹上、被铐的人看着像摊手要人抱。
    cuffs.position = HumanoidRig.BIND_LOCAL

    AudioManager.play_3d("reload_click", global_position, -4.0, randf_range(0.9, 1.1))
    SoundBus.ping(global_position, SoundBus.ARREST, 1.0, self)
    EventBus.enemy_arrested.emit(self)


# ============================================================
#  受击 / 死亡
# ============================================================

## 「敌人中弹动作」——第五阶段那条以前只有投降的一半：挨枪只改硬直与压制，身体姿态一动不动。
## 刻意不用 randf()：布点／巡逻路线／物证台面共用同一条随机流，挨一发枪多抽一次会把整局布点重洗。
## 幅度只由「部位 + 伤害」决定，侧倾方向只由「射手在他哪一侧」决定 —— 两头都是纯函数，能被断言直接问。
const FLINCH_LIMB := 0.12     # 弧度：躯干/头/四肢被打中各顿多少
const FLINCH_TORSO := 0.20
const FLINCH_HEAD := 0.28
const FLINCH_DMG_K := 0.0035  # 每点伤害再叠一点（散弹那一发比手枪那一发明显更"吃得住"）
const FLINCH_MAX := 0.42      # 上限：没有哪一枪能把他顿到趴下
const FLINCH_RECOVER := 2.4   # 每秒自己回正多少弧度
const FLINCH_ROLL_K := 0.55   # 侧倾 = 后仰 × 这个系数 × ±1（朝射手那一侧）
const FLINCH_FULL := 0.42     # 达到这个后仰量就算「满格」硬直（= FLINCH_MAX）

var _flinch := 0.0            # 当前后仰量，每帧回正
var _flinch_side := 0.0       # -1 / 0 / +1：射手在他左舷还是右舷


static func flinch_rad(part: String, amount: float) -> float:
    var base := FLINCH_LIMB
    if part == "head":
        base = FLINCH_HEAD
    elif part == "torso":
        base = FLINCH_TORSO
    return clampf(base + amount * FLINCH_DMG_K, 0.0, FLINCH_MAX)


## 只取水平分量定符号：三楼打一楼的人不该把他顿成侧翻（高低差不该进这条）
static func flinch_roll(right_dir: Vector3, to_shooter: Vector3) -> float:
    var r := Vector3(right_dir.x, 0.0, right_dir.z)
    var t := Vector3(to_shooter.x, 0.0, to_shooter.z)
    if r.length() < 0.01 or t.length() < 0.01:
        return 0.0
    return signf(r.normalized().dot(t.normalized()))


func _apply_flinch(delta: float) -> void:
    if _flinch > 0.0:
        _flinch = maxf(0.0, _flinch - delta * FLINCH_RECOVER)
    if _rig == null:
        return
    # 以前是直接转 _visual，现在交给关节树：受击变成上身后仰 + 朝射手那一侧歪，
    # 而不是整个模型（含腿）一起转 —— 转整个身体看起来像被推了一跤，不像中弹。
    _rig.flinch = clampf(_flinch / FLINCH_FULL, 0.0, 1.0)
    _rig.flinch_roll = _flinch_side


## 「打腿=逼降」的旧口径已撤：四肢中弹按 limb_mult 正常结算伤害，
## 只有血条见底那一发走 LIMB_MERCY 跪地举手（铐走他算逮捕的入口保留）。

func take_damage(amount: float, is_head: bool, from_pos: Vector3, attacker: Node3D = null, part: String = "", impact: Dictionary = {}) -> void:
    if state == State.DEAD or amount <= 0.0 or not is_finite(amount):
        return
    _cancel_weapon_pickup("damaged")
    # 仅有真实枪弹命中上下文才喷血；近战/爆炸保留原五参数行为。
    if impact.get("position") is Vector3 and impact.get("direction") is Vector3:
        var hit_pos: Vector3 = impact.position
        var hit_dir: Vector3 = impact.direction
        if hit_pos.is_finite() and hit_dir.is_finite() and hit_dir.length_squared() > 0.000001:
            var candidate := impact.get("anchor") as Node3D
            _blood_anchor = candidate if is_instance_valid(candidate) and is_ancestor_of(candidate) else _rig.joint("Head" if is_head else "Chest")
            _blood_local = _blood_anchor.to_local(hit_pos)
            Effects.blood(hit_pos, hit_dir, get_instance_id(), int(impact.get("shot_id", -1)))
    # 按命中瞬间的保护态与攻击方记账；null 是机关/未知，不猜成玩家。
    last_hit_surrendered = out_of_fight()
    last_hit_by_player = is_instance_valid(attacker) and attacker is Player
    var lethal := hp - amount <= 0.0 and not is_less_lethal_hit(part, is_head)
    # 致命射击举手/上铐者由死亡事件记 executed，同一命中不重复记两本处罚。
    if is_protected_target() and last_hit_by_player and not (last_hit_surrendered and lethal):
        EventBus.roe_violated.emit(self)
    if state == State.HESITATE:
        # 有效受击打醒；伤害反应与评分归责是两件事。
        morale -= 15.0
        _set_state(State.COMBAT)
        _enter_combat(false)
    if out_of_fight():
        _suppression = 1.0
    hp -= amount
    Telemetry.evt("hit", {"victim": Telemetry.actor_id(self), "victim_role": "enemy", "attacker": Telemetry.actor_id(attacker), "attacker_role": Telemetry.role_of(attacker), "amount": snappedf(amount, 0.1), "part": part, "head": is_head, "hp_after": snappedf(hp, 0.1), "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(from_pos), "dist": snappedf(global_position.distance_to(from_pos), 0.01), "shot_id": int(impact.get("shot_id", -1))})
    last_hit_head = is_head
    _suppression = clampf(_suppression + 0.45, 0.0, 1.0)
    _stun_timer = maxf(_stun_timer, 0.22)   # 中弹硬直
    # 队友打的 → 立刻还击队友；玩家打的 → 保持原目标
    if attacker != null and is_instance_valid(attacker) and not attacker.is_dead:
        target = attacker

    if hp <= 0.0:
        # 四肢这一枪带不走人：血见底也只是留一丝跪地举手 —— 他从「可击毙」变成「可逮捕」
        if is_less_lethal_hit(part, is_head):
            hp = LIMB_MERCY_HP
            if not out_of_fight():
                limb_submits += 1
                _surrender()
            return
        Telemetry.evt("kill", {"victim": Telemetry.actor_id(self), "victim_role": "enemy", "attacker": Telemetry.actor_id(attacker), "attacker_role": Telemetry.role_of(attacker), "part": part, "head": is_head, "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(from_pos), "dist": snappedf(global_position.distance_to(from_pos), 0.01), "shot_id": int(impact.get("shot_id", -1))})
        _die(is_head, part, impact, from_pos)
        return

    # 中弹动作：往后（并朝射手那一侧）一顿，然后自己回正。举手/上铐的人身体归投降动作管，不再叠
    if not out_of_fight():
        _flinch = maxf(_flinch, flinch_rad(part, amount))
        _flinch_side = flinch_roll(global_transform.basis.x, from_pos - global_position)

    # 被打醒：知道开枪方向
    if state in [State.PATROL, State.SUSPICIOUS, State.SEARCH]:
        _enter_combat(false)
    _last_seen_pos = from_pos
    _last_seen_valid = true
    _reposition_cd = 0.0


## 外部压制入口：子弹掠过耳边 / 爆炸震撼
func add_suppression(amount: float, from_pos: Vector3) -> void:
    if state == State.DEAD or out_of_fight():
        return
    _suppression = clampf(_suppression + amount, 0.0, 1.0)
    if _suppression >= 0.4 and state in [State.PATROL, State.SUSPICIOUS, State.SEARCH]:
        _last_seen_pos = from_pos
        _last_seen_valid = true
        _enter_combat(false)


## 近战硬直（枪托/踢击）
func apply_stun(t: float) -> void:
    if state == State.DEAD:
        return
    _stun_timer = maxf(_stun_timer, t)


func _die(is_head: bool, part: String = "", impact: Dictionary = {}, from_pos: Vector3 = Vector3.ZERO) -> void:
    if state==State.DEAD:return
    _stair_hop.pause()
    _cancel_weapon_pickup("dead")
    _rig.cancel_restraint()
    var hit_position:Vector3=impact.get("position",_rig.point_of("Head" if is_head else "Chest"))
    if not hit_position.is_finite():hit_position=_rig.point_of("Chest")
    var hit_direction:Vector3=impact.get("direction",global_position-from_pos)
    if not hit_direction.is_finite() or hit_direction.length_squared()<.000001:hit_direction=-global_basis.z
    var death_seed:=int(impact.get("shot_id",hash(str(get_path())+":"+str(part)+":"+str(is_head))))
    var presented:bool=_rig.present_death(hit_position,hit_direction,part,is_head,death_seed,from_pos if part=="grenade" else null)
    _set_state(State.DEAD)
    collision_layer = 0
    collision_mask = 0
    Hitboxes.set_active(self, false)
    velocity = Vector3.ZERO
    _nav_active = false
    # 尸体退出避让：躺平的人只剩一个 0.34 的圆在地板上，留着活人就会绕着一具尸体走位。
    _nav.avoidance_enabled = false

    # 手里的枪要掉在地上（制作人的第 6 条）：枪挂在 _visual 下面，以前只把身体按倒，
    # 于是它停在离地约 0.4m 的持枪姿态上 —— 看着像尸体旁边悬着一把枪。
    # 注意要在倒地补间开始**之前**取变换，否则复制出来的是已经躺平的姿势。
    if not presented and _gun != null and _gun.visible:
        _drop_weapon_visual()
        _gun.visible = false

    if not presented:
        # Legacy fallback remains available if a production presenter rejects setup.
        _rig.set_pose_named("downed")
        var dir_sign := 1.0 if randf() > 0.5 else -1.0
        var tw := create_tween()
        tw.set_parallel(true)
        tw.tween_property(_visual, "rotation:x", deg_to_rad(-90) * dir_sign, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
        tw.tween_property(_visual, "position:y", 0.12, 0.35)
        tw.chain().tween_callback(_finish_blood_pool)

    if is_head:
        AudioManager.play_2d("kill_confirm", -6.0)
    else:
        AudioManager.play_2d("kill_confirm", -10.0, 0.8)
    EventBus.enemy_died.emit(self)


func _finish_blood_pool() -> void:
    if state != State.DEAD or _rig == null:
        return
    var origin := _rig.point_of("Chest")
    if is_instance_valid(_blood_anchor):
        origin = _blood_anchor.to_global(_blood_local)
    Effects.death_blood(origin)


# ============================================================
#  移动（寻路 + 遇门开门）
# ============================================================

func _nav_to(pos: Vector3) -> void:
    _nav.target_position = pos
    _nav_active = true


## 避让回调：引擎算完一帧的 RVO 就把「避开同伴的安全速度」送过来。
func _on_avoidance_velocity(v: Vector3) -> void:
    _avoid_vel = v
    _avoid_fresh = true


## 顶住之后往哪一侧让。优先听避让系统的：它回的那条安全速度哪怕弱到不能直接采用，
## 横向分量指的方向通常就是唯一还走得通的缝。它什么都没说（没路径时恒回零向量）
## 才退回各自随机定的一侧 —— 否则一对里两人各掷一次硬币，一半概率往同一侧挤。
func _yield_side(dir: Vector3) -> float:
    return Ai.yield_side(dir, _avoid_vel, _avoid_side)


## 站着不动的那些帧也得把物理走完：清掉「想去」、把速度收干、重力照常积分。
## nav.velocity 是引擎不会替我们清的字段，留着上一帧的方向会让站着开枪的人
## 在观察账里被读成「想走却走不动」（实测那次 2.13s「前面没东西」就是这么来的）；
## 而不调 move_and_slide 的话连重力都不积分 —— 站定的人会悬着不掉。
func _hold(delta: float) -> void:
    _stair_hop.pause()
    _nav.velocity = Vector3.ZERO
    velocity.x = move_toward(velocity.x, 0.0, delta * 20.0)
    velocity.z = move_toward(velocity.z, 0.0, delta * 20.0)
    velocity.y -= GRAVITY * delta
    move_and_slide()


func _move(speed: float, delta: float) -> void:
    if _door_retreat_left > 0.0:
        _stair_hop.pause()
        _door_retreat_left = maxf(0.0,_door_retreat_left-delta)
        if not Ai.step_door_retreat(self,_door_retreat_dir,_door_retreat_origin,speed,delta):
            _door_retreat_left = 0.0
        return

    if not _nav_active:
        _hold(delta)
        return

    if _nav.is_navigation_finished():
        _nav_active = false
        _hold(delta)
        return
    var next := _nav.get_next_path_position()
    var dir := next - global_position
    dir.y = 0.0
    if dir.length() < 0.05:
        _hold(delta)
        return
    dir = dir.normalized()

    # 想走的方向交给引擎的避让系统，它换回一条「不会撞到同伴」的安全速度。
    # 上一帧被顶到走不动（move_and_slide 会把撞死的分量清零）就累计时间，
    # 攒够 AVOID_STALL 便侧身让开半边：该先过去的先过去，另一个跟在后面，
    # 而不是两个人在门框里互相推。
    var want := dir * speed
    _nav.velocity = want
    # 避让采纳 + 顶住让路 + 卡住自救：策略本体收编进 ai_common（5.1 公共件第一批，
    # 数值/分支顺序逐字保留；_avoid_fresh 在调用后清零、计数器留在本类——与原实现同拍）。
    var st := Ai.steer(dir, speed, delta, want, _avoid_fresh, _avoid_vel,
            _avoid_stall, _avoid_give, _avoid_side_now, _nav.avoidance_priority,
            velocity, _yield_side(dir))
    _avoid_fresh = false
    _avoid_stall = st["stall"]
    _avoid_give = st["give"]
    _avoid_side_now = st["side_now"]
    want = st["want"]

    var us := Ai.unstuck_step(dir, speed, delta, velocity, _stuck_total, _unstuck,
            _unstuck_dir, Callable(self, "_clear_side"), UNSTUCK_GIVEUP)
    _stuck_total = us["stuck_total"]
    _unstuck = us["unstuck"]
    _unstuck_dir = us["unstuck_dir"]
    if us["fired"]:
        unstuck_runs += 1
    if us["giveup"]:
        _nav_active = false
        nav_giveups += 1
    if us["has_override"]:
        want = us["want_override"]

    var hop: Dictionary = _stair_hop.step(self, dir, speed, delta, not is_dead and state not in [State.SURRENDER, State.ARRESTED, State.DEAD, State.HESITATE])
    if hop.active:
        want = hop.want
    if hop.launch:
        velocity.y = _stair_hop.JUMP_SPEED
        _unstuck = 0.0
        _stuck_total = 0.0
        _avoid_stall = 0.0

    velocity.x = want.x
    velocity.z = want.z
    velocity.y -= GRAVITY * delta

    # 面向移动方向。交战有视线时朝向由 _update_gun_aim 独占：身体端枪指人、腿横移。
    # 这里曾经无条件再拉一次移动朝向 —— 两个 lerp 的目标（横移方向 vs 玩家方向）
    # 相差 90~135°，近距离面对面时又因半径小角速度放大，就是"快速左右转动抽搐"的主源。
    if not _aim_owns_facing():
        var target_yaw := atan2(want.x, want.z) + PI
        rotation.y = lerp_angle(rotation.y, target_yaw, delta * 8.0)

    var was_on_wall := move_and_slide()

    # 卡门检测 → 开门
    if is_on_wall():
        _stuck_time += delta
        _door_check_cd -= delta
        if _stuck_time > 0.35 and _door_check_cd <= 0.0:
            _door_check_cd = 0.8
            _try_open_door_ahead(want)
            _stuck_time = 0.0
    else:
        _stuck_time = 0.0
    _tick_door_in_hand()


## 自救往哪挪：左右和身后各探一遍，挑空位最大的那个方向斜着走。
## 只看胸口高度会漏掉沙发/集装箱这类矮掩体 —— 那正是把 AI 顶住的东西，所以胯部也打一条。
func _clear_side(dir: Vector3) -> Vector3:
    return Ai.clear_side(global_position, dir, Callable(self, "_gap"))


func _gap(side: Vector3) -> float:
    return Ai.gap_h2(get_world_3d().direct_space_state, global_position, side, get_rid())


func _clear_at(from: Vector3, side: Vector3) -> float:
    return Ai.gap_at(get_world_3d().direct_space_state, from, side, get_rid())


## 找门要按「想去的方向」打射线，不能按「面向」：ALERT/COMBAT 里身体是朝着玩家转的
## （要举枪指人），脚却往门口踩 —— 按面向找门就永远瞄偏，人一直顶在关着的门板上磨。
## 归因账实测「顶在门板上」最长连续 0.85~1.05s，现场都是身体贴门、想去方向与面向差得远。
func _try_open_door_ahead(dir: Vector3) -> void:
    var result := Ai.resolve_blocking_door(self, dir)
    var door: Door = result.door
    if door == null: return
    if result.action == &"open" or result.action == &"kick":
        _door_in_hand = door
        _hand_side = door.side_of(global_position)
    var retreat: Vector3 = result.retreat
    if retreat.length_squared() > .01:
        if _door_retreat_left <= 0.0:
            _door_retreat_dir = retreat
            _door_retreat_origin = global_position
            _door_retreat_left = 1.2


## 穿过门口之后把门带上：他不再暴露在你的视线里，你也更难判断他刚才进了哪间房。
## 只在「符号翻到另一侧」那一下动作，所以不会一路走一路关门。
func _tick_door_in_hand() -> void:
    if _door_in_hand == null:
        return
    if not is_instance_valid(_door_in_hand):
        _door_in_hand = null
        return
    if _hand_side != 0 and _door_in_hand.is_open and _door_in_hand.side_of(global_position) == -_hand_side:
        _door_in_hand.ai_close()
        _door_in_hand = null
        _hand_side = 0


# ============================================================
#  视觉小动作
# ============================================================

func _update_gun_aim(delta: float) -> void:
    if state == State.ALERT:
        # 戒备：枪抬起但没有锁定目标，朝向搜索方向
        _aim_pitch = rad_to_deg(-0.18)
        _set_gun_pitch(deg_to_rad(-0.18), delta * 6.0)
        return
    if state == State.COMBAT and _has_los:
        var t := _tgt()
        if t != null and is_instance_valid(t) and not t.is_dead:
            var to_p := _tgt_eye() - _muzzle.global_position
            var target_yaw := atan2(to_p.x, to_p.z) + PI
            rotation.y = lerp_angle(rotation.y, target_yaw, delta * 10.0)
            # 枪口俯仰
            var flat := Vector3(to_p.x, 0, to_p.z)
            var pitch := atan2(-to_p.y, flat.length())
            if _suppression > 0.55:
                pitch += deg_to_rad(28.0)   # 被压制：压枪缩头
            _aim_pitch = rad_to_deg(pitch)
            _set_gun_pitch(pitch, delta * 10.0)
            return
    _aim_pitch = 0.0
    _set_gun_pitch(0.0, delta * 6.0)


## 交战且有视线时，身体朝向由 _update_gun_aim 独占（判定条件与那边逐字一致）；
## 追击/巡逻等其余场景仍面向移动方向。两处同时拉扯就是近距离抽搐的根源。
func _aim_owns_facing() -> bool:
    if state != State.COMBAT or not _has_los:
        return false
    var t := _tgt()
    return t != null and is_instance_valid(t) and not t.is_dead


## 枪挂在右手上，整条手链都会被姿势和瞄准叠加带着旋转。
##
## 这里**不能**用「把各关节的 rotation.x 加起来」来减掉已累积的俯仰 —— 那个近似只在
## 链条里每一节都只有 X 旋转时成立。枪挂 Chest 时躯干确实满足；挂到手上之后链条里
## 多了肩关节的 Z 外展（±35°），Euler 分量相加和真实合成旋转就��不上，
## 实测请求 -10° 结果枪口仰角变成 -89°（枪直接指向脚下）。
##
## 所以改成伺服：直接量枪口**实际**的世界仰角，按差值补。再叠加一个 k 做缓动。
func _set_gun_pitch(world_pitch: float, k: float) -> void:
    # 与 buddy.gd 同一把式子（逐字对齐，P4-3 S1）：绕右手握点转 + 左手用两骨 IK
    # 跟住护木。规矩（哪几个姿势接管、极向量往哪弯）在 HumanoidRig.support_hand_on
    # 里，敌人和队友共用；原先这里多一层 _aim_support_hand 转发壳，已删。
    if _gun == null or _rig == null:
        return
    var fwd := -_gun.global_transform.basis.z
    var now := asin(clampf(fwd.y, -1.0, 1.0))
    _gun_pitch += (world_pitch - now) * k
    _gun.transform = HumanoidRig.weapon_pitch_transform(_gun_pitch)
    _rig.support_hand_on(_gun)


func _update_rig(delta: float) -> void:
    if _rig == null:
        return
    # 【2026-10-24 性能切片结论】rig 姿态降频（30Hz 错峰）试过两版都被 verify 巡逻位移
    # 断言逮住（820/1，复现 3/3）：①直接跳帧改变脚步 randf 的全局流消费节奏；
    # ②rig 内加「账目逐位、仅骨骼降频」的便宜路径仍红 —— 命中框从 33ms 前的旧骨骼
    # 提交，移动敌人的弹道判定点漂几厘米就翻转命中部位/生死，投降/士气/下游抽签
    # 全部级联改写。**姿态陈旧与 hitscan + 全局流确定性不相容**，骨架推进必须 60Hz。
    # 视觉错峰（_vision_timer 初相位）不碰姿态与命中框，已证绿，保留。
    _sync_pose()
    var speed := Vector2(velocity.x, velocity.z).length()
    # 上半身朝枪口方向压：交战时往前俯，巡逻时基本不压
    _rig.aim_pitch = _aim_pitch if state == State.COMBAT else 0.0
    _rig.aim_weight = 0.55 if state == State.COMBAT else 0.15
    # 蹲与探头：写连续量给关节树自己平滑（不是 set_pose_named —— 那条路会被
    # _sync_pose() 按 state 每帧抢回 relaxed，探针第一次就栽在这儿）。
    # 每帧写同一个值是免费的：rig 的静止早退会把"还在往目标走"算进在动的条件里。
    _rig.crouch = _crouch_amt
    _rig.lean = _lean_amt
    if _rig.has_method("set_gaze_target"):
        var visible_target := _tgt()
        var live_visible: bool = _has_los and visible_target != null and is_instance_valid(visible_target) and not visible_target.is_dead and state == State.COMBAT
        _rig.call("set_gaze_target", _tgt_eye() if live_visible else Vector3.ZERO, live_visible)
    var steps_before := _rig.step_serial
    _rig.update(delta, speed)
    if _rig.restraint.release_pending:
        if _gun != null and _gun.visible:
            _gun_world = _drop_weapon_visual()
            _gun.visible = false
        if _gun == null or not _gun.visible:
            _rig.restraint.acknowledge_weapon_release()
    var cuffs := _rig.joint("Hips").get_node_or_null("Cuffs") as Node3D
    if cuffs != null:
        cuffs.visible = state == State.ARRESTED and _rig.restraint.phase() == "cuffed_hold"
        if cuffs.visible:
            cuffs.global_position = (_rig.point_of("Hand_L") + _rig.point_of("Hand_R")) * .5
    # 脚步：rig 每跨过半步 step_serial 加 1，步频跟着速度变也不会连响或漏响
    if speed > 0.3 and is_on_floor() and _rig.step_serial != steps_before:
        AudioManager.play_3d("enemy_footstep", global_position, -14.0, randf_range(0.9, 1.1), 14.0)


## 状态 → 姿势。**以前只有投降/上铐/倒地会换姿势，交战与巡逻是同一副动作**
## （`set_pose_named("aim")` 全项目没有任何运行时代码调用过），于是玩家读不出
## 他是不是正在瞄自己 —— 制作人报的「敌人拿枪的动作很怪」的一半是这个。
## 只在名字真的变了时才 set_pose：那函数会 bump 版本号并重启平滑，每帧无脑调
## 会把关节树的「静止即跳过」早退废掉（十几个角色 × 20 个关节）。
func _sync_pose() -> void:
    # Gameplay state is authoritative even when a save/fixture/system restores
    # it directly rather than going through _rebel/_die. Never let an old
    # surrender timeline keep overriding an armed combat pose.
    if state not in [State.SURRENDER, State.ARRESTED] and _rig.restraint.mode != "none":
        _rig.cancel_restraint()
    var want := "relaxed"
    match state:
        State.COMBAT:
            want = "aim"
        State.SURRENDER:
            want = "relaxed" if _rig.pickup.active() else "kneel"
        State.ARRESTED:
            want = "cuffed"
        State.DEAD:
            want = "downed"
    if _rig.pose_name() != want:
        _rig.set_pose_named(want)


func _drop_weapon_visual() -> RigidBody3D:
    if _rig.has_method("drop_visual_weapon"):
        return _rig.call("drop_visual_weapon",_gun) as RigidBody3D
    return Effects.drop_prop(_gun)
