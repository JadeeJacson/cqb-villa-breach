class_name GameManager
extends Node
## 回合流程：计时、统计（命中率/击杀/受击/投降/逮捕/人质）、胜负判定、S/A/B/C 评级。
## 计时用 _process 累计（暂停时冻结，对玩家公平）。

## 评级分数线在任务表里按图给（新脚本不进全局类表，只能 preload 引用）
const Missions = preload("res://scripts/world/missions.gd")
## 分数线真正的出处是「行动表」：清剿行现场合成自任务表（逐字不变），
## 其余玩法各带一条自己推出来的线 —— 守点局的 S 线不可能和清剿局同一个数，那两局要干的事不同。
const Scenarios = preload("res://scripts/world/scenarios.gd")
## Bot 学习 P1 技能估计（对手评估档名）：纯函数表，见 adaptive_director.gd
const Adaptive = preload("res://scripts/world/adaptive_director.gd")

## 目标导演（main.gd 开局时挂进来）。null ＝ 沿用下面那条「人人有下场」的原判据。
var director = null

var is_running := false
var _finished := true         # one result/rank per begun round, including duplicate signals
var elapsed := 0.0
var enemy_total := 0
var kills := 0
var surrenders := 0
var arrests := 0             # 上铐带走的人数：评级的正分来源
var shots_fired := 0
var shots_hit := 0
var damage_taken := 0.0
var headshots := 0
var executed := 0            # 击杀已投降者数
var roe_violations := 0      # 玩家打受保护嫌犯；致命射击举手者另记 executed，不重复罚同一命中
var hostage_total := 0
var hostage_rescued := 0
var hostage_killed := 0      # 只要 >0 这一局就已经砸了
var evidence_total := 0
var evidence_taken := 0      # 不收也能通关，但「清完屋什么都没带走」这局不算干净
var _surrender_seen := {}    # instance_id -> true：反水后再次投降不重复计数
var _deaths_seen := {}       # 死亡事件幂等；已上铐者仍允许记一次处决
var _handled := {}           # instance_id -> true：此人已被击毙或已戴铐，只算一次


func _ready() -> void:
    EventBus.enemy_died.connect(_on_enemy_died)
    EventBus.enemy_surrendered.connect(_on_enemy_surrendered)
    EventBus.roe_violated.connect(_on_roe_violated)
    EventBus.enemy_arrested.connect(_on_enemy_arrested)
    EventBus.hostage_died.connect(_on_hostage_died)
    EventBus.hostage_rescued.connect(_on_hostage_rescued)
    EventBus.evidence_taken.connect(_on_evidence_taken)
    EventBus.stats_shot_fired.connect(func() -> void: shots_fired += 1)
    EventBus.stats_shot_hit.connect(func() -> void: shots_hit += 1)
    EventBus.player_damaged.connect(func(hp: float, _from: Vector3) -> void: damage_taken += 1.0)
    EventBus.player_died.connect(_on_player_died)
    EventBus.truck_escaped.connect(_on_truck_escaped)
    EventBus.charge_detonated.connect(_on_charge_detonated)
    GameState.slowmo_done.connect(_on_slowmo_done)


func begin(total: int, hostages: int = 0, evidences: int = 0) -> void:
    PostFX.desat_amount = 0.0
    # Cancel any delayed death finalizer from the previous round before reset.
    if GameState.slowmo_done.is_connected(_on_player_died_slowmo):
        GameState.slowmo_done.disconnect(_on_player_died_slowmo)
    _pending_lose_cause = ""
    _finished = false
    enemy_total = total
    kills = 0
    surrenders = 0
    arrests = 0
    shots_fired = 0
    shots_hit = 0
    damage_taken = 0.0
    headshots = 0
    executed = 0
    roe_violations = 0
    hostage_total = hostages
    hostage_rescued = 0
    hostage_killed = 0
    evidence_total = evidences
    evidence_taken = 0
    _surrender_seen.clear()
    _deaths_seen.clear()
    _handled.clear()
    elapsed = 0.0
    is_running = true
    _pending_win = false
    _pending_lose = false


var _pending_win := false
var _pending_lose := false


