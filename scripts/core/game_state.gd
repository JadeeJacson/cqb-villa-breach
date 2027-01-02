extends Node
## 全局状态（autoload）：运行模式、随机种子、输入注册、设置持久化、每日最佳成绩。

const SETTINGS_PATH := "user://settings.cfg"

## 任务表（哪张图、什么简报、什么分数线）。新脚本不进全局类表，只能 preload 引用。
const Missions = preload("res://scripts/world/missions.gd")
## 行动表（在这张图上干什么、什么玩法、什么分数线）—— 见 scenarios.gd 顶部关于两张表分工的说明
const Scenarios = preload("res://scripts/world/scenarios.gd")
## 玩法表（清剿/解救/守点/突袭 四种）：只有种类数要用它，具体参数一律问行动表
const Objectives = preload("res://scripts/world/objectives.gd")
## S4/P1 导演纯函数表（技能估计/压力输入）：apply_career 落账时问它要技能分
const Adaptive = preload("res://scripts/world/adaptive_director.gd")

var daily_mode := false          # 是否每日挑战
var daily_seed := 0              # 每日种子（YYYYMMDD）
var pending_seed := 0            # 本次关卡构建用的种子
var auto_start := false          # reload 后是否跳过主菜单直接开局
var with_buddy := false          # 双人小队模式（AI 队友）
var best_scores := {}            # "2026-10-01" -> "S"

# ---- 设置 ----
var sensitivity := 0.0022        # 鼠标灵敏度（rad / pixel）
signal master_mute_changed(muted: bool)
var master_muted := false
var volume_db := 0.0             # 主音量
var voice_volume_db := 0.0       # 语音分轨音量（P4-5 F2，0=与总音量齐平）
var ambience_volume_db := 0.0    # 环境分轨音量（同上）
var fov := 75.0                  # 基础视场角
## Independent comfort option, deliberately not part of any graphics quality preset.
const WALK_BOB_NAMES := ["关闭", "减弱 50%", "标准"]
var walk_camera_bob := 2:
    set(value):
        walk_camera_bob = clampi(value, 0, WALK_BOB_NAMES.size() - 1)

## Still/animated main menu preview, independent of in-game walk motion and quality.
signal menu_motion_changed(enabled: bool)
var menu_background_motion := true:
    set(value):
        if menu_background_motion == value:
            return
        menu_background_motion = value
        if not ui_reduced_motion:
            menu_motion_changed.emit(value)

## Accessibility preference for nonessential menu/loading motion. Independent
## of render presets and of all in-world camera/character motion.
signal ui_motion_changed(reduced: bool)
var ui_reduced_motion := false:
    set(value):
        if ui_reduced_motion == value:
            return
        ui_reduced_motion = value
        ui_motion_changed.emit(value)
        if menu_background_motion:
            menu_motion_changed.emit(not value)


## A presentation preference only for fixtures using LampFx. Deliberately
## independent of menu motion, rendering presets and other light effects.
signal steady_fixture_lights_changed(enabled: bool)
var steady_fixture_lights := false:
    set(value):
        if steady_fixture_lights == value:
            return
        steady_fixture_lights = value
        steady_fixture_lights_changed.emit(value)


func toggle_steady_fixture_lights() -> void:
    steady_fixture_lights = not steady_fixture_lights
    save_settings()


func menu_motion_enabled() -> bool:
    return menu_background_motion and not ui_reduced_motion

const FEEL_NAMES := ["关", "减弱", "标准"]
var fps_feel := 2                # 第一人称枪械手感增强层：0 关 / 1 减弱(50%) / 2 标准
var hurt_fx := 2                 # 第一人称受击画面（边缘血丝等）：0 关 / 1 减弱(50%) / 2 标准
var nvg_strength := 1.0         # temporal gain multiplier, not a world light
var nvg_noise := 0.35           # adjustable sensor noise
var fullscreen := false          # F11 切换，持久化

# ---- 出发前的装备（也是持久化的：这一局的打法由这几项决定）----
var suppressor := false          # 步枪/手枪装抑制器：枪声半径 46m → 9m
var optic := 0                   # 0 红点、1 三倍镜（见 WeaponData.OPTIC_*）

## S4 自适应导演开关（热键 O 切，**不持久化**）：只拨听觉警觉/接敌犹豫/士气
## 三类"感觉"杠杆，各夹 ±30%；决定性种子 = 关卡种子 ⊕ 档案摘要。
## 默认关——verify 的警觉精确值断言就是默认档的哨兵。
var adaptive := false

## Bot 学习 P1 布防适应开关（设计 5.2 定版：默认开、幅度保守——倍率在计划
## 文件里已夹 [0.5, 2.0] 并过保底，运行时加载器再夹一遍）。关 = 所有 builder
## 走原抽法，站位分配序列与接线前逐字一致（verify_defense_wiring 钉住）。
## 持久化口径注：adaptive 本身是会话级热键开关、不进存档；本开关在设计里是
## 「设置项：布防适应 开/关」，故按设置项口径进存档（mission 段），与
## adaptive 的差异是刻意的，见 P1_WIRING_REPORT。
var defense_adaptation := true

## Bot 学习 P2 BotProfile 选择面：本局敌人/搭档读哪份行为参数档案
## （data/telemetry/bot_profiles/<id>.json，加载器 scripts/ai/bot_profile.gd）。
## 默认 baseline_v0 = 收口时的代码现值，行为逐字不变（P2 硬门 verify 钉住）。
## 不进存档：开局在创建角色之前调用 prepare_bot_profile，
## 测试/锦标赛驱动可直接写本字段点名档案。rookie 与 baseline_v0 数值等价
## （rookie 即 gen0 基线），区别只在身份与 derived_from 记账。
var bot_profile_id := "baseline_v0"


## 角色在 _ready 里缓存档案，必须早于建图和 add_child。锁定时保留外部指定值。
func selected_bot_profile() -> String:
    return bot_profile_id if Engine.has_meta("cqb_bot_profile_lock") else profile_for_difficulty()


func prepare_bot_profile() -> void:
    bot_profile_id = selected_bot_profile()


