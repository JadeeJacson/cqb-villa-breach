extends Node
## 成就目录：一张表 = 一条成就，判据是**纯函数** —— 喂一份结算字典就能问"这局该给哪几块牌"。
##
## 为什么判据不长在结算流程里：原先 8 枚徽章写在 `GameManager.badges()` 里，
## 结果整轮回归只有「铁证如山」被证明拿得到，其余 7 枚一条断言都没有 ——
## 判据跟流程绑死就没法单独问它。现在测试直接构造结算字典，正向与反证都能问。
##
## 四条不动的纪律：
## 1. 成就**不进** `rank()` 的分数线、**不进** `GameState.UNLOCKS` 的装备门槛（荣誉是荣誉，平衡是平衡）；
## 2. 难度/时段不设解锁门槛（那是"想多硬"，不是"配不配"）；
## 3. 判据只读结算字典与生涯档案，绝不回头摸关卡节点（摸得着就等于以后改关卡要连坐）；
## 4. 判据的 lambda 里**不引用本脚本的 static**（静态初始化期解析不到）——
##    需要外部数的（本图 S 线、任务表张数、目录条数）一律由 `project()` 算好塞进字典当参数。
##    写法照 `GameState.UNLOCKS`：每条判据一行写完、收尾括号与该行同行（换行续行会把 lambda 体的缩进判乱）。
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用方一律 preload（与 missions.gd 同约定）。