func _process(delta: float) -> void:
    if is_running:
        elapsed += delta
        # 每个人都要有个下场：被打死，或者被铐走。举手不管的人会让任务收不了尾。
        # —— 这条判据**只对清剿局成立**。解救／守点／突袭三局由目标导演报收工，
        # 这里让开：守点局里"处理完所有人"恰恰不是胜利条件（增援还在路上），
        # 解救局里把人清完反而可能把要送的人一个人留在二楼等不到撤离。
        if director != null and director.takes_over_clear_rule():
            return
        if enemy_total > 0 and _handled.size() >= enemy_total:
            _win_now()


## 最后一杀：慢动作演出，再结算。原来写在 _process 里那三行，一字没改地搬进这个函数
func _win_now() -> void:
    is_running = false
    _pending_win = true
    AudioManager.play_2d("slowmo", -6.0)
    GameState.do_slowmo(0.25, 1.25)


## 目标达成（导演每帧问一次判据，够了一次性报这儿来）
func report_objective_win() -> void:
    if is_running:
        _win_now()


## 目标失败但人不死不散（装置起爆那一类）：与 truck_escaped 同一走法
func report_objective_lose(cause: String) -> void:
    if not is_running:
        return
    is_running = false
    _pending_win = false
    _pending_lose = true
    _pending_lose_cause = cause
    AudioManager.play_2d("slowmo", -8.0, 0.7)
    GameState.do_slowmo(0.4, 1.5)


func _on_slowmo_done() -> void:
    if _pending_win:
        _pending_win = false
        _finish(true)
    elif _pending_lose:
        _pending_lose = false
        _finish(false)


func _on_player_died() -> void:
    if is_running:
        is_running = false
        AudioManager.play_2d("slowmo", -8.0, 0.85)
        GameState.do_slowmo(0.45, 1.7)
        # 倒地演出的第二件：世界抽干成灰。慢动作那 1.7s 是**真实秒**（Timer 忽略时间缩放），
        # 所以这条补间也得忽略时间缩放，否则窗口里只走完不到一半。
        var tw := create_tween()
        tw.set_ignore_time_scale(true)
        tw.tween_method(func(v: float) -> void: PostFX.desat_amount = v, 0.0, 1.0, 1.2)             .set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        _pending_win = false
        # 慢动作结束后结算
        if not GameState.slowmo_done.is_connected(_on_player_died_slowmo):
            GameState.slowmo_done.connect(_on_player_died_slowmo)


func _on_player_died_slowmo() -> void:
    if GameState.slowmo_done.is_connected(_on_player_died_slowmo):
        GameState.slowmo_done.disconnect(_on_player_died_slowmo)
    if _finished or is_running:
        return
    _finish(false)


func _on_enemy_died(enemy: Node) -> void:
    var did_id := enemy.get_instance_id()
    if _deaths_seen.has(did_id):
        return
    _deaths_seen[did_id] = true
    var e := enemy as Enemy
    if e != null and e.last_hit_head:
        headshots += 1
    # 只问致命命中当时：反水恢复威胁之后击毙合法；敌方/搭档/机关不替玩家记处决。
    if e != null and e.last_hit_surrendered and e.last_hit_by_player:
        executed += 1
    if _handled.has(did_id):
        return
    _handled[did_id] = true
    kills += 1


func _on_roe_violated(_enemy: Node) -> void:
    roe_violations += 1


## 反水的敌人会再次投降：按敌人身份计一次，否则 surrenders 能超过总人数
func _on_enemy_surrendered(enemy: Node) -> void:
    var eid := enemy.get_instance_id()
    if _surrender_seen.has(eid):
        return
    _surrender_seen[eid] = true
    surrenders += 1


func _on_enemy_arrested(enemy: Node) -> void:
    var eid := enemy.get_instance_id()
    if _handled.has(eid):
        return
    _handled[eid] = true
    arrests += 1


func _on_hostage_rescued(_hostage: Node) -> void:
    hostage_rescued += 1