## 难度 → BotProfile 映射（P2 第四件写死；2026-11-11 制作人拍板加第五档）：
## 标准→rookie、硬核→veteran、噩梦→elite、进化→evolved_g9i9；噩梦且战术档
## 为小队档（enemy_tactics ≥ TACTICS_SQUAD）时升 ace——ace 是末代最优的协同
## 特化变体，只有真有小队协同的局才吃得到它的协同组参数。
## ⚠ 全部四档（rookie/veteran/elite/ace）与进化体验档 evolved_g9i9 都标
## experimental：四档 160 局验收 0/4 达线；evolved_g9i9（本机 10 代完整进化
## 最优 g9i9）160 局复验 1/4 达线（留出图 1.664 达线、商场 1.053 未达）。
## baseline_v0 与 rookie 数值即代码现值，默认行为不变。
func profile_for_difficulty() -> String:
    if difficulty == DIFF_NIGHTMARE and enemy_tactics >= TACTICS_SQUAD:
        return "ace"
    match clampi(difficulty, 0, DIFF_PLAN.size() - 1):
        DIFF_HARD:
            return "veteran"
        DIFF_NIGHTMARE:
            return "elite"
        DIFF_EVOLVED:
            return "evolved_g9i9"
        _:
            return "rookie"

## 潜行规则开关（PLAN_stealth §1.5 载体：热键 P 切，**不持久化、不进菜单**）。
## 只圈别墅（mission==0）：听觉加介质 / 死亡改「目击或听见」/ 情报走听觉不再瞬移。
## 听觉那一路的实际开关是 Hears.enabled（由 main.gd 随本位一起拨），本位是 UI 与
## ②③④两类消费的判据。默认关＝全部老手感逐字不变。
var stealth := false

## D3 每枪配件：gun_id → {"suppressor": bool, "optic": int}。
## 这两行旧全局字段**保留**：没配置的枪回落到它们（老存档零迁移、行为逐位一致），
## 装配（weapon_manager）与存档走 per-gun 值 —— D3 验收禁止的「全局布尔包装」
## 指的是"所有枪共享一个开关"，数据模型现在是每枪一份。
var gun_attachments: Dictionary = {}


## AK 默认机械瞄具，保留明确选择过的每枪设置及旧存档的三倍镜。
func _default_optic(gun_id: String) -> int:
    if WeaponData.classic_ak(gun_id) and optic == WeaponData.OPTIC_DOT:
        return WeaponData.OPTIC_IRON
    return optic

func attachments_for(gun_id: String) -> Dictionary:
    var att: Dictionary = gun_attachments.get(gun_id, {})
    var sight := int(att.get("optic", _default_optic(gun_id)))
    if gun_id == "mp5":
        sight = WeaponData.OPTIC_IRON
    elif sight == WeaponData.OPTIC_IRON and not WeaponData.classic_ak(gun_id):
        sight = WeaponData.OPTIC_DOT
    return {
        "suppressor": bool(att.get("suppressor", suppressor)),
        "optic": sight,
        "flashlight": bool(att.get("flashlight", false)),
        "mag": String(att.get("mag", "std")),
        "stock": String(att.get("stock", "std")),
    }


## 写某把枪的弹匣（枪匠一期：std/extended/quick，无解锁门槛）
func set_gun_mag(gun_id: String, value: String) -> void:
    var att: Dictionary = gun_attachments.get(gun_id, {})
    att["mag"] = value if value in ["std", "extended", "quick"] else "std"
    gun_attachments[gun_id] = att


## 写某把枪的枪托（枪匠一期：std/stable/light，无解锁门槛）
func set_gun_stock(gun_id: String, value: String) -> void:
    var att: Dictionary = gun_attachments.get(gun_id, {})
    att["stock"] = value if value in ["std", "stable", "light"] else "std"
    gun_attachments[gun_id] = att


## 写某把枪的战术手电侧挂（无解锁门槛：它是照明工具，不是奖励）
func set_gun_flashlight(gun_id: String, on: bool) -> void:
    var att: Dictionary = gun_attachments.get(gun_id, {})
    att["flashlight"] = on
    gun_attachments[gun_id] = att


## 写某把枪的抑制器（两道闸在这里收口：没解锁、或这把枪根本装不上
## （WeaponData.sup_avail 是唯一真值），一律写 false——配置层不许存下实战不认的值）
func set_gun_suppressor(gun_id: String, on: bool) -> void:
    if on and (not is_unlocked("suppressor") or not WeaponData.suppressor_ok(gun_id)):
        on = false
    var att: Dictionary = gun_attachments.get(gun_id, {})
    att["suppressor"] = on
    gun_attachments[gun_id] = att


## 写某把枪的瞄具（同上：三倍镜没解锁回落红点；枪身固定瞄具
## （WeaponData.fixed_optic）沿用枪身瞄具）
func set_gun_optic(gun_id: String, kind: int) -> void:
    var gun := WeaponData.make(gun_id)
    if gun.fixed_optic:
        kind = gun.optic
    elif kind == WeaponData.OPTIC_IRON:
        if gun_id != "ak":
            kind = WeaponData.OPTIC_DOT
    elif kind != WeaponData.OPTIC_DOT and not is_unlocked("scope"):
        kind = WeaponData.OPTIC_DOT
    var att: Dictionary = gun_attachments.get(gun_id, {})
    att["optic"] = kind
    gun_attachments[gun_id] = att

## 三个槽各带哪把枪（索引 = 槽位：0 主武器 / 1 破门 / 2 副武器）。
## 键位仍是 1/2/3——加枪不改背包大小，改的是"每个槽装什么"，
## 于是"带哪把"变成一个真决策，而不是又多两个键。
var loadout_guns: Array[String] = ["ak", "m870", "p17"]

## 这个槽此刻真正能用哪把枪。校验只有一条：必须是该槽 CATALOG 的成员，
## 不是就回落该槽首把。**枪本身没有解锁门**（解锁目录 UNLOCKS 里只有抑制器
## 与倍镜两项，回归有断言钉着 all guns available）——旧注释曾写"已解锁才给用"，
## 是已废弃设计的残留，2026-11-03 P4-2 M3 按实现改正。校验放在读时同理：
## settings.cfg 是明文，手改一个不存在的 id 不能让装配拿到空气枪。
func gun_id(slot: int) -> String:
    var list := WeaponData.ids_for_slot(slot)
    if list.is_empty():
        return "ar15"
    var want := String(loadout_guns[slot]) if slot >= 0 and slot < loadout_guns.size() else String(list[0])
    if not list.has(want):
        return String(list[0])
    return want


## 该槽能循环到的候选 = 该槽全表（枪无解锁门，见 gun_id 注）。
func gun_choices(slot: int) -> Array[String]:
    var list := WeaponData.ids_for_slot(slot)
    var out: Array[String] = []
    for id in list:
        out.append(String(id))
    return out


func gun_display_name(slot: int) -> String:
    return WeaponData.make(gun_id(slot)).display_name


func cycle_gun(slot: int) -> void:
    var list := gun_choices(slot)
    if list.is_empty():
        return
    var at := list.find(gun_id(slot))
    var nxt := String(list[(at + 1) % list.size()])
    while loadout_guns.size() <= slot:
        loadout_guns.append("ar15")
    loadout_guns[slot] = nxt
    save_settings()

