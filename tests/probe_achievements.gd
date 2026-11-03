extends Node
## 成就目录的判据探针（与 verify.gd 分开跑，因为 verify.gd 是并行的热点文件）。
##
## 用法（项目根目录 cqb/）：
##   ..\\engines\\godot\\4.7.2\\Godot_v4.7.2-stable_win64_console.exe --headless res://tests/probe_achievements.tscn
## 退出码 = 失败断言数量，0 表示全通过。
##
## 两段：
## ① 纯函数账（开机就跑，不建关卡）：28 条判据逐条喂"刚好达成"与"差一点"两份结算字典，
##    外加目录自洽、生涯投影、旧徽章迁移、只读性、不碰装备解锁。
## ② 可达性账（要真关卡）：别墅里把 12 名嫌犯全部铐走、一发子弹不打 ——
##    证明「不杀之战 / 幽灵 / 一枪未开」不是拿不到的死牌，并当场验结算字典里那六个新字段真的流到了结算屏。
##
## 为什么值得单独写一份：原先 8 枚徽章写在 `GameManager.badges()` 里，整轮回归只有「铁证如山」
## 有断言，其余 7 枚从没被证明拿得到。判据搬成纯函数之后，"该不该给"与"能不能拿到"都能单独问。

const Ach = preload("res://scripts/core/achievements.gd")
const Missions = preload("res://scripts/world/missions.gd")

enum Phase { PURE, BOOT_LIVE, WAIT_LEVEL, ARREST, WAIT_SETTLE, DONE }

var _phase := Phase.PURE
var _phase_t0 := 0    # 当前阶段的墙钟起点（见 _phase_expired）
var _checks := 0
var _errors := 0
var _finished := false
var _result: Dictionary = {}
var _career_backup: Dictionary = {}
var _records_backup: Array = []
var _mission_backup: Array = []
var _unlocked_before: Dictionary = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    EventBus.run_finished.connect(func(r: Dictionary) -> void: _result = r)
    _pure_pass()
    _bootstrap_live.call_deferred()


# ============================================================
#  账本脚手架
# ============================================================