## 人质死了不用等剩下的人清完：这一局当场砸了，慢动作之后直接进结算
func _on_hostage_died(_hostage: Node) -> void:
    hostage_killed += 1
    if not is_running:
        return
    is_running = false
    _pending_win = false
    _pending_lose = true
    AudioManager.play_2d("slowmo", -8.0, 0.7)
    GameState.do_slowmo(0.5, 1.5)


func _on_evidence_taken(_evidence: Node) -> void:
    evidence_taken += 1


## 商场图专属：卡车越过 escape_marker → 立即任务失败
## 走慢动作 + _finish(false)，reason='truck_escaped' 让 results 屏显式显示。
func _on_truck_escaped() -> void:
    if not is_running:
        return
    is_running = false
    _pending_win = false
    _pending_lose = true
    _pending_lose_cause = "truck_escaped"
    AudioManager.play_2d("slowmo", -8.0, 0.7)
    GameState.do_slowmo(0.4, 1.5)


## 突袭局：装置起爆 → 当场失败。与 truck_escaped 同一走法，只是原因不同。
## 起爆那一下同时会炸到人（伤害走的是 Throwable 那条唯一路径），
## 所以人质/玩家也可能在同一条 tick 里死掉 —— 原因归属见 _finish：**显式原因优先**，
## 玩家看到的是"装置起了爆"，而不是被炸死之后那句"人质死亡"。
func _on_charge_detonated(_pos: Vector3) -> void:
    report_objective_lose("charge_detonated")


func accuracy() -> float:
    if shots_fired <= 0:
        return 1.0
    return float(shots_hit) / float(shots_fired)


func rank(won: bool) -> String:
    if not won:
        return "F"
    var acc := accuracy()
    # 用时上限按「图 × 玩法」查表：图不一样大、人数不一样多、要办的事不一样，
    # "跑得多快算干净"本来就不该是同一个数。
    # 清剿行现场合成自 Missions —— 别墅那三个数（170/230/300）是制作人验过的，逐字留在那张表里。
    var p: Array = active_par()
    # 处决过投降者封顶 B：枪法与时机再好也换不回 S/A
    # S/A 还要「带活口收工」：铐走的嫌犯过半，光靠枪法不够
    var half_in_custody := enemy_total > 0 and arrests * 2 >= enemy_total
    # S 再多一条：屋里绑着的人一个不落全送出去 —— 只清怪不搜房算不上干净行动
    var all_rescued := hostage_total == 0 or hostage_rescued >= hostage_total
    # 对犹豫中的人开过枪：与处决同档 —— 枪法再好也换不回 S/A（4C 制作人口径）
    if executed == 0 and roe_violations == 0 and half_in_custody:
        if all_rescued and elapsed < float(p[0]) and acc >= 0.5 and damage_taken <= 25:
            return "S"
        if elapsed < float(p[1]) and acc >= 0.32 and damage_taken <= 60:
            return "A"
    if elapsed < float(p[2]):
        return "B"
    return "C"


func active_par() -> Array:
    if director != null:
        var p:Variant=director.row.get("par",null)
        if p is Array and p.size()==3:return p
    return Scenarios.par(GameState.mission,GameState.op)