# ---- 难度分级：改的是「这局有多硬」，不改的是「怎么打才对」----
# 只有四项参与缩放：人数、类型比例、敌方 hp（TTK）、伤害/散布/开火节奏。
# 移动速度与 combat_speed 故意不在表里 —— 那是 V3.1 交火手感的既有标定，动它等于重做冲锋兵的判定。
# 2026-10-25 制片拍板重排：删「宽松」（制作人实玩确认最低档太软），原标准/硬核各降一档，
# 新增「噩梦」为最高档 —— 行为全面警戒 + 人质看守人盾处决 + 进攻闪光（见 enemy.gd 的 vigilant 门控）。
# 纪律不变：**标准档（现 index 0）的 hp/dmg/spread/rate 逐字等于旧表标准行**，
# 迁移只是删行加行，不动旧数值；vigilant/hear/morale_scale 只许出现在噩梦行。
const DIFF_STANDARD := 0
const DIFF_HARD := 1
const DIFF_NIGHTMARE := 2
## 第四档「进化」（2026-11-11 制作人拍板接入体验）：数值行逐字抄标准档，
## 只换 BotProfile 为进化最优档案 evolved_g9i9（见 profile_for_difficulty）。
## 数值抄标准行是刻意的：10 代进化全部在 difficulty=0（标准）下训练，
## 同数值才能与「标准」档一对一对照出 AI 行为参数的差异；不带噩梦行为钥匙。
## 仍标 experimental：160 局正式复验仅 1/4 达线，见 data/telemetry/bot_profiles/
## evolved_g9i9.json 的 note 与 docs/qa/p2-evolution-20261111/。
const DIFF_EVOLVED := 3
const DIFF_NAMES := ["标准", "硬核", "噩梦", "进化"]
## truck_escape 只有商场消费。2026-10-13 商场重构为四层（步行路程实测 1435.6m，
## 目标 27+，约为旧版两倍），倒计时按同比例放宽：240/180/120 → 720/600/480。
## 占位值，等制作人窗口里实机跑过再校准（probe_route_len 量路程，missions.gd 对 par）。
## 噩梦行新增三把行为钥匙（其余档读不到即为老行为，逐字不变）：
##   vigilant=true  打开 enemy.gd 的警戒行为层（开局全警戒/贴掩体/瞄声源/不离岗/探头拉满）
##   hear           声音警觉增益倍率（听觉灵敏）
##   morale_scale   士气缩放（0.55 = 明显更顽固，看守用独立钉死值）
## ============================================================
##  调参通道总账（2026-11-03 P4-3 S3）：影响敌人行为的一共五条通道，
##  以前职责全靠各通道自己的头注、没有一处合账。调平衡前先看这张表：
##   ① 难度 DIFF_PLAN（本文件）→ scaled_kind 缩放 hp/dmg/spread/pause 四项
##      + 噩梦行行为钥匙（vigilant/hear/morale_scale）；enemy._ready 消费。
##   ② 战术层 enemy_tactics（本文件 F5 档位）→ 门控掩体/蹲/探头/小队协同，
##      与难度正交、默认全开；enemy 各战术 tick 消费。
##   ③ 自适应 Adaptive（world/adaptive_director.gd，默认关）→ 只乘三处感觉
##      杠杆：听觉（_on_heard）、士气（shout/witness）、接敌犹豫（_enter_combat），
##      消费点清单在该文件头注；关着时恒 1.0、逐字不变。
##   ④ 时段 PERC_VARIANTS（enemy.gd）→ 按时段给视/听感知倍率，_perc() 消费。
##   ⑤ 潜行开关 GameState.stealth（仅别墅）→ Hears.enabled 与 see_acc 计量
##      的启用条件；规则本体在 stealth 相关套件。
##  乘法关系（最容易踩的一条）：听觉警觉的累加在 enemy._on_heard 一行里
##  三路相乘——声音增益 × 难度 hear（①，仅噩梦行）× Adaptive hear（③）；
##  时段 hear（④）不乘这一行、作用在 _react_to_sound 的反应/移动半径上。
##  动其中一路前先想另外几路。士气同理受 ①morale_scale × MORALE 表 × 性格
##  temper × ③morale 四路决定。
## ============================================================
const DIFF_PLAN := [
    {"enemies": 12, "marksmen": 2, "rush": 3, "hp": 1.0, "dmg": 1.0, "spread": 1.0, "rate": 1.0, "truck_escape": 600.0},
    {"enemies": 14, "marksmen": 3, "rush": 4, "hp": 1.25, "dmg": 1.35, "spread": 0.85, "rate": 0.8, "truck_escape": 480.0},
    {"enemies": 16, "marksmen": 4, "rush": 4, "hp": 1.35, "dmg": 1.5, "spread": 0.8, "rate": 0.75, "truck_escape": 420.0,
     "vigilant": true, "hear": 1.35, "morale_scale": 0.55},
    # 进化体验档（DIFF_EVOLVED=3）：逐字抄标准行 —— 训练条件是 difficulty=0，
    # 同数值只换 AI 参数，体验时才能把「进化」与「标准」的差异归因到行为参数上。
    {"enemies": 12, "marksmen": 2, "rush": 3, "hp": 1.0, "dmg": 1.0, "spread": 1.0, "rate": 1.0, "truck_escape": 600.0},
]
var difficulty := DIFF_STANDARD

## 关卡时段变体：0 号「夜间」是制作人已经实机验过的那一版，所以它既是默认值、也是回归钉住的契约值。
## 第 4 档「停电」是别墅专属（villa_blackout.gd 接入 villa_mission_builder）：
## 循环与显示都走 variant_count()，其余图仍按三档走，别把停电档漏给没有停电语义的图。
const VARIANT_NAMES := ["夜间", "白天", "雨夜", "停电"]
var level_variant := 0

## 任务（哪张图）：0 号别墅是已验过的那版。选图与难度、时段一样是持久化偏好，
## 越界编号夹回表尾 —— 与 DIFF_PLAN / VARIANT_NAMES 同一约定。
var mission := 0

func mission_name() -> String:
    return Missions.name_of(clampi(mission, 0, Missions.count() - 1))

func cycle_mission() -> void:
    # P1 主菜单聚焦：沿首屏可见表循环（跳过 WIP 图），与 main_menu 地图行同口径。
    var visible := Missions.menu_missions()
    var vi := visible.find(mission)
    mission = int(visible[posmod((vi if vi >= 0 else 0) + 1, visible.size())])
    # 换图之后这一图没排上的玩法要回落（北仓/商场只有清剿），否则读档的人会停在
    # "北仓·守点"这种表里不存在的组合上，屏幕上写着守点、判据却是清剿 —— 那是在撒谎
    op = int(Scenarios.lookup(mission, op).get("op", 0))
    save_settings()