const Missions = preload("res://scripts/world/missions.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
# Buddy 有 class_name（回归里也直接写 `Buddy.down_events`），走全局类比 preload 少一条依赖边

## 达成范围：run = 看这一局打得怎么样；career = 看累计档案
const SCOPE_RUN := "run"
const SCOPE_CAREER := "career"

## 「闪电战」的用时上限：**系数是倒推出来的，不是拍的**。
## 原先这条写死 150 秒，而 V5.0 起分数线按图查表（别墅 170 / 北仓 120 / 商场 80），
## 于是别墅这条比 S 还难、商场这条比 B 还松 —— 最快的图反而最轻松拿到"快"勋章。
## 150 / 170 = 0.882：按这个系数走，别墅逐字回到制作人验过的那 150 秒（170×0.882=149.9），
## 别的图跟着自己的分数线缩（北仓 105.8 / 商场 70.6）。以后加图不用再回来改这里。
const BLITZ_OF_PAR := 0.882

# ============================================================
#  目录
# ============================================================
#
# 每条：id（存档键，改了会丢收藏）/ name（展示名）/ group（分组）/ scope（见上）
#       dark（耻辱柱，黑底白字）/ need（灰牌上写的"怎么才给"）/ test(r, career) -> bool
# 需要 Callable，所以是 static var 而不是 const（const 里放 lambda 过不了编译）。

static var CATALOG := [
    # ---------------- 行动结果 ----------------
    {
        "id": "clean_sweep", "name": "干净行动", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，且人质一个没死、没处决过举手的人、桌上物证一件不落全收走",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("hostage_killed", 0)) == 0 and int(r.get("executed", 0)) == 0 and int(r.get("roe_violations", 0)) == 0 and int(r.get("evidence_total", 0)) > 0 and int(r.get("evidence_taken", 0)) >= int(r.get("evidence_total", 0))},
    {
        "id": "s_rank", "name": "教科书", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "以 S 级收工（用时、命中率、带活口过半、人质不落一个，四样一起过线）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return str(r.get("rank", "F")) == "S"},
    {
        "id": "no_kill", "name": "不杀之战", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "屋里每一个嫌犯都是戴着手铐被带走的，一个没打死",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("kills", 0)) == 0 and int(r.get("enemy_total", 0)) > 0 and int(r.get("arrests", 0)) >= int(r.get("enemy_total", 0))},
    {
        "id": "ghost", "name": "幽灵", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，一次没挨到，而且整局一发子弹都没打出去",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and float(r.get("damage_taken", 0.0)) <= 0.0 and int(r.get("shots_fired", 0)) == 0},
    {
        "id": "untouched", "name": "无伤通关", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，且整局一次都没被打到",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and float(r.get("damage_taken", 0.0)) <= 0.0},
    {
        "id": "blitz", "name": "闪电战", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "用时压到这张图 S 线的 88%（别墅约 150 秒；图越小、线跟着越紧）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and float(r.get("par_s", 0.0)) > 0.0 and float(r.get("time", 1e9)) < float(r["par_s"]) * BLITZ_OF_PAR},
    {
        "id": "iron_evidence", "name": "铁证如山", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，且这一局桌上的物证全部封进证物袋",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("evidence_total", 0)) > 0 and int(r.get("evidence_taken", 0)) >= int(r.get("evidence_total", 0))},
    {
        "id": "all_rescued", "name": "民不为敌", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，且屋里绑着的人一个不落全送出去",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("hostage_total", 0)) > 0 and int(r.get("hostage_rescued", 0)) >= int(r.get("hostage_total", 0))},
    {
        "id": "solo_run", "name": "单枪匹马", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "不带 AI 队友 VIPER-2，一个人把这间屋子干完",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and not bool(r.get("with_buddy", false))},
    {
        "id": "daily_s", "name": "今日份", "group": "行动", "scope": SCOPE_RUN, "dark": false,
        "need": "在每日挑战（同一天同一个种子）里拿 S",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("daily", false)) and str(r.get("rank", "F")) == "S"},


    # ---------------- 枪法与弹药 ----------------
    {
        "id": "deadeye", "name": "神射手", "group": "枪法", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，命中率 ≥55%，且这一局至少打出 25 发（样本太少不算准）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("shots_fired", 0)) >= 25 and float(r.get("accuracy", 0.0)) >= 0.55},
    {
        "id": "surgical", "name": "外科手术", "group": "枪法", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，命中率 ≥80%（至少 20 发）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("shots_fired", 0)) >= 20 and float(r.get("accuracy", 0.0)) >= 0.80},
    {
        "id": "headhunter", "name": "爆头大师", "group": "枪法", "scope": SCOPE_RUN, "dark": false,
        "need": "一局里打爆 8 个脑袋",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("headshots", 0)) >= 8},
    {
        "id": "low_ammo", "name": "省弹药", "group": "枪法", "scope": SCOPE_RUN, "dark": false,
        "need": "全胜，且整局消耗不超过 20 发",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("shots_fired", 0)) <= 20},
    {
        "id": "no_shots", "name": "一枪未开", "group": "枪法", "scope": SCOPE_RUN, "dark": false,
        "need": "一发子弹都没打出去，屋里的人却全被收拾了（枪托、手雷，或者铐走）",
        # 这一条的前身是徽章「拳拳到肉」，判据一模一样（shots_fired==0 且 kills>0），
        # 但那个名字在撒谎：扔破片雷清全场同样满足它。这里把名字改成判据的字面意思。
        # 真·近战那条（近战击杀 ≥1 且零开火）等 player.gd 的近战击杀计数落地再开。
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("shots_fired", 0)) == 0 and int(r.get("kills", 0)) > 0},


    # ---------------- 这一局是怎么选的（时段 / 难度）----------------
    {
        "id": "day_walker", "name": "大白天办案", "group": "条件", "scope": SCOPE_RUN, "dark": false,
        "need": "把时段调到「白天」（敌人视野 ×1.25，更容易被看见）并全胜",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("variant", 0)) == 1},
    {
        "id": "rain_storm", "name": "雨夜收工", "group": "条件", "scope": SCOPE_RUN, "dark": false,
        "need": "时段「雨夜」（视野 ×0.80、听觉半径 ×0.80）且 A 级以上收工",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("variant", 0)) == 2 and ["S", "A"].has(str(r.get("rank", "F")))},
    {
        "id": "hard_mode", "name": "硬核清房", "group": "条件", "scope": SCOPE_RUN, "dark": false,
        "need": "难度「硬核」下全胜（14 人，敌方血量 ×1.25、伤害 ×1.35）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("difficulty", 1)) == 2},


    # ---------------- 队友与意外（吃现成静态计数，不改任何 AI）----------------
    {
        "id": "paramedic", "name": "救死扶伤", "group": "队友", "scope": SCOPE_RUN, "dark": false,
        "need": "一局里把倒地的 VIPER-2 拉起来 2 次（按住 F 三秒多，而且他还没凉透）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return int(r.get("buddy_revives", 0)) >= 2},
    {
        "id": "mate_down", "name": "别再跟我开火", "group": "队友", "scope": SCOPE_RUN, "dark": false,
        "need": "队友在同一局里倒下 3 次，你仍然把这间屋子干完了",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return bool(r.get("won", false)) and int(r.get("buddy_downs", 0)) >= 3},


    # ---------------- 生涯累计 ----------------
    {
        "id": "handcuffs", "name": "铐不停手", "group": "生涯", "scope": SCOPE_CAREER, "dark": false,
        "need": "生涯累计给 100 名嫌犯戴上手铐",
        "test": func(_r: Dictionary, c: Dictionary) -> bool:
            return int(c.get("arrests_total", 0)) >= 100},
    {
        "id": "veteran_10", "name": "出动十次", "group": "生涯", "scope": SCOPE_CAREER, "dark": false,
        "need": "生涯出动满 10 局（打赢打砸都算出动）",
        "test": func(_r: Dictionary, c: Dictionary) -> bool:
            return int(c.get("runs", 0)) >= 10},
    {
        "id": "veteran_50", "name": "老兵", "group": "生涯", "scope": SCOPE_CAREER, "dark": false,
        "need": "生涯出动满 50 局",
        "test": func(_r: Dictionary, c: Dictionary) -> bool:
            return int(c.get("runs", 0)) >= 50},
    {
        "id": "flawless_season", "name": "全胜赛季", "group": "生涯", "scope": SCOPE_CAREER, "dark": false,
        "need": "连续 5 局全胜（砸一局就重新数）",
        "test": func(_r: Dictionary, c: Dictionary) -> bool:
            return int(c.get("win_streak", 0)) >= 5},
    {
        "id": "trifecta", "name": "三图各拿 S", "group": "生涯", "scope": SCOPE_CAREER, "dark": false,
        "need": "任务表里每一张图都拿过一次 S（按图分账；以后加一张图，这条自动多一格）",
        "test": func(_r: Dictionary, c: Dictionary) -> bool:
            return int(c.get("mission_total", 0)) > 0 and (c.get("s_missions", {}) as Dictionary).size() >= int(c["mission_total"])},
    {
        "id": "collector_half", "name": "收藏家", "group": "生涯", "scope": SCOPE_CAREER, "dark": false,
        "need": "成就目录达成过半",
        "test": func(_r: Dictionary, c: Dictionary) -> bool:
            return int(c.get("ach_total", 0)) > 0 and (c.get("ach", {}) as Dictionary).size() * 2 >= int(c["ach_total"])},


    # ---------------- 耻辱柱（黑底白字：给砸了的局留痕，不参与评级）----------------
    {
        "id": "tribunal", "name": "纪律委员会", "group": "耻辱柱", "scope": SCOPE_RUN, "dark": true,
        "need": "一局里处决 3 个已经举手的人（评级本来就被这一条封到 B）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return int(r.get("executed", 0)) >= 3},
    {
        "id": "collateral", "name": "附带损害", "group": "耻辱柱", "scope": SCOPE_RUN, "dark": true,
        "need": "打伤过人质（这一条不等打赢才算 —— 砸了才算得实）",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return int(r.get("hostage_killed", 0)) >= 1},
    {
        "id": "trigger_discipline", "name": "走火大王", "group": "耻辱柱", "scope": SCOPE_RUN, "dark": true,
        "need": "打出 40 发以上，命中率还不到 10%",
        "test": func(r: Dictionary, _c: Dictionary) -> bool:
            return int(r.get("shots_fired", 0)) >= 40 and float(r.get("accuracy", 1.0)) < 0.10},
]


## 目录里没有、但旧存档里可能有的中文徽章名 → 新 id。
## 旧档案是**按中文名**计数存的（`career["badges"]`），并进目录后不能把玩家的收藏清零，
## 所以开档时照这张表平移。判据改过的那条（闪电战）也照搬 —— 拿到过就是拿到过。
const LEGACY_MAP := {
    "无伤通关": "untouched",
    "不杀之战": "no_kill",
    "拳拳到肉": "no_shots",
    "闪电战": "blitz",
    "神射手": "deadeye",
    "爆头大师": "headhunter",
    "民不为敌": "all_rescued",
    "铁证如山": "iron_evidence",
}


# ============================================================
#  判据：纯函数，不碰节点
# ============================================================

static func entry_of(id: String) -> Dictionary:
    for e in CATALOG:
        if str(e["id"]) == id:
            return e
    return {}


static func name_of(id: String) -> String:
    var e := entry_of(id)
    return str(e["name"]) if not e.is_empty() else id


static func total_count() -> int:
    return CATALOG.size()


## 这份结算 + 这份档案该点亮哪些 id。
static func evaluate(result: Dictionary, career: Dictionary) -> Array[String]:
    var out: Array[String] = []
    for e in CATALOG:
        if bool((e["test"] as Callable).call(result, career)):
            out.append(str(e["id"]))
    return out


## 结算屏「⚡」那一行：本局达成的**单局类**成就名（黑牌走 `dark_names()`）。
## 生涯累计类不在这刷屏里显 —— 它们是几十局攒出来的，每局都弹一次等于每局提醒一次"你还差得远"。
## 砸了的局这行为空（与原徽章一致：`badges()` 以前第一句就是 `if not won: return []`）。
static func per_run_names(result: Dictionary) -> Array[String]:
    var out: Array[String] = []
    if not bool(result.get("won", false)):
        return out
    for e in CATALOG:
        if str(e["scope"]) != SCOPE_RUN or bool(e["dark"]):
            continue
        if bool((e["test"] as Callable).call(result, {})):
            out.append(str(e["name"]))
    return out


## 黑牌单独问：只在砸了的局给，不混进胜利那行 ⚡
static func dark_names(result: Dictionary) -> Array[String]:
    var out: Array[String] = []
    if bool(result.get("won", false)):
        return out
    for e in CATALOG:
        if not bool(e["dark"]):
            continue
        if bool((e["test"] as Callable).call(result, {})):
            out.append(str(e["name"]))
    return out


## 主菜单画廊用：摊成可读的表（不返回 Callable，免得 UI 层碰上函数对象）
static func gallery_lines(career: Dictionary) -> Array[String]:
    var done: Dictionary = career.get("ach", {})
    var lines: Array[String] = []
    var group := ""
    for e in CATALOG:
        if str(e["group"]) != group:
            group = str(e["group"])
            lines.append("")
            lines.append("—— %s ——" % group)
        var got := done.has(str(e["id"]))
        var mark := "■" if got else "□"
        var tail := ("已达成 · %s" % str(done[str(e["id"])])) if got else str(e["need"])
        lines.append("%s %s%s　%s" % [mark, str(e["name"]),
            "〔耻辱柱〕" if bool(e["dark"]) else "", tail])
    return lines


## 称号 = 已达成里最靠后的那条非黑牌（目录是按"要攒多久"排的：越往下越难）
static func title_of(career: Dictionary) -> String:
    var done: Dictionary = career.get("ach", {})
    var best := ""
    for e in CATALOG:
        if bool(e["dark"]) or not done.has(str(e["id"])):
            continue
        best = str(e["name"])
    if best == "":
        return "新人"
    return best


# ============================================================
#  运行时：订阅流程事件、写生涯档案、弹提示
# ============================================================

var _revives_at_start := 0    # Buddy.revives 是跨重开累计的静态数：开局取快照，结算取增量
var _downs_at_start := 0
var _pending: Array[String] = []
var _toast_panel: Panel
var _toast_label: Label
var _toast_t := 0.0


func _ready() -> void:
    migrate_legacy(GameState.career)
    EventBus.run_started.connect(_on_run_started)
    EventBus.run_finished.connect(_on_run_finished)
    _build_toast()


func _on_run_started() -> void:
    _revives_at_start = int(Buddy.revives)
    _downs_at_start = int(Buddy.down_events)
    _pending.clear()


## 把"这一局"叠进档案副本里再判 —— 于是「出动十次」真的在第 10 局点亮，
## 而不是等 `GameState.apply_career()` 加完 runs（它在结算屏里跑，比这里晚一步）变成长期差一局。
## runs / wins 的所有权没改：真档案里那两个字段仍然只由 `apply_career()` 写，这里只算投影。
## 外部数（任务表张数、目录条数）也在这里算好塞进副本，判据的 lambda 才不必回头引用本脚本。
static func project(career: Dictionary, result: Dictionary) -> Dictionary:
    var p: Dictionary = career.duplicate(true)
    p["runs"] = int(p.get("runs", 0)) + 1
    p["win_streak"] = (int(p.get("win_streak", 0)) + 1) if bool(result.get("won", false)) else 0
    p["arrests_total"] = int(p.get("arrests_total", 0)) + int(result.get("arrests", 0))
    var sm: Dictionary = (p.get("s_missions", {}) as Dictionary).duplicate(true)
    if str(result.get("rank", "F")) == "S":
        sm[int(result.get("mission", 0))] = true
    p["s_missions"] = sm
    p["mission_total"] = Missions.count()
    p["ach_total"] = CATALOG.size()
    # ach 也要预支本局点亮的，否则「收藏家」那类"过半"的账会永远晚一局
    var done: Dictionary = (p.get("ach", {}) as Dictionary).duplicate(true)
    for e in CATALOG:
        if bool((e["test"] as Callable).call(result, p)) and not done.has(str(e["id"])):
            done[str(e["id"])] = "本局"
    p["ach"] = done
    return p


func _on_run_finished(result: Dictionary) -> void:
    if bool(result.get("development_run",false)):return
    # 队友账先落地：静态计数是跨局累计的，换算成"这一局几次"塞回结算字典，
    # 判据就还是纯函数 —— 回归测试喂一个数就能验，不需要真把队友打死三回。
    result["buddy_revives"] = maxi(0, int(Buddy.revives) - _revives_at_start)
    result["buddy_downs"] = maxi(0, int(Buddy.down_events) - _downs_at_start)
    result["par_s"] = float(Missions.par(int(result.get("mission", 0)))[0])

    # 回填结算屏那行 ⚡（原 `GameManager.badges()` 的活儿）。这一步要排在前面：
    # main.gd 的 run_finished 处理器接在我们之后，它读的就是这两个键。
    result["badges"] = per_run_names(result)
    result["badges_dark"] = dark_names(result)

    var career: Dictionary = GameState.career
    var proj := project(career, result)
    var got := evaluate(result, proj)

    var done: Dictionary = career.get("ach", {})
    var fresh: Array[String] = []
    var today := GameState.today_str()
    for id in got:
        if not done.has(id):
            done[id] = today
            fresh.append(name_of(str(id)))
    career["ach"] = done
    # 分母一起进档案：career_text() 要写「成就 7/28」，而 game_state.gd 不能反过来引用本脚本（成环）
    career["ach_of"] = total_count()
    GameState.save_settings()

    # 塞回结算字典：results 屏因此完全不需要去够这个 autoload（拿全局名找 autoload
    # 在 headless 全局类表没刷新时是额外风险），它只读字典。
    result["ach_new"] = fresh
    result["ach_total"] = done.size()
    result["ach_of"] = total_count()
    result["ach_title"] = title_of(career)
    for n in fresh:
        _pending.append(n)


## 旧档案里的中文徽章名平移成 career["ach"]（只在存档里还没有 ach 字段时做一次）
static func migrate_legacy(career: Dictionary) -> void:
    if career.has("ach"):
        return
    var out := {}
    var seen: Dictionary = career.get("badges", {})
    for legacy_name in seen:
        var id := String(LEGACY_MAP.get(String(legacy_name), ""))
        if id != "":
            out[id] = "迁移"
    career["ach"] = out


# ============================================================
#  提示层：自己挂一个 CanvasLayer，不向 HUD 要任何东西
# ============================================================
#
# 为什么不复用 hud 的 _add_feed：那条 feed 是给"证据已封存"这类战术信息用的，成就混进去会被一起刷掉；
# 而 hud.gd 此刻正是并行的热点文件（卡车倒计时、新枪的弹药读数都往里加）。
# 层号取 25：后处理 7 / HUD 10 / 主菜单 20 / 结算 30 —— 高于菜单、低于结算屏，不与任何一层同号。

func _build_toast() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 25
    layer.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(layer)

    _toast_panel = Panel.new()
    # 位置：屏幕下方正中（准星与交互提示之间那条空档）。
    # 原来摆在 (716,84) 548×40 —— 与 HUD 的消息栈 (900,50,340,170) 实打实相交，
    # 一块成就牌压在"谁倒地了 / 谁举手了"那几行上，两件事都读不完。
    _toast_panel.position = Vector2(640 - 260, 470)
    _toast_panel.size = Vector2(520, 40)
    _toast_panel.visible = false
    var sb := StyleBoxFlat.new()
    sb.bg_color = Color(0.05, 0.06, 0.09, 0.9)
    sb.border_color = Color(0.72, 0.62, 0.32)
    sb.set_border_width_all(1)
    sb.set_corner_radius_all(3)
    sb.content_margin_left = 12.0
    sb.content_margin_right = 12.0
    _toast_panel.add_theme_stylebox_override("panel", sb)
    layer.add_child(_toast_panel)

    _toast_label = Label.new()
    _toast_label.name = "L:成就提示"
    Ui.ink(_toast_label, Ui.S_BODY, Ui.GOLD, true, 3)
    _toast_label.position = Vector2(0, 9)
    _toast_label.size = Vector2(520, 24)
    _toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _toast_panel.add_child(_toast_label)


func _process(delta: float) -> void:
    if _toast_panel == null or _toast_label == null:
        return
    if _toast_t > 0.0:
        _toast_t -= delta
        if _toast_t <= 0.0:
            _toast_panel.visible = false
        return
    if _pending.is_empty():
        return
    _toast_label.text = "★ 新成就　%s" % _pending.pop_front()
    _toast_panel.visible = true
    _toast_t = 3.2