func _finish(won: bool) -> void:
    if _finished:
        return
    # Seal before dispatch: subscribers may emit another completion synchronously.
    _finished = true
    is_running = false
    _pending_win = false
    _pending_lose = false
    if GameState.slowmo_done.is_connected(_on_player_died_slowmo):
        GameState.slowmo_done.disconnect(_on_player_died_slowmo)
    var reason := ""
    if not won:
        # 显式原因优先（装置起爆、卡车开走这类是"这局的目标砸了"），
        # 其次才是人质死了 / 玩家阵亡这两条兜底。
        # 顺序不能反：装置起爆通常同时炸死人，玩家该看到的原因是"引线走完了"，
        # 而不是他倒下那一瞬间的"人质死亡"——后者会让人以为是自己的枪出了问题。
        if _pending_lose_cause != "":
            reason = _pending_lose_cause
        elif hostage_killed > 0:
            reason = "hostage_died"
        else:
            reason = "player_died"
    var result := {
        "won": won,
        "reason": reason,
        # 这一局是「哪张图 × 哪种玩法」：结算屏取行动文案要用它，
        # 以后按行动分账的排行榜也用这两个键
        "op": int(GameState.op),
        "scenario": Scenarios.name_of(GameState.mission, GameState.op),
        "time": elapsed,
        "kills": kills,
        "surrenders": surrenders,
        "arrests": arrests,
        "shots_fired": shots_fired,
        "shots_hit": shots_hit,
        "accuracy": accuracy(),
        "damage_taken": damage_taken,
        "headshots": headshots,
        "executed": executed,
        "roe_violations": roe_violations,
        "hostage_total": hostage_total,
        "hostage_rescued": hostage_rescued,
        "hostage_killed": hostage_killed,
        "evidence_total": evidence_total,
        "evidence_taken": evidence_taken,
        "rank": rank(won),
        "daily": GameState.daily_mode,
        # 这一局是「在哪张图、多硬、什么时段、有没有带队友」打出来的。成就里跨图与跨难度那几条
        # 只能从这里拿依据 —— 以前结算字典里根本没有这几项，所以那类成就想写都写不出来。
        "mission": GameState.mission,
        "difficulty": GameState.difficulty,
        "variant": GameState.level_variant,
        "with_buddy": GameState.with_buddy,
        # 全员到底几个人：不杀之战要问「铐走的人数是不是已经把总数覆盖了」
        "enemy_total": enemy_total,
        "badges": [],
    }
    # 「这局拿到哪几块牌」由 `achievements.gd` 在 run_finished 里回填（字典是引用传递，它改完 main 才读）。
    # 为什么不在这里直接调用它：game_manager ←→ achievements 互相 preload 会成环，
    # 而成就判据本来就该能脱离结算流程单独问 —— 目录里每条都是纯函数，测试喂一份结算字典就能验。
    # 这条先后顺序靠 autoload 先连接保证（EventBus 按连接顺序派发）；回归里「铁证如山」那条断言就是它的哨兵。
    var run_owner:=get_parent()
    result["development_run"]=run_owner!=null and bool(run_owner.get_meta("development_run",false))
    result["par_s"]=active_par()[0]
    if director != null:
        result["scenario"]=String(director.row.get("name",result.scenario))
        # 对手评估（Bot 学习 P1，设计 5.4 的唯一展示）：按本局开打前的档案
        # 估分定档——与本局敌人出生时吃到的 digest/压力输入同源同刻。
        # 只加一行，不动导演原文；分数本身不展示（避免把休闲局变成考试）。
        var dt:String=director.debrief(result)
        var tier:String=Adaptive.skill_tier_name(int(Adaptive.skill_estimate(GameState.career).get("score",0)))
        result["debrief_text"]=(dt+"\n" if dt!="" else "")+"对手评估："+tier
    # 结算屏在信号回调中立即读取成绩，必须先更新，并固定本局挑战日期。
    if result.daily and not result.development_run:
        GameState.record_rank(result.rank)
        result["daily_key"] = GameState.daily_key()
    EventBus.run_finished.emit(result)


## 失败原因（外部 setter 写入：truck_escaped 等机制）
var _pending_lose_cause := ""


## 「成就徽章」整段搬去 `scripts/core/achievements.gd` 了（目录 + 判据 + 生涯档案 + 弹窗）。
## 这里不再留一份判据：同一个"这局打得干不干净"的问题有两处答案，早晚对不上。
## 顺手修掉搬走时发现的三条：
## ① 闪电战原先写死 `elapsed < 150.0`，而 V5.0 起分数线按图给（别墅 170 / 北仓 120 / 商场 80），
##    于是别墅这条比 S 还难、商场这条比 B 还松 —— 现在按本图 S 线 ×0.882 走，别墅逐字还是那 150 秒；
## ② 拳拳到肉原先的判据是「零开火且有人被收拾」，扔破片雷清全场同样满足 —— 判据没变，名字改成了「一枪未开」；
## ③ 原先 8 枚只有「铁证如山」在回归里有断言，其余 7 枚从没被证明拿得到 —— 目录里每条都有判据可喂数字单独问。


static func fmt_time(t: float) -> String:
    var m := int(t) / 60
    var s := int(t) % 60
    return "%02d:%02d" % [m, s]