## 玩法（在这张图上干什么）：0 号「清剿」＝制作人验过的那一局，规则与文案逐字沿用任务表。
## 与 mission 成对持久化；组合不存在时由 Scenarios.lookup 回落，不在这里报错。
var op := 0

func op_name() -> String:
    return String(Scenarios.lookup(mission, op).get("op_name", "清剿"))


## 行动名＝「图 · 玩法」那一行的名字（回落后的真名，HUD 与结算屏都用它）
func scenario_name() -> String:
    return String(Scenarios.lookup(mission, op).get("name", ""))


## 装备面板那个「行动」按钮：沿着行动表平铺列表走一格，图和玩法一起定
func cycle_scenario() -> void:
    var cur := Scenarios.menu_index(mission, op)
    var nxt: Dictionary = Scenarios.menu_at((cur + 1) % Scenarios.menu_count())
    mission = clampi(int(nxt["mission"]), 0, Missions.count() - 1)
    op = int(nxt["op"])
    save_settings()

func variant_count() -> int:
    ## 停电档只有别墅有；其余图按时段三档循环与显示（越界值在显示层被夹回）
    return 4 if Missions.map_key(clampi(mission, 0, Missions.count() - 1)) == "villa" else 3

func variant_name() -> String:
    return VARIANT_NAMES[clampi(level_variant, 0, variant_count() - 1)]

func cycle_variant() -> void:
    level_variant = (clampi(level_variant, 0, variant_count() - 1) + 1) % variant_count()
    save_settings()


func diff_cfg() -> Dictionary:
    return DIFF_PLAN[clampi(difficulty, 0, DIFF_PLAN.size() - 1)]


func diff_name() -> String:
    return DIFF_NAMES[clampi(difficulty, 0, DIFF_NAMES.size() - 1)]


func cycle_difficulty() -> void:
    difficulty = (clampi(difficulty, 0, DIFF_PLAN.size() - 1) + 1) % DIFF_PLAN.size()
    save_settings()


## 旧三档（宽松/标准/硬核）→ 新三档（标准/硬核/噩梦）的一次性映射。
## 纯函数：读档迁移与回归共用，宽松玩家并进标准（往上跳一档，因为宽松没了）。
static func difficulty_migrated(old: int) -> int:
    return clampi(old - 1, 0, 2)


# ==== 敌人战术层（掩体／蹲下／探头／小队协同）====
# 制作人 2026-10-09 拍：**默认「关」＝逐字等于接这套系统之前的行为**。
# 他 06 起两轮实机验过的手感就是那一版，"加一档聪明"不等于顺手把已验的那版重调一遍
# （与时段变体 0 号逐字等于旧氛围表、标准难度档 scaled_kind 逐字等价，是同一条纪律）。
# 走运行时热键 F5 而不是装备面板第 6 个按钮，两个理由：那个面板已经排了 5 个循环按钮
# 加说明文字（V3.6 就为腾位置把文字挪到 y≈306 过一次），更重要的是热键能在**同一局里前后对照**，
# 判"变聪明是不是变烦人"只要按一次键，不用重开一局。
# 它是**行为**不是数值倍率，所以不进 DIFF_PLAN，也不碰 scaled_kind —— 标准档的逐字契约不受影响。
const TACTICS_NAMES := ["关", "标准（掩体／蹲／探头）", "全开（+小队协同）"]
const TACTICS_COVER := 1          # ≥ 这一档才有掩体／蹲／探头
const TACTICS_SQUAD := 2          # 这一档再加角色轮换与掩护开火

## 出厂默认「全开」（2026-10 重构）：掩体/蹲/探头/小队协同这层早就做完并有回归，
## 却一直默认关着，玩家实际玩到的是只会横移和直冲的老 AI。F5 仍可在局内切回「关」对照。
## 存档键换成 enemy_tactics_v2：老存档里那个 0 多半只是"保存设置时顺手写下的旧默认值"。
var enemy_tactics := TACTICS_SQUAD

## 纯表现设置；0关闭、1少量、2标准。关闭清除已有血迹，不影响伤害与评分。
const BLOOD_NAMES := ["关闭", "少量", "标准"]
var blood_level := 2

func cycle_blood() -> void:
    blood_level = (clampi(blood_level, 0, 2) + 1) % 3
    Effects.set_blood_level(blood_level)
    save_settings()



func tactics_name() -> String:
    return TACTICS_NAMES[tactics_level(enemy_tactics)]


## 越界编号夹回表尾 —— 与 difficulty / level_variant / mission / op 同一约定
func tactics_level(v: int) -> int:
    return clampi(v, 0, TACTICS_NAMES.size() - 1)


func cycle_tactics() -> void:
    enemy_tactics = (tactics_level(enemy_tactics) + 1) % TACTICS_NAMES.size()
    save_settings()


## 纯函数版，给回归与敌人侧共用：不许在这里读 GameState 的实例字段
static func tactics_level_of(v: int) -> int:
    return clampi(v, 0, 2)


## 把某一类型的参数表按难度缩放，返回新表（不改 const 那张原表）。
## 纯函数：回归测试可以直接问「标准档是不是逐字等于原表」，不必重开一局。
static func scaled_kind(cfg: Dictionary, diff: Dictionary) -> Dictionary:
    var out: Dictionary = cfg.duplicate(true)
    out["hp"] = float(cfg["hp"]) * float(diff["hp"])
    out["spread_base"] = float(cfg["spread_base"]) * float(diff["spread"])
    var dm: Array = cfg["dmg"]
    out["dmg"] = [float(dm[0]) * float(diff["dmg"]), float(dm[1]) * float(diff["dmg"])]
    var ps: Array = cfg["pause"]
    out["pause"] = [float(ps[0]) * float(diff["rate"]), float(ps[1]) * float(diff["rate"])]
    return out

# ---- 本地排行榜（普通模式 TOP5）----
var records: Array = []          # [{rank,time,acc,kills,date}]

# ---- 生涯存档：打出来的解锁与统计（跟着 user:// 走，重开游戏还在）----
# ach = 成就目录的达成档案 {id: 首次达成日期}，由 achievements.gd 读写；
# badges 是并进目录之前的旧字段（按中文名计数），只当迁移来源用，见 Achievements.migrate_legacy()。
var career := {"runs": 0, "wins": 0, "best": "F", "badges": {}, "unlocked": {}, "ach": {}}