func _ok(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("  OK   ", label)
    else:
        _errors += 1
        print("[FAIL] ", label)


## 一份"标准档 · 别墅 · 夜间 · 打了 40 发 · A 级收工"的结算。所有用例都从它出发改一个数，
## 于是每条断言的差异只有那一个数 —— 反证才当得起"差一点就不该给"。
func _r(over: Dictionary = {}) -> Dictionary:
    var base := {
        "won": true, "reason": "", "time": 200.0,
        "kills": 6, "surrenders": 4, "arrests": 4,
        "shots_fired": 40, "shots_hit": 24, "accuracy": 0.6,
        "damage_taken": 8.0, "headshots": 2, "executed": 0,
        "hostage_total": 2, "hostage_rescued": 2, "hostage_killed": 0,
        "evidence_total": 3, "evidence_taken": 3,
        "rank": "A", "daily": false,
        # 结算里新加的这几项（第 1 波的成果之一）：跨图/跨难度/单人那几条成就的唯一依据
        "mission": 0, "difficulty": 1, "variant": 0, "with_buddy": true, "enemy_total": 12,
        "par_s": 170.0,
        # 由 achievements.gd 在结算时换算好塞进来的队友账
        "buddy_revives": 0, "buddy_downs": 0,
    }
    for k in over:
        base[k] = over[k]
    return base


## 一份空生涯档案（累计数都从 0 起），按需改一格
func _c(over: Dictionary = {}) -> Dictionary:
    var base := {
        "runs": 0, "wins": 0, "best": "F", "ach": {}, "ach_of": 0,
        "arrests_total": 0, "win_streak": 0, "s_missions": {},
        "mission_total": Missions.count(), "ach_total": Ach.total_count(),
    }
    for k in over:
        base[k] = over[k]
    return base


func _has(id: String, r: Dictionary, c: Dictionary = {}) -> bool:
    return Ach.evaluate(r, _c() if c.is_empty() else c).has(id)


# ============================================================
#  ① 纯函数账
# ============================================================

func _pure_pass() -> void:
    print("[PROBE] 成就目录 · 纯函数账")
    _check_catalog_shape()
    _check_run_cases()
    _check_career_cases()
    _check_blitz_per_map()
    _check_display_gating()
    _check_readonly()
    _check_project()
    _check_migration()
    _check_no_side_effects_on_unlocks()


## 目录自洽：少一个字段、id 重了、旧徽章映射不到 —— 都在这里当场暴露，而不是等 UI 崩
func _check_catalog_shape() -> void:
    var seen := {}
    var bad_fields := 0
    var bad_scope := 0
    for e in Ach.CATALOG:
        for f in ["id", "name", "group", "scope", "dark", "need", "test"]:
            if not e.has(f):
                bad_fields += 1
        if str(e["scope"]) != Ach.SCOPE_RUN and str(e["scope"]) != Ach.SCOPE_CAREER:
            bad_scope += 1
        var id := str(e["id"])
        if seen.has(id):
            _ok(false, "id 重复：%s" % id)
        seen[id] = true
        if not (e["test"] is Callable):
            _ok(false, "%s 的判据不是 Callable" % id)
    _ok(bad_fields == 0, "目录里每条七个字段都在（缺 %d 处）" % bad_fields)
    _ok(bad_scope == 0, "scope 只有 run / career 两种（越界 %d 条）" % bad_scope)
    _ok(Ach.total_count() == 42, "目录共 %d 条（第 1 波 29 + 第 2 波 13：bpm/full_mag + 战术六条 + 队友五条）"
        % Ach.total_count())
    # 灰牌要写得出"怎么才给"：一句话都没有等于让玩家去猜
    var thin := 0
    var thin_ids := ""
    for e in Ach.CATALOG:
        if str(e["need"]).length() < 8:
            thin += 1
            thin_ids += str(e["id"]) + " "
    _ok(thin == 0, "每条都写得出达成条件原文（短于 8 字的 %d 条：%s）" % [thin, thin_ids])
    # 分组名不许打错字：画廊是按组插入分隔行的，写错会多出一个孤立分组
    var groups := {}
    for e in Ach.CATALOG:
        groups[str(e["group"])] = true
    _ok(groups.has("行动") and groups.has("耻辱柱") and groups.size() >= 5,
        "分组齐全（%d 组：%s）" % [groups.size(), str(groups.keys())])
    var darks := 0
    for e in Ach.CATALOG:
        if bool(e["dark"]):
            darks += 1
    _ok(darks == 3, "耻辱柱正好 3 条（实际 %d）" % darks)


## 单局类：正向 + 反证，成对出现
func _check_run_cases() -> void:
    # [id, 该点亮的结算, 不该点亮的结算(差一点), 反证要说的话]
    var cases := [
        ["clean_sweep", _r(), _r({"executed": 1}), "处决过一个举手的人就不算干净"],
        ["s_rank", _r({"rank": "S"}), _r({"rank": "A"}), "A 级不是 S"],
        ["no_kill", _r({"kills": 0, "arrests": 12}), _r({"kills": 1, "arrests": 11}), "打死一个就不叫不杀之战"],
        ["ghost", _r({"damage_taken": 0.0, "shots_fired": 0}), _r({"damage_taken": 0.0, "shots_fired": 3}), "开了三枪就不是幽灵"],
        ["untouched", _r({"damage_taken": 0.0}), _r({"damage_taken": 0.5}), "挨到半次也不算无伤"],
        ["blitz", _r({"time": 149.0, "par_s": 170.0}), _r({"time": 151.0, "par_s": 170.0}), "别墅这条仍卡在他验过的 150 秒附近"],
        ["iron_evidence", _r({"evidence_taken": 3, "evidence_total": 3}), _r({"evidence_taken": 2}), "少收一件物证不给"],
        ["all_rescued", _r({"hostage_rescued": 2, "hostage_total": 2}), _r({"hostage_rescued": 1}), "落一个都不算全救出来"],
        ["solo_run", _r({"with_buddy": false}), _r({"with_buddy": true}), "带着队友就不算单枪匹马"],
        ["daily_s", _r({"daily": true, "rank": "S"}), _r({"daily": false, "rank": "S"}), "普通模式的 S 不算今日份"],
        ["deadeye", _r({"accuracy": 0.55, "shots_fired": 25}), _r({"accuracy": 0.55, "shots_fired": 24}), "24 发样本不够"],
        ["surgical", _r({"accuracy": 0.80, "shots_fired": 20}), _r({"accuracy": 0.79, "shots_fired": 30}), "79% 差一点就是差一点"],
        ["headhunter", _r({"headshots": 8}), _r({"headshots": 7}), "7 个脑袋不给爆头大师"],
        ["low_ammo", _r({"shots_fired": 20}), _r({"shots_fired": 21}), "21 发就超预算了"],
        ["no_shots", _r({"shots_fired": 0, "kills": 3}), _r({"shots_fired": 1, "kills": 3}), "开了一枪就不是零子弹"],
        ["day_walker", _r({"variant": 1}), _r({"variant": 0}), "夜间不算大白天办案"],
        ["rain_storm", _r({"variant": 2, "rank": "A"}), _r({"variant": 2, "rank": "B"}), "雨夜 B 级够不上"],
        ["hard_mode", _r({"difficulty": 2}), _r({"difficulty": 1}), "标准档不算硬核清房"],
        ["paramedic", _r({"buddy_revives": 2}), _r({"buddy_revives": 1}), "只拉起一次够不上救死扶伤"],
        ["mate_down", _r({"buddy_downs": 3}), _r({"buddy_downs": 3, "won": false}), "倒了三次还砸了局，不给"],
        ["tribunal", _r({"executed": 3}), _r({"executed": 2}), "处决两个还不够"],
        ["collateral", _r({"hostage_killed": 1, "won": false}), _r({"hostage_killed": 0}), "人质没伤就不该有这块黑牌"],
        ["trigger_discipline", _r({"shots_fired": 40, "accuracy": 0.09}), _r({"shots_fired": 40, "accuracy": 0.10}), "10% 正好在线上，不该算走火大王"],
        # ---- 第 2 波（L1 埋点：门/投掷/手电/近战/反水/断腿）----
        ["bpm", _r({"best_hit_streak": 6}), _r({"best_hit_streak": 5}), "连续命中 5 次还差一枪"],
        ["full_mag", _r({"dry_reloads": 0, "shots_fired": 30}), _r({"dry_reloads": 1, "shots_fired": 30}), "空匣换过一次弹就不给"],
        ["door_kicker", _r({"door_kicks": 3}), _r({"door_kicks": 2}), "踹开两扇还差一扇"],
        ["breacher", _r({"door_breaches": 3}), _r({"door_breaches": 2}), "霰弹破锁两扇不够"],
        ["gap_shot", _r({"gap_throws": 1}), _r({"gap_throws": 0}), "没从门缝塞过就不算缝里塞惊喜"],
        ["pierce", _r({"pierce_hits": 3}), _r({"pierce_hits": 2}), "穿透后命中两次不够"],
        ["dark_hands", _r({"flash_on_frames": 0}), _r({"flash_on_frames": 1}), "手电亮过一帧就不是夜行者"],
        ["trucker", _r({"truck_time_left": 9.4}), _r({"truck_time_left": 10.2}), "倒计时还剩 10 秒以上不算压哨"],
        ["bad_deal", _r({"rebel_events": 1}), _r({"rebel_events": 0}), "没人反水就谈不上上过当"],
        ["negotiator", _r({"limb_submits": 4}), _r({"limb_submits": 3}), "断腿逼降三个还不够"],
        ["flash_victim", _r({"self_flashes": 1}), _r({"self_flashes": 0}), "没被自己的雷晃到就不给"],
        ["one_boom", _r({"multi_frag_booms": 1}), _r({"multi_frag_booms": 0}), "单发雷没同时放过两个人就不算一锅端"],
        ["melee_only", _r({"melee_kills": 1, "shots_fired": 0}), _r({"melee_kills": 1, "shots_fired": 1}), "开过枪的局不算纯近战"],
    ]
    _ok(cases.size() >= 36, "单局类用例覆盖到 %d 条（目录单局类共 %d 条）"
        % [cases.size(), _count_scope(Ach.SCOPE_RUN)])
    for c in cases:
        # 用 str() 不用 String()：数组里取出来的本来就是 String，构造函数反而报
        # "Invalid call 'String' constructor"（这条整轮账被它截断过一次，值得留在注释里）
        var id := str(c[0])
        _ok(_has(id, c[1]), "正向：%s 该点亮 —— %s" % [id, str(c[3])])
        _ok(not _has(id, c[2]), "反证：%s 不该点亮 —— %s" % [id, str(c[2])])
    # 「一枪未开」的前身是「拳拳到肉」：判据没变，名字改了。这里钉住它不再冒充近战。
    _ok(not _has("no_shots", _r({"shots_fired": 0, "kills": 0})),
        "零开火且没人被收拾（全铐走）→ 该拿的是「不杀之战」，不是「一枪未开」")


func _count_scope(scope: String) -> int:
    var n := 0
    for e in Ach.CATALOG:
        if str(e["scope"]) == scope:
            n += 1
    return n


## 生涯类：门槛落在累计数上，正反各一次
func _check_career_cases() -> void:
    var cases := [
        ["veteran_10", _c({"runs": 10}), _c({"runs": 9}), "出动十次"],
        ["veteran_50", _c({"runs": 50}), _c({"runs": 49}), "老兵"],
        ["handcuffs", _c({"arrests_total": 100}), _c({"arrests_total": 99}), "铐不停手"],
        ["flawless_season", _c({"win_streak": 5}), _c({"win_streak": 4}), "全胜赛季"],
        ["trifecta", _c({"s_missions": _s_all_maps()}),
            _c({"s_missions": {0: true, 1: true, 2: true}}), "三图各拿 S"],
        ["collector_half", _c({"ach": _ach_n(21)}), _c({"ach": _ach_n(20)}), "收藏家（过半）"],
    ]
    _ok(cases.size() == _count_scope(Ach.SCOPE_CAREER),
        "生涯类用例覆盖齐了（用例 %d 条 / 目录 %d 条）" % [cases.size(), _count_scope(Ach.SCOPE_CAREER)])
    for c in cases:
        _ok(_has(str(c[0]), _r(), c[1]), "正向：%s 累计够了该点亮" % str(c[3]))
        _ok(not _has(str(c[0]), _r(), c[2]), "反证：%s 差一格不该点亮" % str(c[3]))
    # 任务表加一张图，「三图各拿 S」的门槛就该跟着涨 —— 门槛来自表，不是写死的 3
    var four := _c({"s_missions": {0: true, 1: true, 2: true}, "mission_total": 4})
    _ok(not _has("trifecta", _r(), four), "任务表多一张图（还没拿 S）时这条自动还没完成，不是写死三张")
    _ok(_has("trifecta", _r(), _c({"s_missions": {0: true, 1: true, 2: true, 3: true}, "mission_total": 4})),
        "四张图各拿过 S 就该点亮（mission_total 是从任务表读的）")


## 任务表现有几张图就喂几张的 S —— 用例跟随表长，别再写死字典字面量
## （教学楼 10-31 进表后这里就是 5 张；正例写死 3 张的旧账让「三图各拿 S」空红了一轮）
func _s_all_maps() -> Dictionary:
    var d := {}
    for i in Missions.count():
        d[i] = true
    return d


func _ach_n(n: int) -> Dictionary:
    var d := {}
    var i := 0
    for e in Ach.CATALOG:
        if i >= n:
            break
        d[str(e["id"])] = "测试"
        i += 1
    return d


## §2.1 那条 bug 的正身：写死 150 秒在 V5.0 之后方向是反的。
## 用两张图的真实 par 各打一次，证明现在跟着分数线走。
func _check_blitz_per_map() -> void:
    var villa_p: Array = Missions.par(0)
    var mall_p: Array = Missions.par(2)
    _ok(absf(float(villa_p[0]) * Ach.BLITZ_OF_PAR - 150.0) < 1.0,
        "别墅这条逐字回到原来那 150 秒（S 线 %s × %.3f = %.1f）"
        % [str(villa_p[0]), Ach.BLITZ_OF_PAR, float(villa_p[0]) * Ach.BLITZ_OF_PAR])
    # 门槛必须跟着本图 S 线缩放（三新图转正后商场 S 线是 300s → 门槛 264.6s；
    # 数值随任务表走，这条断言只锁「比例」与「读不到 par 不发牌」两件事）
    var mall_gate := float(mall_p[0]) * Ach.BLITZ_OF_PAR
    _ok(not _has("blitz", _r({"mission": 2, "par_s": float(mall_p[0]), "time": mall_gate + 1.0})),
        "修后：商场比门槛慢 1 秒拿不到闪电战（本图 S 线 %s → 门槛 %.1f）"
        % [str(mall_p[0]), mall_gate])
    _ok(_has("blitz", _r({"mission": 2, "par_s": float(mall_p[0]), "time": mall_gate - 1.0})),
        "修后：商场比门槛快 1 秒该拿到（门槛跟着本图 S 线走）")
    _ok(not _has("blitz", _r({"par_s": 0.0, "time": 1.0})),
        "par 读不到（=0）时不发牌，而不是变成「秒过一切」")


## 展示口径：⚡ 那行只在胜利时给、只给单局类；黑牌只在砸局时给
func _check_display_gating() -> void:
    var won_names := Ach.per_run_names(_r())
    _ok(not won_names.is_empty(), "胜利结算里 ⚡ 那行有内容（%s）" % str(won_names))
    _ok(won_names.has("铁证如山"), "收齐三件物证 → 「铁证如山」还在原位置（回归里那条断言吃的就是它）")
    _ok(won_names.has("民不为敌"), "人质全救出 → 「民不为敌」还在")
    var has_career_name := false
    for e in Ach.CATALOG:
        if str(e["scope"]) == Ach.SCOPE_CAREER and won_names.has(str(e["name"])):
            has_career_name = true
    _ok(not has_career_name, "⚡ 那行不混生涯累计类（它们是几十局攒出来的，每局刷一次是骚扰）")
    _ok(Ach.per_run_names(_r({"won": false})).is_empty(), "砸了的局 ⚡ 那行为空（与原徽章一致）")
    _ok(Ach.dark_names(_r()).is_empty(), "打赢了不发黑牌")
    var dk := Ach.dark_names(_r({"won": false, "hostage_killed": 1, "executed": 0}))
    _ok(dk.has("附带损害"), "砸局且伤过人质 → 黑牌「附带损害」")
    _ok(not dk.has("纪律委员会"), "没处决到 3 个就不追加第二块黑牌")


## 只读性：判据不许回头改结算字典（这条纪律在 flush_opportunity 上吃过教训）
func _check_readonly() -> void:
    var r := _r()
    var before := r.duplicate(true)
    Ach.per_run_names(r)
    Ach.dark_names(r)
    _ok(before == r, "per_run_names / dark_names 是只读的（结算字典进去前后一模一样）")
    var c := _c()
    var cbefore := c.duplicate(true)
    Ach.evaluate(r, c)
    Ach.gallery_lines(c)
    Ach.title_of(c)
    _ok(cbefore == c, "判据与画廊都不写生涯档案（写档案的只有 _on_run_finished 一处）")


## 生涯投影：这一局的账要算进判定，但绝不写真档案
func _check_project() -> void:
    var career := _c({"runs": 9})
    var snap := career.duplicate(true)
    var p := Ach.project(career, _r({"rank": "S", "arrests": 5, "won": true, "mission": 0}))
    _ok(career == snap, "project() 返回副本，真档案一个字段没动")
    _ok(int(p["runs"]) == 10, "第 10 局的投影里 runs=10 → 「出动十次」当轮就点亮，不用等第 11 局")
    _ok(_has("veteran_10", _r(), p), "同上：判据吃投影，第 10 局当场点亮")
    _ok(int(p["arrests_total"]) == 5, "本局逮捕 5 人进了累计账")
    _ok((p["s_missions"] as Dictionary).has(0), "本图拿 S → 按图分账记下第 0 号")
    _ok(int(p["win_streak"]) == 1, "这一局赢了 → 连胜从 0 起跳到 1")
    var lose := Ach.project(_c({"win_streak": 4}), _r({"won": false}))
    _ok(int(lose["win_streak"]) == 0, "连胜被砸局清零（不是继续留着 4）")
    _ok(not (lose["s_missions"] as Dictionary).has(0), "砸局不往按图分账里记 S")
    # ach 也要在投影里"预支"本局新点亮的，过半那条才会在当轮就算对。
    # 预先放的 13 张必须避开 _r() 真会点亮的那几张（clean_sweep / iron_evidence / all_rescued / deadeye），
    # 否则这个断言只是在数重叠，投影加没加东西都看不出来。
    var held := _ach_ids(["s_rank", "no_kill", "ghost", "untouched", "blitz", "solo_run", "daily_s",
        "surgical", "headhunter", "low_ammo", "no_shots", "day_walker", "rain_storm"])
    var almost := Ach.project(_c({"ach": held}), _r())
    var ad: Dictionary = almost["ach"]
    _ok(ad.size() - held.size() >= 4,
        "投影把本局点亮的牌预支进 ach（档案 %d 张 + 本局 %d 张）" % [held.size(), ad.size() - held.size()])
    _ok(ad.has("clean_sweep") and ad.has("deadeye"), "预支进来的正是这一局该亮的 clean_sweep / deadeye")
    # 反证要挑"档案里没有、这一局也达不到"的那张：s_rank 在 held 里（档案本来就存着），
    # 拿它当反证等于断言"投影不会保留档案已有项"——那是完全相反的一件事。
    _ok(not ad.has("paramedic") and not ad.has("tribunal"),
        "投影只加这一局真达到的牌：拉起队友 0 次、处决 0 人，这两张都没进")


func _ach_ids(ids: Array) -> Dictionary:
    var d := {}
    for id in ids:
        d[str(id)] = "测试"
    return d


## 旧收藏迁移：并进目录不能把玩家已经拿过的牌清零
func _check_migration() -> void:
    var legacy := {"badges": {
        "无伤通关": 2, "不杀之战": 1, "拳拳到肉": 1, "闪电战": 3,
        "神射手": 1, "爆头大师": 1, "民不为敌": 1, "铁证如山": 5,
    }}
    Ach.migrate_legacy(legacy)
    var ach: Dictionary = legacy.get("ach", {})
    _ok(ach.size() == 8, "8 枚旧徽章全部平移过来（实际 %d 条）" % ach.size())
    for pair in [
        ["无伤通关", "untouched"], ["不杀之战", "no_kill"], ["拳拳到肉", "no_shots"],
        ["闪电战", "blitz"], ["神射手", "deadeye"], ["爆头大师", "headhunter"],
        ["民不为敌", "all_rescued"], ["铁证如山", "iron_evidence"],
    ]:
        _ok(ach.has(str(pair[1])), "旧徽章「%s」→ %s" % [str(pair[0]), str(pair[1])])
    # 已经有 ach 时一个字都不动（重开游戏不能把"迁移"覆盖成真日期，也不能把新牌吞掉）
    var fresh := {"ach": {"s_rank": "2026-10-09"}, "badges": {"无伤通关": 1}}
    Ach.migrate_legacy(fresh)
    _ok((fresh["ach"] as Dictionary).size() == 1 and (fresh["ach"] as Dictionary).has("s_rank"),
        "已经迁移过的档案原样不动（不覆盖真日期）")
    var odd := {"badges": {"将来某块牌": 1}}
    Ach.migrate_legacy(odd)
    _ok((odd.get("ach", {}) as Dictionary).is_empty(), "认不出的旧名不崩、也不硬造一条成就")


## 成就与装备解锁是两条线：这一条钉死"成就绝不写 unlocked"
func _check_no_side_effects_on_unlocks() -> void:
    var career := {
        "runs": 3, "wins": 1, "best": "B", "badges": {}, "ach": {},
        "unlocked": {"suppressor": true},
    }
    var before_unlocked: Dictionary = (career["unlocked"] as Dictionary).duplicate(true)
    var p := Ach.project(career, _r())
    _ok(p.get("unlocked") == before_unlocked,
        "project() 只往副本里加成就账，装备 unlocked 表原样（成就纯荣誉是定过的方向）")
    # 目录里不该有任何一条把"装备"当奖励写进 need 文案 —— 写了就是在暗示玩家"这牌能换枪"
    var lies := 0
    for e in Ach.CATALOG:
        var need := String(e["need"])
        if need.contains("解锁装") or need.contains("换装备") or need.contains("配件"):
            lies += 1
    _ok(lies == 0, "没有一条成就的文案在暗示它给装备（%d 条越界）" % lies)


# ============================================================
#  ② 可达性账：真把 12 人全铐走
# ============================================================

func _bootstrap_live() -> void:
    print("[PROBE] 成就目录 · 可达性账（建别墅，把 12 人全铐走）")
    var tree := get_tree()
    get_parent().remove_child(self)
    tree.root.add_child(self)
    # 存档要先备份：这一段真会写 user://settings.cfg（成就达成是要落盘的，正是要验的东西）
    _career_backup = GameState.career.duplicate(true)
    _records_backup = GameState.records.duplicate(true)
    _mission_backup = [GameState.difficulty, GameState.level_variant, GameState.mission,
        GameState.with_buddy, GameState.daily_mode, GameState.op]
    _unlocked_before = (GameState.career.get("unlocked", {}) as Dictionary).duplicate(true)
    GameState.difficulty = GameState.DIFF_STANDARD
    GameState.level_variant = 0
    GameState.mission = 0
    GameState.op = 0                  # 清剿： GameManager 自己那条全处理判胜才生效；
                                      # 玩法行不夹住，导演接管判据、这一局永远不会结算
                                      # （「全铐之后没结算」的另一半旧账，wave-1 后某轮起 op 不再默认 0）
    GameState.with_buddy = false      # 「单枪匹马」也在这一局里顺手验掉
    GameState.daily_mode = false
    GameState.pending_seed = 20261009
    GameState.auto_start = true
    tree.change_scene_to_file("res://scenes/main.tscn")
    tree.create_timer(240.0).timeout.connect(func() -> void:
        print("[PROBE] TIMEOUT，卡在 ", Phase.keys()[_phase])
        _errors += 1
        _finish()
    )
    _phase = Phase.WAIT_LEVEL


## 阶段超时用**墙钟**不用帧计数：headless 的 process 帧率没有上限，
## 3600 帧不到一秒真实时间就烧完了，而建图/结算都在 physics 帧节拍上走
## （「全铐之后没结算」的旧账就是它——基线复跑证实与成就无关）。
func _phase_expired(limit_s: float) -> bool:
    return float(Time.get_ticks_msec() - _phase_t0) / 1000.0 > limit_s


func _process(_delta: float) -> void:
    match _phase:
        Phase.WAIT_LEVEL:
            var foes := get_tree().get_nodes_in_group("enemies")
            var total := _gm_enemy_total()
            if foes.size() >= 12 and total >= 12:
                _phase = Phase.ARREST
                _phase_t0 = Time.get_ticks_msec()
            elif _phase_expired(150.0):
                print("[PROBE] 关卡没建起来（敌人 %d 人 / GameManager 记 %d 人）" % [foes.size(), total])
                _errors += 1
                _finish()
        Phase.ARREST:
            _arrest_all()
            _phase = Phase.WAIT_SETTLE
            _phase_t0 = Time.get_ticks_msec()
        Phase.WAIT_SETTLE:
            if not _result.is_empty():
                _check_live()
                _finish()
            elif _phase_expired(90.0):
                print("[PROBE] 全铐之后没结算")
                _errors += 1
                _finish()
            elif int(Time.get_ticks_msec() - _phase_t0) % 10000 < 50:
                # 周期状态行：结算不来的时候，能当场看出是哪本账没合上
                var gm: Object = get_tree().current_scene.get("gm")
                if gm != null:
                    print("[PROBE] settle-wait handled=%d/%d running=%s slowmo=%s paused=%s elapsed=%.1f dir_clear=%s mode=%s" % [
                        int(gm.get("_handled").size()), int(gm.get("enemy_total")),
                        str(gm.get("is_running")), str(Engine.time_scale),
                        str(get_tree().paused), float(gm.get("elapsed")),
                        str(gm.get("director").takes_over_clear_rule() if gm.get("director") != null else "?"),
                        str(get_tree().current_scene.get("mode"))])
        _:
            pass


## `GameManager` 是 class_name 而不是 autoload，实例挂在 Main 场景的 `gm` 字段上 ——
## 静态去够它的成员会报 "Cannot find member"，只能走实例（与 verify.gd 的 `_game_manager()` 同一姿势）。
func _gm_enemy_total() -> int:
    var sc := get_tree().current_scene
    if sc == null:
        return 0
    var gm: Object = sc.get("gm")
    if gm == null or not is_instance_valid(gm):
        return 0
    return int(gm.get("enemy_total"))


## 一发子弹不打，把屋里每个人铐走：`arrest()` 只认 SURRENDER 态，所以先把他举手，再当场戴铐。
## 这里不追求"玩家真做得到"的操作过程（那是 verify.gd 走位那段的活儿），只证明
## **结算账本上这条路存在** —— 也就是这三块牌不是永远拿不到的死牌。
## 当前别墅任务行带 villa_extraction：清剿收工=全处理 + 人质全扶起 + 玩家站进撤离圈
## （物证 2026-11-01 起选收，这里照收不误——它喂「铁证如山」与抑制器门槛），
## 所以这里把这些事一起做掉（都走生产入口：arrest() / rescue() / take() / 真实位移）。
func _arrest_all() -> void:
    var n := 0
    for e in get_tree().get_nodes_in_group("enemies"):
        var foe := e as Enemy
        if foe == null or foe.state == Enemy.State.DEAD or foe.state == Enemy.State.ARRESTED:
            continue
        foe.state = Enemy.State.SURRENDER
        foe.arrest()
        n += 1
    for h in get_tree().get_nodes_in_group("hostages"):
        var hos := h as Hostage
        if hos != null and hos.state == Hostage.State.TIED:
            hos.rescue()
    for ev in get_tree().get_nodes_in_group("evidence"):
        var item := ev as Evidence
        if item != null:
            item.take()
    var director: Object = get_tree().current_scene.get("director")
    var row: Dictionary = director.get("row") if director != null else {}
    var player: Node3D = get_tree().get_first_node_in_group("player") as Node3D
    var zone: Dictionary = row.get("exfil", {})
    if player != null and not zone.is_empty():
        var center: Vector3 = zone["center"] if zone["center"] is Vector3 else Vector3(zone["center"][0], zone["center"][1], zone["center"][2])
        player.global_position = center
    _ok(n >= 12, "全部 %d 名嫌犯都戴上了铐（标准档 12 人）" % n)


func _check_live() -> void:
    var r := _result
    _ok(bool(r.get("won", false)), "零开火全铐走 → 判胜（「不杀之战」这条路真的存在）")
    _ok(int(r.get("shots_fired", -1)) == 0, "整局一发没打（shots_fired=0）")
    _ok(int(r.get("kills", -1)) == 0, "零击毙")
    _ok(int(r.get("arrests", 0)) >= int(r.get("enemy_total", 0)) and int(r.get("enemy_total", 0)) >= 12,
        "铐走 %d 人 ≥ 场上 %d 人" % [int(r.get("arrests", 0)), int(r.get("enemy_total", 0))])

    # 结算屏那行 ⚡：这几块牌必须真的亮在真人结算里
    var names: Array = r.get("badges", [])
    for n in ["不杀之战", "幽灵", "单枪匹马", "无伤通关"]:
        _ok(names.has(n), "⚡ 行里有「%s」（实际 %s）" % [n, str(names)])
    # 「一枪未开」的判据是"零开火且有人被收拾"，全铐走的局 kills==0 → 本来就不该亮。
    # 它的**可达性第 1 波没有证明**（要等近战/破片击杀计数落地），别把它记成"已验过"。
    _ok(not names.has("一枪未开"), "零击毙的局不发「一枪未开」（判据要 kills>0，这条实机可达性仍待第 2 波）")

    # 环境哨兵：这一段的所有"实机可达"结论都建立在屋里真绑着人质之上。
    # 人质没生成时（比如 hostage.gd 编译不过），这些结论会静默变成假的 —— 所以宁可红一条。
    _ok(int(r.get("hostage_total", 0)) >= 2,
        "（环境）这一局真绑着 2 名人质，「民不为敌」的实机账才有效（现在 hostage_total=%d）"
        % int(r.get("hostage_total", 0)))

    # 第 1 波加进结算字典的六项，必须真的从运行时流到这里
    _ok(int(r.get("mission", -99)) == 0, "结算带 mission（别墅=0）")
    _ok(int(r.get("difficulty", -99)) == GameState.DIFF_STANDARD, "结算带 difficulty")
    _ok(int(r.get("variant", -99)) == 0, "结算带 variant")
    _ok(r.has("with_buddy") and not bool(r["with_buddy"]), "结算带 with_buddy=false")
    _ok(int(r.get("enemy_total", 0)) >= 12, "结算带 enemy_total（不杀之战要问它）")
    _ok(absf(float(r.get("par_s", 0.0)) - float(Missions.par(0)[0])) < 0.01,
        "结算带 par_s = 本图 S 线（%.1f）" % float(r.get("par_s", 0.0)))
    _ok(r.get("buddy_revives") is int and r.get("buddy_downs") is int,
        "队友账换算成了本局增量（revives=%s downs=%s）" % [str(r.get("buddy_revives")), str(r.get("buddy_downs"))])

    # 生涯档案与落盘
    var ach: Dictionary = GameState.career.get("ach", {})
    var fresh: Array = r.get("ach_new", [])
    _ok(not fresh.is_empty(), "本局报出了新达成（%s）" % str(fresh))
    _ok(ach.has("no_kill") and ach.has("ghost") and ach.has("solo_run"),
        "career[\"ach\"] 里真记下这三条（共 %d 条）" % ach.size())
    _ok(int(GameState.career.get("ach_of", 0)) == Ach.total_count(),
        "分母也进了档案（ach_of=%d / 目录 %d）" % [int(GameState.career.get("ach_of", 0)), Ach.total_count()])
    var cfg := ConfigFile.new()
    var err := cfg.load("user://settings.cfg")
    var saved: Dictionary = cfg.get_value("progress", "career", {})
    _ok(err == OK and (saved.get("ach", {}) as Dictionary).has("no_kill"),
        "成就进度真写进了 user://settings.cfg（不是只在内存里）")

    # 两条"没越界"。装备解锁在结算里确实可能变（本局 S 级 + 人质零伤亡 = UNLOCKS 里三倍镜的原文门槛；
    # 收齐全部物证 = 抑制器的原文门槛 —— 实机可达性场景把两件事都做满了，两条一起亮是**合法**结果），
    # 所以正确的问法不是"unlocked 一个字节没动"，而是"变化只可能来自那两条既有门槛，且各自的条件真的满足"。
    var after: Dictionary = (GameState.career.get("unlocked", {}) as Dictionary).duplicate(true)
    var gained: Array[String] = []
    for k in after:
        if not _unlocked_before.has(str(k)):
            gained.append(str(k))
    var legal := true
    for k in gained:
        if k != "scope" and k != "suppressor":
            legal = false
    _ok(legal, "装备解锁的变动只可能是 UNLOCKS 那两条带来的（本局多出：%s）" % str(gained))
    _ok(not gained.has("suppressor") or int(r.get("evidence_taken", 0)) >= int(r.get("evidence_total", 0)),
        "抑制器不是成就会发出去的东西 —— 它只认「收齐全部物证」那条原文门槛")
    _ok(not gained.has("scope") or (bool(r.get("won", false)) and int(r.get("hostage_killed", 0)) == 0
        and ["S", "A"].has(str(r.get("rank", "F")))),
        "三倍镜不是成就会发出去的东西 —— 它只认「A 级以上且人质零伤亡」那条原文门槛")


func _finish() -> void:
    if _finished:
        return
    _finished = true
    _phase = Phase.DONE
    # 把制作人自己的存档还原：探针吃的是 user://settings.cfg，不能留下测试成就与测试偏好
    GameState.career = _career_backup if not _career_backup.is_empty() else GameState.career
    GameState.records = _records_backup
    if _mission_backup.size() == 6:
        GameState.difficulty = int(_mission_backup[0])
        GameState.level_variant = int(_mission_backup[1])
        GameState.mission = int(_mission_backup[2])
        GameState.with_buddy = bool(_mission_backup[3])
        GameState.daily_mode = bool(_mission_backup[4])
        GameState.op = int(_mission_backup[5])
    GameState.save_settings()
    print("[PROBE] 断言 %d 项，失败 %d 项" % [_checks, _errors])
    get_tree().quit(_errors)