## 装备不再白送：抑制器要用「搜干净屋子」换，三倍镜要用「漂亮收工」换。
## 需要 Callable，所以是 static var 而不是 const（const 里放 lambda 过不了编译）。
static var UNLOCKS := [
    {"id": "suppressor", "name": "抑制器", "need": "一局里收齐全部三件物证",
        "has": func(r: Dictionary) -> bool:
            var tot := int(r.get("evidence_total", 0))
            return tot > 0 and int(r.get("evidence_taken", 0)) >= tot},
    {"id": "scope", "name": "三倍镜", "need": "A 级以上收工，且屋里的人质一个没死",
        "has": func(r: Dictionary) -> bool:
            return bool(r.get("won", false)) and ["S", "A"].has(str(r.get("rank", "F"))) \
                and int(r.get("hostage_killed", 0)) == 0},
]

# ---- 键位重绑定 {action_name: keycode_int} ----
var keybinds := {}

# ---- 触发方式：false=长按生效，true=按一下切换（默认按一下切换，手不累）----
var crouch_toggle := true
var lean_toggle := true

signal slowmo_done

var _slowmo_lock := false


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    var fixed := _seed_from_cmdline()
    pending_seed = fixed if fixed != 0 else randi()
    var forced := _mission_from_cmdline()
    if forced >= 0:
        mission = forced
    _register_input()
    _load_settings()
    # --mission/--variant 要压过存档：_load_settings 会覆盖前面的赋值，所以放在它后面再来一次
    if forced >= 0:
        mission = forced
    var forced_variant := _variant_from_cmdline()
    if forced_variant >= 0:
        level_variant = forced_variant


## --seed=N：固定本局布点种子。给性能 A/B 与复现跑法用（同一种子=同一布点，
## 对比帧率时消掉「战斗状态不同导致负载不同」的噪声）；不带参数一行不受影响。
## --mission=N：任务表下标（0=别墅…），压过存档里的选择 —— 跑哪张图也要能钉死，
## 否则 A/B 会撞上「存档里选了商场」这种图都换了的事故（2026-10-24 实测撞过）。
func _seed_from_cmdline() -> int:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--seed="):
            return int(arg.trim_prefix("--seed="))
    return 0


func _mission_from_cmdline() -> int:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--mission="):
            return int(arg.trim_prefix("--mission="))
    return -1


## --variant=N：时段变体（0 夜间/1 白天/2 雨夜），同样用于钉死 A/B 条件。
func _variant_from_cmdline() -> int:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--variant="):
            return int(arg.trim_prefix("--variant="))
    return -1


# ============================================================
#  输入注册（全部用物理键码，避免 project.godot 序列化的版本差异）
# ============================================================

func _register_input() -> void:
    #            动作名              键位列表                        鼠标键
    _action("move_forward", [KEY_W])
    _action("move_back", [KEY_S])
    _action("move_left", [KEY_A])
    _action("move_right", [KEY_D])
    _action("jump", [KEY_SPACE])
    _action("sprint", [KEY_SHIFT])
    _action("crouch", [KEY_C])
    _action("lean_left", [KEY_Q])
    _action("lean_right", [KEY_E])
    _action("interact", [KEY_F])
    _action("reload", [KEY_R])
    _action("flashlight", [KEY_T])
    _action("night_vision", [KEY_I])
    _action("throw_flash", [KEY_G])
    _action("throw_frag", [KEY_B])
    _action("weapon_1", [KEY_1])
    _action("weapon_2", [KEY_2])
    _action("weapon_3", [KEY_3])
    _action("weapon_next", [], MOUSE_BUTTON_WHEEL_DOWN)
    _action("weapon_prev", [], MOUSE_BUTTON_WHEEL_UP)
    _action("fire", [], MOUSE_BUTTON_LEFT)
    _action("aim", [], MOUSE_BUTTON_RIGHT)
    _action("melee", [KEY_V])
    _action("shout", [KEY_X])
    _action("restart", [KEY_R])
    _action("squad_follow", [KEY_F1])
    _action("squad_hold", [KEY_F2])
    _action("squad_breach", [KEY_Z])
    _action("squad_flash", [KEY_U])
    _action("squad_frag", [KEY_N])


func _action(action_name: String, keys: Array = [], mouse_btn: int = -1) -> void:
    if InputMap.has_action(action_name):
        return
    InputMap.add_action(action_name)
    for k in keys:
        var ev := InputEventKey.new()
        ev.physical_keycode = k
        InputMap.action_add_event(action_name, ev)
    if mouse_btn >= 0:
        var m := InputEventMouseButton.new()
        m.button_index = mouse_btn
        InputMap.action_add_event(action_name, m)


# ============================================================
#  键位重绑定
# ============================================================

## 应用存档中的自定义键位（_register_input 之后调用）
func _apply_keybinds() -> void:
    for action_name in keybinds:
        if InputMap.has_action(action_name):
            rebind(action_name, keybinds[action_name], false)


## 重绑定动作的主键。save=true 时写入存档。
func rebind(action_name: String, keycode: int, save: bool = true) -> void:
    if not InputMap.has_action(action_name):
        return
    # 移除所有键盘事件（保留鼠标事件）
    for ev in InputMap.action_get_events(action_name):
        if ev is InputEventKey:
            InputMap.action_erase_event(action_name, ev)
    var ev := InputEventKey.new()
    ev.physical_keycode = keycode
    InputMap.action_add_event(action_name, ev)
    keybinds[action_name] = keycode
    if save:
        save_settings()


## 恢复某动作默认键（清掉存档记录）
func reset_bind(action_name: String) -> void:
    keybinds.erase(action_name)
    save_settings()


# ============================================================
#  慢动作（最后一杀 / 玩家死亡演出）
#  Timer 挂在 autoload（永生节点），ignore_time_scale 保证精确恢复
# ============================================================

func do_slowmo(scale: float, dur: float) -> void:
    if _slowmo_lock:
        return
    _slowmo_lock = true
    Engine.time_scale = scale
    var t := Timer.new()
    t.one_shot = true
    t.wait_time = dur
    t.ignore_time_scale = true
    add_child(t)
    t.timeout.connect(func() -> void:
        Engine.time_scale = 1.0
        _slowmo_lock = false
        slowmo_done.emit()
        t.queue_free()
    )
    t.start()


# ============================================================
#  每日种子 / 模式
# ============================================================

func today_int() -> int:
    var d := Time.get_date_string_from_system()  # "2026-10-01"
    var s := d.replace("-", "")
    return int(s)


func today_str() -> String:
    return Time.get_date_string_from_system()


## 开局时间决定挑战归属，跨午夜重试或结算沿用开局日期。
func daily_key() -> String:
    if not daily_mode:
        return ""
    var stamp := str(daily_seed)
    if stamp.length() != 8:
        return today_str()
    return "%s-%s-%s" % [stamp.left(4), stamp.substr(4, 2), stamp.right(2)]


func select_daily(enabled: bool) -> void:
    daily_mode = enabled
    daily_seed = today_int() if enabled else 0
    if enabled:
        pending_seed = daily_seed


func start_daily() -> void:
    select_daily(true)
    auto_start = true
    get_tree().reload_current_scene()


func start_normal() -> void:
    select_daily(false)
    pending_seed = randi()


func restart() -> void:
    # 每日挑战重开保持同种子；普通模式换新随机布点
    if not daily_mode:
        pending_seed = randi()
    auto_start = true
    get_tree().reload_current_scene()


# ============================================================
#  设置持久化
# ============================================================

func _load_settings() -> void:
    var old_mute := master_muted
    master_muted = false
    var cfg := ConfigFile.new()
    if cfg.load(SETTINGS_PATH) == OK:
        sensitivity = cfg.get_value("input", "sensitivity", sensitivity)
        var stored_mute: Variant = cfg.get_value("audio", "master_muted", false)
        master_muted = stored_mute if stored_mute is bool else false
        volume_db = cfg.get_value("audio", "volume_db", volume_db)
        voice_volume_db = cfg.get_value("audio", "voice_volume_db", voice_volume_db)
        ambience_volume_db = cfg.get_value("audio", "ambience_volume_db", ambience_volume_db)
        fov = cfg.get_value("video", "fov", fov)
        walk_camera_bob = int(cfg.get_value("video", "walk_camera_bob", 2))
        menu_background_motion = bool(cfg.get_value("video", "menu_background_motion", true))
        ui_reduced_motion = bool(cfg.get_value("video", "ui_reduced_motion", false))
        steady_fixture_lights = bool(cfg.get_value("video", "steady_fixture_lights", false))
        fps_feel = clampi(int(cfg.get_value("video", "fps_feel", fps_feel)), 0, 2)
        hurt_fx = clampi(int(cfg.get_value("video", "hurt_fx", hurt_fx)), 0, 2)
        fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
        nvg_strength = _finite_setting(cfg.get_value("video", "nvg_strength", nvg_strength), 0.6, 1.4, 1.0)
        nvg_noise = _finite_setting(cfg.get_value("video", "nvg_noise", nvg_noise), 0.0, 1.0, 0.35)
        blood_level = clampi(int(cfg.get_value("video", "blood_level", blood_level)), 0, 2)
        best_scores = cfg.get_value("progress", "best_scores", {})
        records = cfg.get_value("progress", "records", [])
        # career 必须在任何 is_unlocked() 清洗之前就位：它是解锁判定的数据源。
        # 原先它排在函数尾部（旧全局字段的复查在它之后、没事），而 D3 每枪配件
        # 的清洗在 loadout 段就调 is_unlocked —— 冷启动时 career 还是默认空档，
        # 已解锁玩家的 per-gun 抑制器/倍镜会被静默清掉（2026-11-03 F1 修复）。
        career = cfg.get_value("progress", "career", career)
        keybinds = cfg.get_value("input", "keybinds", {})
        crouch_toggle = cfg.get_value("input", "crouch_toggle", crouch_toggle)
        lean_toggle = cfg.get_value("input", "lean_toggle", lean_toggle)
        suppressor = cfg.get_value("loadout", "suppressor", suppressor)
        optic = int(cfg.get_value("loadout", "optic", optic))
        # D3 每枪配件：形状摆正 + 解锁收回（与上面两行旧字段同一口径）。
        # 没有这个键 = 老存档 = 全部回落旧全局字段，行为逐位一致。
        var att_saved: Variant = cfg.get_value("loadout", "gun_attachments", {})
        if att_saved is Dictionary:
            var att_clean: Dictionary = {}
            for k: Variant in att_saved:
                var row: Dictionary = att_saved[k] if att_saved[k] is Dictionary else {}
                var sid := String(k)
                var s := bool(row.get("suppressor", false))
                if s and not is_unlocked("suppressor"):
                    s = false
                var o := int(row.get("optic", _default_optic(sid)))
                if sid == "mp5":
                    o = WeaponData.OPTIC_IRON
                elif o == WeaponData.OPTIC_IRON and sid != "ak":
                    o = WeaponData.OPTIC_DOT
                if o not in [WeaponData.OPTIC_DOT, WeaponData.OPTIC_IRON] and not is_unlocked("scope"):
                    o = WeaponData.OPTIC_DOT
                att_clean[sid] = {"suppressor": s, "optic": o, "flashlight": bool(row.get("flashlight", false))}
            gun_attachments = att_clean
        # 难度对调（2026-10-25）：删「宽松」重排为 标准/硬核/噩梦。老存档没有 diff_v2 标记，
        # 读到旧账就各降一档（宽松 0→标准 0、标准 1→0、硬核 2→硬核 1），并写版本号防重复迁移
        # —— 迁移是纯函数 difficulty_migrated()，回归直接喂旧值问新值。
        var diff_ver := int(cfg.get_value("mission", "diff_v2", 0))
        var d_raw := int(cfg.get_value("mission", "difficulty", difficulty))
        if diff_ver < 1:
            d_raw = difficulty_migrated(d_raw)
            cfg.set_value("mission", "difficulty", d_raw)
            cfg.set_value("mission", "diff_v2", 1)
        difficulty = clampi(d_raw, 0, DIFF_PLAN.size() - 1)
        level_variant = clampi(int(cfg.get_value("mission", "level_variant", level_variant)), 0, VARIANT_NAMES.size() - 1)
        # missions 对调（2026-10-13）：商场 2↔旅舍 3 换位。老存档没有 id_version 标记，
        # 读到旧账就把 2/3 互换（0/1 不受影响），并写入新版本号防止重复迁移。
        # 连带三处按 mission id 记的旧账：records[].mission、career.s_missions 的键。
        var id_ver := int(cfg.get_value("mission", "id_version", 0))
        var mid := int(cfg.get_value("mission", "id", mission))
        if id_ver < 1:
            if mid == 2:
                mid = 3
            elif mid == 3:
                mid = 2
            var recs: Array = cfg.get_value("progress", "records", [])
            var swapped := false
            for r in recs:
                if r is Dictionary and r.has("mission"):
                    var rm := int(r["mission"])
                    if rm == 2 or rm == 3:
                        r["mission"] = 5 - rm
                        swapped = true
            if swapped:
                cfg.set_value("progress", "records", recs)
            var career_saved: Dictionary = cfg.get_value("progress", "career", {})
            var sm: Dictionary = career_saved.get("s_missions", {})
            if sm.has(2) or sm.has(3):
                var sm2: Dictionary = {}
                for k in sm:
                    var ki := int(k)
                    sm2[5 - ki if (ki == 2 or ki == 3) else ki] = sm[k]
                career_saved["s_missions"] = sm2
                cfg.set_value("progress", "career", career_saved)
            cfg.set_value("mission", "id_version", 1)
        mission = clampi(mid, 0, Missions.count() - 1)
        defense_adaptation = bool(cfg.get_value("mission", "defense_adaptation", defense_adaptation))
        # 玩法越界夹回表尾（与难度/时段/图同一约定）；读到的组合在这张图上没排上，
        # 由 lookup 回落成该图的清剿 —— 不在这里报错，也不让存档把游戏搞崩
        op = clampi(int(cfg.get_value("mission", "op", op)), 0, Objectives.count() - 1)
        enemy_tactics = tactics_level_of(int(cfg.get_value("mission", "enemy_tactics_v2", enemy_tactics)))
        # 三个槽各带哪把枪：先把**形状**摆正（改过的存档可能只有两项、写了没登记的号），
        # 而"这把到底给不给用"由 `gun_id()` 在读的时候管——只有它看得见解锁状态。
        var guns_saved: Array = cfg.get_value("loadout", "guns", [])
        if guns_saved.size() == WeaponData.SLOT_COUNT:
            loadout_guns = [String(guns_saved[0]), String(guns_saved[1]), String(guns_saved[2])]
        if int(cfg.get_value("loadout", "id_version", 0)) < 1:
            for slot in loadout_guns.size():
                if loadout_guns[slot] == "ar15":
                    loadout_guns[slot] = "ak"
                elif loadout_guns[slot] == "ar_longrail":
                    loadout_guns[slot] = "ar15"
            var migrated_attachments: Dictionary = {}
            for old_id in gun_attachments:
                var new_id := String(old_id)
                if new_id == "ar15":
                    new_id = "ak"
                elif new_id == "ar_longrail":
                    new_id = "ar15"
                migrated_attachments[new_id] = gun_attachments[old_id]
            gun_attachments = migrated_attachments
            cfg.set_value("loadout", "id_version", 1)
        # career 已在函数前段载入（见彼处注：is_unlocked 的数据源必须先行就位）。
        # 存档是手改得了的（user://settings.cfg 就是个明文文件）：
        # 没解锁的配件一律收回，否则"打出来"这条规则形同虚设
        if suppressor and not is_unlocked("suppressor"):
            suppressor = false
        if optic != WeaponData.OPTIC_DOT and not is_unlocked("scope"):
            optic = WeaponData.OPTIC_DOT
    _apply_volume()
    if old_mute != master_muted:
        master_mute_changed.emit(master_muted)
    _apply_keybinds()


func toggle_ui_motion() -> void:
    ui_reduced_motion = not ui_reduced_motion
    save_settings()


func toggle_menu_background_motion() -> void:
    menu_background_motion = not menu_background_motion
    save_settings()


func cycle_walk_camera_bob() -> void:
    walk_camera_bob = (walk_camera_bob + 1) % WALK_BOB_NAMES.size()
    save_settings()


func cycle_fps_feel() -> void:
    fps_feel = (fps_feel + 1) % 3
    save_settings()


func cycle_hurt_fx() -> void:
    hurt_fx = (hurt_fx + 1) % 3
    save_settings()


func save_settings() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("input", "sensitivity", sensitivity)
    cfg.set_value("input", "keybinds", keybinds)
    cfg.set_value("input", "crouch_toggle", crouch_toggle)
    cfg.set_value("input", "lean_toggle", lean_toggle)
    cfg.set_value("audio", "master_muted", master_muted)
    cfg.set_value("audio", "volume_db", volume_db)
    cfg.set_value("audio", "voice_volume_db", voice_volume_db)
    cfg.set_value("audio", "ambience_volume_db", ambience_volume_db)
    cfg.set_value("video", "fov", fov)
    cfg.set_value("video", "walk_camera_bob", walk_camera_bob)
    cfg.set_value("video", "menu_background_motion", menu_background_motion)
    cfg.set_value("video", "ui_reduced_motion", ui_reduced_motion)
    cfg.set_value("video", "steady_fixture_lights", steady_fixture_lights)
    cfg.set_value("video", "fps_feel", clampi(fps_feel, 0, 2))
    cfg.set_value("video", "hurt_fx", clampi(hurt_fx, 0, 2))
    cfg.set_value("video", "nvg_strength", _finite_setting(nvg_strength, 0.6, 1.4, 1.0))
    cfg.set_value("video", "nvg_noise", _finite_setting(nvg_noise, 0.0, 1.0, 0.35))
    cfg.set_value("video", "fullscreen", fullscreen)
    cfg.set_value("video", "blood_level", clampi(blood_level, 0, 2))
    cfg.set_value("loadout", "suppressor", suppressor)
    cfg.set_value("loadout", "optic", optic)
    cfg.set_value("loadout", "gun_attachments", gun_attachments)
    cfg.set_value("loadout", "guns", loadout_guns)
    cfg.set_value("loadout", "id_version", 1)
    cfg.set_value("mission", "difficulty", difficulty)
    cfg.set_value("mission", "diff_v2", 1)
    cfg.set_value("mission", "level_variant", level_variant)
    cfg.set_value("mission", "id", mission)
    cfg.set_value("mission", "id_version", 1)
    cfg.set_value("mission", "op", op)
    cfg.set_value("mission", "defense_adaptation", defense_adaptation)
    cfg.set_value("mission", "enemy_tactics_v2", enemy_tactics)
    cfg.set_value("progress", "best_scores", best_scores)
    cfg.set_value("progress", "records", records)
    cfg.set_value("progress", "career", career)
    cfg.save(SETTINGS_PATH)
    _apply_volume()


## Master mute is an output gate, not a gain preset. Preserve all saved keys
## when this stand-alone switch is the only thing the person changed.
func set_master_muted(value: bool) -> Error:
    if master_muted == value:
        return OK
    master_muted = value
    _apply_volume()
    master_mute_changed.emit(value)
    var cfg := ConfigFile.new()
    var status := cfg.load(SETTINGS_PATH)
    if status != OK and status != ERR_FILE_NOT_FOUND:
        return status
    cfg.set_value("audio", "master_muted", value)
    return cfg.save(SETTINGS_PATH)


func _apply_volume() -> void:
    var idx := AudioServer.get_bus_index("Master")
    if idx >= 0:
        AudioServer.set_bus_volume_db(idx, volume_db)
        AudioServer.set_bus_mute(idx, master_muted)
    # 分轨（P4-5 F2）：总线由 AudioManager 建（autoload 顺序在后时可能还没建），缺了就跳过
    var vidx := AudioServer.get_bus_index("Voice")
    if vidx >= 0:
        AudioServer.set_bus_volume_db(vidx, voice_volume_db)
    var aidx := AudioServer.get_bus_index("Ambience")
    if aidx >= 0:
        AudioServer.set_bus_volume_db(aidx, ambience_volume_db)


func record_rank(rank: String) -> void:
    if not daily_mode or not _rank_order.has(rank):
        return
    var key := daily_key()
    var best := str(best_scores.get(key, ""))
    if int(_rank_order[rank]) <= int(_rank_order.get(best, -1)):
        return
    best_scores[key] = rank
    save_settings()


# ============================================================
#  生涯存档：装备解锁与统计
# ============================================================

## 结算时调用：把这一局记进生涯档案，返回本局「新」解锁的装备名（没解锁就是空）。
## 同一件装备不会重复报解锁 —— 靠 unlocked 里有没有这个 id 判断。
func apply_career(result: Dictionary) -> Array[String]:
    career["runs"] = int(career.get("runs", 0)) + 1
    if bool(result.get("won", false)):
        career["wins"] = int(career.get("wins", 0)) + 1
    var seen: Dictionary = career.get("badges", {})
    for b in result.get("badges", []):
        seen[str(b)] = int(seen.get(str(b), 0)) + 1
    career["badges"] = seen
    var rank_now := str(result.get("rank", "F"))
    if int(_rank_order.get(rank_now, 0)) > int(_rank_order.get(str(career.get("best", "F")), 0)):
        career["best"] = rank_now
    # Bot 学习 P1：逐局滚动账（最近 20 局）——本仓库唯一的逐局数据源，
    # 技能估计（本函数下方）与导演压力输入（adaptive_director.pressure_input）
    # 都只读它。旧档没有这个字段时从空账起攒。北仓重置局走试运行口径
    # 不进 apply_career（development_run 门），滚动账只记主线图，与生涯账
    # 本来的口径一致。
    var recent: Array = career.get("recent_results", []) if career.get("recent_results", []) is Array else []
    recent.append({"won": bool(result.get("won", false)), "time": float(result.get("time", 0.0)),
        "par_s": float(result.get("par_s", 0.0)), "mission": int(result.get("mission", -1)), "rank": rank_now})
    while recent.size() > 20:
        recent.pop_front()
    career["recent_results"] = recent
    # 技能分（设计 5.4）：公式与数据源实况在 adaptive_director.skill_estimate。
    career["skill"] = int(Adaptive.skill_estimate(career).get("score", 0))
    var unlocked: Dictionary = career.get("unlocked", {})
    var fresh: Array[String] = []
    for u in UNLOCKS:
        if (u["has"] as Callable).call(result):
            var id := str(u["id"])
            if not unlocked.has(id):
                unlocked[id] = true
                fresh.append(str(u["name"]))
    career["unlocked"] = unlocked
    save_settings()
    return fresh


func is_unlocked(id: String) -> bool:
    return (career.get("unlocked", {}) as Dictionary).has(id)


## 没解锁时该在菜单上写"怎么才给"
func unlock_hint(id: String) -> String:
    for u in UNLOCKS:
        if str(u["id"]) == id:
            return str(u["need"])
    return ""


func unlock_total() -> int:
    return UNLOCKS.size()


func unlock_count() -> int:
    var count := 0
    var unlocked: Dictionary = career.get("unlocked", {})
    for entry in UNLOCKS:
        if unlocked.has(str(entry["id"])):
            count += 1
    return count


func career_text() -> String:
    # 「徽章 N 种」改口成「成就 x/y」：并进目录之后"种"这个单位没意义了（同一块牌不会因为
    # 多打一局再多一种）。分母 ach_of 由 achievements.gd 每次结算时写进档案 ——
    # 这里不能去 preload 它：game_state ←→ achievements 互相引用会成编译环。
    var ach: Dictionary = career.get("ach", {})
    var of := int(career.get("ach_of", 0))
    var ach_txt := ("成就 %d/%d" % [ach.size(), of]) if of > 0 else ("成就 %d 项" % ach.size())
    return "出动 %d 次　全胜 %d 次　最高评级 %s　%s　装备解锁 %d/%d" % [
        int(career.get("runs", 0)), int(career.get("wins", 0)), str(career.get("best", "F")),
        ach_txt, unlock_count(), unlock_total()]


# ============================================================
#  本地排行榜（普通模式 TOP5）
# ============================================================

static var _rank_order := {"S": 4, "A": 3, "B": 2, "C": 1, "F": 0}


## 录入一局成绩，返回名次（1-based）；未进 TOP5 返回 -1。
func add_record(result: Dictionary) -> int:
    if result.get("daily", false):
        return -1
    var entry := {
        "rank": result.get("rank", "F"),
        "won": result.get("won", false),
        "time": result.get("time", 9999.0),
        "acc": result.get("accuracy", 0.0),
        "kills": result.get("kills", 0),
        "date": today_str(),
    }
    records.append(entry)
    records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
        var ra: int = _rank_order.get(a.get("rank", "F"), 0)
        var rb: int = _rank_order.get(b.get("rank", "F"), 0)
        if ra != rb:
            return ra > rb
        var ta: float = a.get("time", 9999.0)
        var tb: float = b.get("time", 9999.0)
        if not is_equal_approx(ta, tb):
            return ta < tb
        return a.get("acc", 0.0) > b.get("acc", 0.0)
    )
    if records.size() > 5:
        records.resize(5)
    save_settings()
    var place := records.find(entry)
    return place + 1 if place >= 0 else -1


## 排行榜文本（前 n 条）
func records_text(n: int = 5) -> String:
    if records.is_empty():
        return ""
    var lines: Array[String] = []
    for i in mini(n, records.size()):
        var r: Dictionary = records[i]
        lines.append("第%d名  %s   %s   命中%.0f%%   %d杀   %s" % [
            i + 1, r.get("rank", "?"), GameManager.fmt_time(r.get("time", 0.0)),
            r.get("acc", 0.0) * 100.0, r.get("kills", 0), r.get("date", ""),
        ])
    return "\n".join(lines)


func _finite_setting(value: Variant, low: float, high: float, fallback: float) -> float:
    if not (value is float or value is int) or not is_finite(float(value)):
        return fallback
    return clampf(float(value), low, high)


func bound_key_text(action: String) -> String:
    for event in InputMap.action_get_events(action):
        if event is InputEventKey:
            return OS.get_keycode_string(event.physical_keycode)
    return "—"
