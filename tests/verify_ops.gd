extends Node
## 玩法系统（清剿 / 解救 / 守点 / 突袭）自己的回归。
##
## 为什么不并进 tests/verify.gd：那份表此刻正被三条并行线同时改（商场图 + 新枪 + 成就），
## 两个 agent 往同一个 enum Step / 同一个状态机里插分支，谁后写谁覆盖。
## 这一份只装玩法层；跑通之后把总数并回主回归是后面一个人的活儿（判据一条不少）。
##
## 跑法：godot --headless --path . res://tests/verify_ops.tscn     退出码＝失败项数
##
## 口径与主回归一致（见 [[project-cqb-verification-harness]]）：
## ① 判行为不判代码：每段都真开一局，问运行时的节点、信号与计时；
## ② 判据一律回问 objectives.gd / scenarios.gd 那两份纯函数 —— 运行时用的就是它们，
##    所以这里绿不等于运行时绿，两边都要；
## ③ 每条遍历账自带样本数，并配一条反证（该拦住的必须拦住）；
## ④ 运行期报错会让后面的断言整段被跳过却仍打绿 —— 所以每段收尾核对样本数 > 0；
## ⑤ 长跑段（增援行为账）每帧给玩家补满血：这一段要问的是"人放进口里走不走得动"，
##    不是"客厅里能不能活"，玩家倒下去会让整段变成失败项的连锁，那是假红。
##
## 驱动只有一个 await 序列（_drive），不在 _process 里 await ——
## 主回归的商场段就是栽在这条上（_check_mall 是 async 却从 _process 同步调，
## 第一个 await 就把 _enter(Step.DONE) 抢跑了）。_process 只留一只看门狗。

const Objectives = preload("res://scripts/world/objectives.gd")
const Scenarios = preload("res://scripts/world/scenarios.gd")
const Missions = preload("res://scripts/world/missions.gd")
const LB = preload("res://scripts/world/level_builder.gd")
const Depot = preload("res://scripts/world/depot_builder.gd")
const Rooms = preload("res://scripts/world/rooms.gd")

var _checks := 0
var _errors := 0
var _wall := 0.0
var _aborted := false
var _main: Node = null
var _gm = null
var _director = null
var _phase := "启动"
var _back := {}
var _evac_seen := 0
var _detonated_seen := 0
var _defused_seen := 0
var _rein_seen := 0
var _explosion_seen := 0
var _beats: Array = []


func _ready() -> void:
    EventBus.hostage_evacuated.connect(func(_h: Node) -> void: _evac_seen += 1)
    EventBus.charge_detonated.connect(func(_p: Vector3) -> void: _detonated_seen += 1)
    EventBus.charge_defused.connect(func(_c: Node) -> void: _defused_seen += 1)
    EventBus.reinforcement_spawned.connect(func(_p: Vector3, _w: int) -> void: _rein_seen += 1)
    EventBus.explosion.connect(func(_p: Vector3, _f: bool) -> void: _explosion_seen += 1)
    EventBus.objective_beat.connect(func(t: String, _u: bool) -> void: _beats.append(t))
    _drive.call_deferred()


func _process(delta: float) -> void:
    # 只看门：整套跑不完要有人报，否则挂着一条 async 链谁也不知道卡在哪一段
    _wall += delta
    if _wall > 420.0 and not _aborted:
        _aborted = true
        _ok(false, "总时长超 420s 上限（卡在「%s」段）" % _phase)
        _finish()


func _drive() -> void:
    # 先把自己搬到 tree.root 下面：这个节点原本就是场景根，change_scene_to_file /
    # reload_current_scene 会把当前场景整棵释放掉 —— 到那一步 get_tree() 变 null，
    # 后面每一句 await 都报 "data.tree is null"，而这条 async 链断了也不会打一条 FAIL。
    # 主回归用的是同一招（verify.gd 的 _bootstrap 第一件事就是 reparent）。
    reparent(get_tree().root)
    _back = {
        "mission": GameState.mission, "op": GameState.op,
        "difficulty": GameState.difficulty, "level_variant": GameState.level_variant,
        "pending_seed": GameState.pending_seed, "auto_start": GameState.auto_start,
        "with_buddy": GameState.with_buddy,
    }
    GameState.difficulty = GameState.DIFF_STANDARD
    GameState.level_variant = 0
    GameState.mission = 0
    GameState.op = 0
    GameState.with_buddy = false
    GameState.pending_seed = 20261009
    GameState.auto_start = true
    get_tree().change_scene_to_file("res://scenes/main.tscn")

    _phase = "开机"
    if not await _await_run(40.0):
        _ok(false, "第一局没起来：main / GameManager / 目标导演 三者缺一")
        _finish()
        return
    _check_table()

    _phase = "解救"
    _start_op(Objectives.RESCUE)
    if await _await_run(40.0):
        await _tick_rescue("别墅")
    _phase = "守点"
    _start_op(Objectives.HOLD)
    if await _await_run(40.0):
        await _tick_hold("别墅")
    _phase = "突袭·拆弹"
    _start_op(Objectives.RAID)
    if await _await_run(40.0):
        await _tick_raid()
    _phase = "突袭·起爆"
    _start_op(Objectives.RAID)
    if await _await_run(40.0):
        await _tick_detonate()
    _phase = "清剿·契约"
    _start_op(Objectives.SWEEP)
    if await _await_run(40.0):
        await _tick_sweep()
    # —— 北仓两种新玩法：同一批判据、换一张图跑一遍
    # （判据不另立更松的一份，与主回归"新图不另立标准"那条同一口径）
    _phase = "北仓·解救"
    _start_op(Objectives.RESCUE, 1)
    if await _await_run(40.0):
        await _tick_rescue("北仓")
    _phase = "北仓·守点"
    _start_op(Objectives.HOLD, 1)
    if await _await_run(40.0):
        await _tick_hold("北仓")
    _finish()


## 等这一局真的在跑：main 场景 + GameManager + 目标导演都解析到
func _await_run(limit: float) -> bool:
    var started := Time.get_ticks_msec()
    while float(Time.get_ticks_msec() - started) / 1000.0 < limit:
        await get_tree().physics_frame
        _main = _resolve_main()
        _gm = _game_manager()
        _director = get_tree().get_first_node_in_group("op_director")
        if _main == null or _gm == null or _director == null:
            continue
        if not bool(_main.get("level_ready")) or not bool(_gm.is_running):
            continue
        var nr := _main.get_node_or_null("NavRegion") as NavigationRegion3D
        if nr == null or nr.navigation_mesh == null or nr.navigation_mesh.get_polygon_count() == 0:
            continue
        NavigationServer3D.map_force_update(_main.get_world_3d().navigation_map)
        return true
    _ok(false, "开局等待超时：%s（需 level_ready、运行态、非空导航同时就绪）" % _phase)
    return false


func _start_op(o: int, m: int = -1) -> void:
    _evac_seen = 0
    _detonated_seen = 0
    _defused_seen = 0
    _rein_seen = 0
    _explosion_seen = 0
    _beats.clear()
    # m<0 ＝ 沿用当前图；给值则图与玩法一起切（北仓的两种新玩法要真的把 mission 切过去才建得出那张图）
    if m >= 0:
        GameState.mission = m
    GameState.op = o
    GameState.pending_seed = 20261009
    GameState.auto_start = true
    get_tree().paused = false
    get_tree().reload_current_scene()


func _resolve_main() -> Node:
    for c in get_tree().root.get_children():
        var s = c.get("script")
        if s != null and String(s.resource_path) == "res://scripts/main.gd":
            return c
    return null


func _game_manager():
    if _main == null:
        return null
    for c in _main.get_children():
        var s = c.get("script")
        if s != null and String(s.resource_path) == "res://scripts/core/game_manager.gd":
            return c
    return null


func _player() -> Node3D:
    return get_tree().get_first_node_in_group("player") as Node3D


## 长跑段里给玩家补满血（见文件头第 ⑤ 条）：这段问的是 AI 走不走得动，不是他活不活得下来
func _nudge(pl: Node3D, at: Vector3, face: Vector3 = Vector3.INF) -> void:
    if pl == null:
        return
    pl.global_position = at
    pl.set("hp", 100.0)
    if face != Vector3.INF:
        var eye := at + Vector3.UP * 1.6
        var look := face - eye
        # 必须写 _yaw / _pitch 这两个内部量：player.gd 每帧把 rotation.y 覆盖成
        # `_yaw + _recoil_yaw`、cam.rotation.x 覆盖成 `_pitch + _recoil_pitch`（player.gd:705-706），
        # 所以测试里直接写 rotation.y 等于没写 —— 上一版拆弹段就是这么一直瞄不中，
        # 报的是"装置认不出准心"，看着像玩法的 bug，其实是测试在跟玩家的每帧重写较劲。
        pl.set("_yaw", atan2(-look.x, -look.z))
        pl.set("_pitch", atan2(look.y, Vector2(look.x, look.z).length()))


# ============================================================
#  第一段：行动表与判据纯函数
# ============================================================

func _check_table() -> void:
    print("[OPS] ==== 行动表与判据纯函数 ====（本局玩法 %d）" % int(_director.op))
    _ok(int(_director.op) == Objectives.SWEEP, "默认局玩法是清剿（实际 %d）" % int(_director.op))
    _ok(int(GameState.mission) == 0, "默认局是别墅")
    # —— 契约：0 号行动＝别墅·清剿，文案与分数线逐字取自任务表
    var s0: Dictionary = Scenarios.lookup(0, Objectives.SWEEP)
    _ok(str(s0["name"]) == "夜袭别墅 · 清剿", "0 号行动叫「夜袭别墅 · 清剿」（实际 %s）" % str(s0["name"]))
    _ok(s0["par"] == [170.0, 230.0, 300.0], "别墅那三个分数线没被这轮动过（%s）" % str(s0["par"]))
    _ok(str(s0["brief_head"]) == String(Missions.at(0)["brief_head"]), "清剿局简报抬头逐字沿用任务表")
    _ok((s0["story"] as Array).is_empty(), "清剿行不往简报里塞剧情（那一局玩家看到的字与上一轮相同）")
    _ok(not _director.takes_over_clear_rule(), "清剿局不接管收工判据（GameManager 走它原来那条 if）")
    _ok(_director.objective_line() == "", "清剿局导演给 HUD 的目标行是空串（HUD 保留它原来那套渲染）")
    for o in [Objectives.RESCUE, Objectives.HOLD, Objectives.RAID]:
        _ok(Objectives.replaces_clear(o), "玩法「%s」接管收工判据" % Objectives.name_of(o))
        _ok(Objectives.rule(o) != "", "玩法「%s」有一句话规则进简报" % Objectives.name_of(o))

    # —— 回落：没排上新玩法的图，问到不存在的组合必须落回该图的清剿，且如实报自己的名字
    # （2026-10-25 三新图转正后，四玩法齐的图是别墅与双环旅馆、北仓有解救守点，
    #   "没排上"这条只剩商场（重制）能证 —— 它只有自家那一条整段玩法）
    var fb: Dictionary = Scenarios.lookup(3, Objectives.HOLD)
    _ok(int(fb["op"]) == Objectives.SWEEP, "商场没排守点 → 回落成清剿（实际 op=%d）" % int(fb["op"]))
    _ok(fb["par"] == Missions.par(3), "回落之后的分数线是商场自己那条（%s）" % str(fb["par"]))
    _ok(int(Scenarios.lookup(3, Objectives.RESCUE)["op"]) == Objectives.SWEEP, "商场没排解救 → 回落成清剿")
    _ok(int(Scenarios.lookup(3, Objectives.RAID)["op"]) == Objectives.SWEEP, "商场没排突袭 → 回落成清剿")
    # 反过来：北仓这两行现在必须是真的在，不能悄悄回落（回落了 HUD 会显示清剿，玩家以为选错了）
    var dres := Scenarios.lookup(1, Objectives.RESCUE)
    var dhold := Scenarios.lookup(1, Objectives.HOLD)
    _ok(int(dres["op"]) == Objectives.RESCUE, "北仓排上了解救（%s）" % str(dres["name"]))
    _ok(int(dhold["op"]) == Objectives.HOLD, "北仓排上了守点（%s）" % str(dhold["name"]))
    _ok(absf(float(dres["par"][0]) - float(Missions.par(1)[0])) > 0.5,
            "北仓解救的分数线与北仓清剿不同（%s vs %s）—— 两种打法不该同一条线" % [
                str(dres["par"]), str(Missions.par(1))])
    _ok(float(dres["par"][0]) > 46.0,
            "北仓解救 S 线（%.0f）高于探针实测的护送路程下限 46.7s" % float(dres["par"][0]))
    _ok(float(dhold["par"][0]) > float(dhold["hold_seconds"]),
            "北仓守点 S 线（%.0f）比站圈时限（%.0f）长" % [
                float(dhold["par"][0]), float(dhold["hold_seconds"])])
    var oob: Dictionary = Scenarios.lookup(99, 99)
    # 2026-11-04 包一修复后语义变更：表尾电视台是 spec 驱动图，夹回的玩法 3 是
    # spec 派生的真行（突袭），不再落回清剿 —— 这条只钉「夹回表尾且不崩」。
    _ok(int(oob["op"]) == Objectives.RAID and int(oob["mission"]) == Missions.count() - 1,
            "越界（图 99 × 玩法 99）夹回表尾且不崩（落到 %s）" % str(oob["name"]))

    # —— 分数线自己得说得通
    for m in Missions.count():
        for o in Objectives.count():
            var r: Dictionary = Scenarios.lookup(m, o)
            var p: Array = r["par"]
            _ok(float(p[0]) < float(p[1]) and float(p[1]) < float(p[2]),
                    "%s 的 S<A<B（%s）" % [str(r["name"]), str(p)])
    var hold: Dictionary = Scenarios.lookup(0, Objectives.HOLD)
    var raid: Dictionary = Scenarios.lookup(0, Objectives.RAID)
    _ok(float(hold["par"][0]) > float(hold["hold_seconds"]),
            "守点 S 线（%.0fs）比站圈时限（%.0fs）长，否则那条线谁也不可能碰到" % [
                float(hold["par"][0]), float(hold["hold_seconds"])])
    _ok(float(raid["par"][2]) < float(raid["fuse"]),
            "突袭 B 线（%.0fs）短于引信（%.0fs），否则 B/C 两档是张够不着的假分数表" % [
                float(raid["par"][2]), float(raid["fuse"])])
    var resc: Dictionary = Scenarios.lookup(0, Objectives.RESCUE)
    _ok(float(resc["par"][0]) > 48.0,
            "解救 S 线（%.0fs）高于探针实测的理想路程下限 48.6s（再低就没人拿得到 S）" % float(resc["par"][0]))

    # —— 难度缩放：标准档逐字等于表里写的数（与 V3.3「标准档是契约」同一条纪律）
    var w: Array = hold["waves"]
    _ok(w.size() == 5, "守点波次表 5 波（实际 %d）" % w.size())
    var std := Scenarios.scaled_waves(w, GameState.DIFF_PLAN[GameState.DIFF_STANDARD])
    var same: bool = std.size() == w.size()
    for i in w.size():
        if int(std[i]["count"]) != int(w[i]["count"]) or float(std[i]["at"]) != float(w[i]["at"]):
            same = false
    _ok(same, "标准档波次表逐字等于行动表里写的那份")
    var night := Scenarios.scaled_waves(w, GameState.DIFF_PLAN[GameState.DIFF_NIGHTMARE])
    var hard := Scenarios.scaled_waves(w, GameState.DIFF_PLAN[GameState.DIFF_HARD])
    var t_std: int = 0
    var t_hard: int = 0
    var t_night: int = 0
    for i in w.size():
        t_std += int(std[i]["count"])
        t_hard += int(hard[i]["count"])
        t_night += int(night[i]["count"])
    _ok(t_std < t_hard and t_hard < t_night,
            "增援总量随难度递增：标准 %d < 硬核 %d < 噩梦 %d" % [t_std, t_hard, t_night])
    _ok(t_std >= 10, "标准档增援总量 %d 人，守点局真的有『一直有人来』" % t_std)

    # —— 开局人数：清剿逐字等于难度表；守点一半；突袭四分之三
    var d: Dictionary = GameState.diff_cfg()
    _ok(Scenarios.initial_plan(d, 0, Objectives.SWEEP) == d, "清剿行的开局排布逐字等于 DIFF_PLAN[标准]")
    var ph := Scenarios.initial_plan(d, 0, Objectives.HOLD)
    _ok(int(ph["enemies"]) == 6, "守点局开局 12×0.5＝6 人（实际 %d）" % int(ph["enemies"]))
    _ok(int(ph["enemies"]) + t_std > int(d["enemies"]),
            "守点局总人数（开局 %d ＋增援 %d）比清剿的 %d 多 —— 压力是真加出来的，不是换了个说法" % [
                int(ph["enemies"]), t_std, int(d["enemies"])])
    _ok(int(Scenarios.initial_plan(d, 0, Objectives.RAID)["enemies"]) == 9, "突袭局开局 12×0.75＝9 人")

    # —— 判据纯函数：正反各问一遍
    _ok(Objectives.sweep_done(12, 12) and not Objectives.sweep_done(11, 12), "清剿判据：满员收工、差一个不收")
    _ok(not Objectives.sweep_done(0, 0), "反证：空场不算胜（否则开局没人可处理就直接收工）")
    _ok(Objectives.rescue_done(2, 2) and not Objectives.rescue_done(1, 2), "解救判据：送到人数说了算")
    _ok(not Objectives.rescue_done(0, 0), "反证：没人要送时解救不算胜")
    _ok(Objectives.hold_done(90.0, 90.0) and not Objectives.hold_done(89.9, 90.0), "守点判据：到点才收")
    _ok(Objectives.raid_done(true, 3, 3), "突袭判据：拆了就收工")
    _ok(Objectives.raid_done(true, 0, 3), "反证口径更新：物证一件没收也收工（物证选收，2026-11-01）")
    _ok(not Objectives.raid_done(false, 3, 3), "反证：装置还在读秒不收工")
    _ok(Objectives.is_complete(Objectives.HOLD, {"held": 90.0, "hold_seconds": 90.0}),
            "统一入口 is_complete 与各条判据一致")
    _ok(not Objectives.is_complete(7, {}), "未知玩法编号不判收工（match 落到默认分支）")
    # 圈内外只按水平距离：站在二楼客厅正上方不该算守住了客厅
    _ok(not Objectives.inside_zone(Vector3(-5.8, 3.3, 0.2), Vector3(-5.75, 0.1, 0.0), 3.2),
            "跨层不算圈内（二楼站在客厅正上方）")
    _ok(Objectives.inside_zone(Vector3(-4.0, 0.9, 1.5), Vector3(-5.75, 0.1, 0.0), 3.2),
            "同层偏移算圈内")
    _ok(not Objectives.inside_zone(Vector3(0.0, 0.1, 13.0), Vector3(-5.75, 0.1, 0.0), 3.2), "圈外算圈外")
    _ok(Objectives.leash_ok(Vector3(0, 0, 0), Vector3(7.5, 0, 0), 8.0), "牵引 7.5m：他跟得上")
    _ok(not Objectives.leash_ok(Vector3(0, 0, 0), Vector3(8.5, 0, 0), 8.0), "反证：8.5m 外他停下等你")
    var pp := Vector3.ZERO
    var fwd := Vector3(0, 0, -1)        # 玩家面向 -Z（Godot 的"前"是 -Z），所以 +Z 那边才是背后
    _ok(Objectives.ingress_ok(Vector3(0, 0, 14), pp, fwd, 12.0, 0.30), "背后 14m 合格")
    _ok(not Objectives.ingress_ok(Vector3(0, 0, -11), pp, fwd, 12.0, 0.30), "反证：正前方 11m 太近，不许当面刷人")
    _ok(not Objectives.ingress_ok(Vector3(0, 0, -20), pp, fwd, 12.0, 0.30), "反证：正前方 20m 虽远但在视野锥里，不许刷")
    _ok(Objectives.ingress_ok(Vector3(18, 0, 18), pp, fwd, 12.0, 0.30), "侧后方 25m 合格")
    _ok(not Objectives.ingress_ok(Vector3(0, 0, 9), pp, fwd, 12.0, 0.30), "反证：背后但只有 9m，照样太近")
    _ok(Objectives.defuse_done(3.0, 3.0) and not Objectives.defuse_done(2.9, 3.0), "拆弹 3.0s 是真门槛")
    _ok(not Objectives.defuse_done(9.9, 0.0), "反证：门槛填成 0 秒不算拆过")
    _ok(Objectives.wave_due(16.0, 16.0) and not Objectives.wave_due(15.9, 16.0), "波次到点用 >= 判定")

    # —— 场上台本：非清剿行必须带播报，清剿行一条都不许有；句子短到不会在右侧那行折行
    for m2 in Missions.count():
        for o2 in Objectives.count():
            var r2: Dictionary = Scenarios.lookup(m2, o2)
            var bt: Dictionary = r2.get("beats", {})
            if int(r2["op"]) == Objectives.SWEEP:
                _ok(bt.is_empty(), "%s 不带场上播报（那一局的播报与接系统之前逐字相同）" % str(r2["name"]))
                continue
            # spec 驱动图（教学楼/电视台）的 lookup 行是派生记账行：台本只活在
            # builder 的 configure_scenario 里（进场景后的导演行由它出，台本在那边验）。
            # 这里只钉派生行如实报自己的玩法，不许再悄悄落回清剿（2026-11-04 包一）。
            if Missions.at(m2).has("spec"):
                _ok(int(r2["op"]) == o2, "%s 是 spec 派生行，如实报玩法（op=%d）" % [str(r2["name"]), int(r2["op"])])
                continue
            _ok(not bt.is_empty(), "%s 带了 %d 句场上播报" % [str(r2["name"]), bt.size()])
            for k in bt:
                var s := str(bt[k])
                _ok(s.length() <= 30, "%s 的播报「%s」%d 字，右侧那行放得下（上限 30）" % [
                    str(r2["name"]), s, s.length()])

    # —— 平铺列表：每张图至少一行清剿，别墅多出三种玩法
    # 结构式判据（不是写死的数）：每张图一条合成的清剿行 ＋ 行动表里为该图登记的每一行
    # P1 主菜单聚焦：menu_list 只含首屏可见图（menu_hidden 的 WIP 图收进实验室），
    # 故按可见图数 menu_missions().size() 计，而非全表 Missions.count()。
    var visible_maps: int = Missions.menu_missions().size()
    var expect_menu: int = visible_maps + Scenarios.row_count()
    _ok(Scenarios.menu_count() == expect_menu,
            "行动表平铺 %d 个 ＝ 每张可见图一条清剿(%d) ＋ 排上的新玩法(%d)" % [
                Scenarios.menu_count(), visible_maps, Scenarios.row_count()])
    _ok(Scenarios.row_count() >= 5, "至少 5 行非清剿玩法（别墅 3 ＋ 北仓 2，实际 %d）" % Scenarios.row_count())
    _ok(int(Scenarios.menu_at(0)["op"]) == Objectives.SWEEP and int(Scenarios.menu_at(0)["mission"]) == 0,
            "平铺 0 号＝别墅·清剿（默认局不能变）")
    _ok(Scenarios.menu_index(0, Objectives.HOLD) == 2, "别墅·守点在列表第 3 格")
    var last_visible: int = int(Missions.menu_missions()[-1])
    _ok(int(Scenarios.menu_at(99)["mission"]) == last_visible, "越界编号夹到表尾（末位可见图）")


# ============================================================
#  第二段：解救 —— 人质真的会走，而且只在你身边才走
# ============================================================

func _tick_rescue(which: String = "别墅") -> void:
    print("[OPS] ==== %s · 解救局 ====" % which)
    var row: Dictionary = _director.row
    var ex: Vector3 = row["exfil"]["center"]
    _ok(int(_director.op) == Objectives.RESCUE, "这一局的玩法是解救")
    _ok(_director.takes_over_clear_rule(), "解救局接管了收工判据")
    _ok(not (row.get("story", []) as Array).is_empty(), "解救局简报带剧情（%d 句）" % (row.get("story", []) as Array).size())
    var holes := get_tree().get_nodes_in_group("hostages")
    _ok(holes.size() == 2, "场上 2 名人质（实际 %d）" % holes.size())
    var mc := _marker_counts()
    _ok(int(mc[0]) >= 1 and int(mc[1]) >= 1,
            "撤离点的地标真画出来了（圈 %d 个、光柱 %d 根）—— 看不见的地标等于没有地标" % [int(mc[0]), int(mc[1])])
    var pl := _player()
    if pl == null or holes.size() < 2:
        _ok(false, "解救局缺玩家或人质，这一段跑不动")
        return
    _ok(_gm.enemy_total > 0, "解救局照常布了 %d 名嫌犯（这局不打满全屋，但人还在）" % int(_gm.enemy_total))

    var h0 := holes[0] as Node3D
    holes[0].call("rescue")
    _ok(bool(holes[0].get("evacuating")), "割带之后导演把他派去撤离点（evacuating 为真）")
    _nudge(pl, Vector3(h0.global_position.x + 20.0, 0.15, h0.global_position.z))
    var origin: Vector3 = h0.global_position
    for i in 120:
        await get_tree().physics_frame
    _ok(h0.global_position.distance_to(origin) < 0.5,
            "玩家在 20m 外时他原地等（挪了 %.2fm，该 <0.5m）" % h0.global_position.distance_to(origin))
    _ok(not bool(holes[0].get("evacuated")), "还没送到")

    # 归因结论（2026-10-12）：他卡在 (-7.4,-2.6)、路径存在（47 点、末点差 0.00m）、推门 0 次
    # —— 因为挡他的那道门**锁着**：`level_builder.gd:1035` 客厅→储藏室那道 `locked=true`，
    # 而 `hostage.gd:159` 明确跳过 locked 门（注释：上锁的门他开不了，那是玩家的事）。
    # 被测没错，是夹具缺了前置：要测"玩家带着他走"，得先把玩家该做的那件事做掉。
    var unlocked := 0
    for n in get_tree().get_nodes_in_group("doors"):
        var d := n as Door
        if d != null and d.is_locked() and d.global_position.distance_to(h0.global_position) < 3.2:
            d.set("locked", false)
            d.swing_open(h0.global_position)
            unlocked += 1
    _ok(unlocked >= 1, "护送之前先把挡在他那道锁门开了（开了 %d 扇）—— 人质不会开锁，这是玩家的活" % unlocked)

    for i in 240:
        # 落点从"人质东侧 1.5m"改成"沿路线在他身后 2m"：牵引只要求 8m 内，摆在他正前方
        # 等于夹具站在他要走的路上。**这不是本次红的原因**（改成身后仍然 1.8m，见下面的归因），
        # 但它会让"最近嫌犯"这类现场读数混进玩家自己，所以留着这个改法。
        var behind := (h0.global_position - Vector3(ex.x, h0.global_position.y, ex.z)).normalized()
        _nudge(pl, h0.global_position + behind * 2.0)
        await get_tree().physics_frame
    var moved := h0.global_position.distance_to(origin)
    # 现场打印（2026-10-12 据守改造这一轮加的）：这一条从"走 3m+"掉到 1.8m，
    # 而方向是对的、最后也确实走进了撤离圈 —— 形状像"被挡住"而不是"没在走"。
    # 据守之后人会**站在原地不动**，以前他走开了就不会挡道，所以先把"贴身的是谁"量出来。
    var nearest_foe := 99.0
    var nearest_who := "-"
    for e in get_tree().get_nodes_in_group("enemies"):
        var en := e as Node3D
        if en == null:
            continue
        var d := en.global_position.distance_to(h0.global_position)
        if d < nearest_foe:
            nearest_foe = d
            nearest_who = "%s 姿态%s 状态%d" % [String(en.name), String((e as Enemy).behavior),
                int((e as Enemy).state)]
    # 归因要用被测自己的账，不是我猜的：hostage.gd 里 `卡住 1.2s` 就 stuck_events += 1，
    # 然后 _push_a_door() 失败才 _sidestep()（hostage.gd:120-128）。
    # 这两个数一分开，"卡在门上"和"卡在墙上"就是两件事。
    var leash_msg := "玩家贴身带了他 4 秒，他真走了 %.1fm（他那一档 1.55 m/s）｜最近嫌犯 %.2fm：%s｜卡住 %d 次｜推门 %d 次｜他在 %s｜离撤离点 %.1fm"
    # 再往下一层：卡住 2 次而推门 0 次，说明挡他的不是门板，是几何或**根本没有路**。
    # 用被测自己那张导航图问一遍（optimize=false + 逐点比终点，与 verify.gd 同一把尺子）：
    # 他脚下在不在导航面上、从这里到撤离点走不走得到。走不到就是地图缺陷，不是牵引逻辑的错。
    var nav_map: RID = _main.get_world_3d().navigation_map
    var hole_pos: Vector3 = h0.global_position
    var snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, hole_pos)
    var to_exfil: Vector3 = Vector3(ex.x, hole_pos.y, ex.z)
    var snap2: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, to_exfil)
    var route := NavigationServer3D.map_get_path(nav_map, snap, snap2, false)
    var route_gap := 999.0
    if route.size() >= 2:
        route_gap = (route[route.size() - 1] as Vector3).distance_to(snap2)
    _ok(moved > 3.0, leash_msg % [moved, nearest_foe, nearest_who,
        int(h0.get("stuck_events")), int(h0.get("door_pushes")),
        "(%.1f, %.1f, %.1f) 吸附偏 %.2fm" % [hole_pos.x, hole_pos.y, hole_pos.z, snap.distance_to(hole_pos)],
        hole_pos.distance_to(ex)])
    _ok(snap.distance_to(hole_pos) <= 0.9 and route_gap <= 1.2,
        "他站的这块地本身走得到撤离点（吸附偏 %.2fm、路径末点差 %.2fm、折线 %d 点）" % [
            snap.distance_to(hole_pos), route_gap, route.size()])
    var closer := origin.distance_to(ex) - h0.global_position.distance_to(ex)
    _ok(closer > 1.0, "而且走的方向是撤离点（离它近了 %.1fm）" % closer)

    h0.global_position = ex + Vector3(1.6, 0.0, 1.6)
    for i in 400:
        _nudge(pl, h0.global_position + Vector3(1.2, 0.0, 0.0))
        await get_tree().physics_frame
        if _evac_seen >= 1:
            break
    _ok(_evac_seen >= 1, "走进撤离圈之后报了 hostage_evacuated（收到 %d 次）" % _evac_seen)
    _ok(int(_director.evacuated) >= 1, "导演计到 %d 人送到" % int(_director.evacuated))
    _ok(_beats.size() >= 2, "场上播报按事件发了 %d 句（割带一句、送到一句）：%s" % [_beats.size(), str(_beats)])
    _ok(not _director.is_complete(), "反证：只送到 1 / 2 还不算收工")

    holes[1].call("rescue")
    var h1 := holes[1] as Node3D
    h1.global_position = ex + Vector3(-1.6, 0.0, 1.6)
    for i in 400:
        _nudge(pl, h1.global_position + Vector3(1.2, 0.0, 0.0))
        await get_tree().physics_frame
        if _evac_seen >= 2:
            break
    _ok(_evac_seen >= 2, "第二人也送到（累计 %d）" % _evac_seen)
    _ok(bool(_director.is_complete()), "两人都送到 → 解救判据判这一局收工")
    for i in 200:
        await get_tree().physics_frame
        if not bool(_gm.is_running) and not bool(_gm._pending_win):
            break
    _ok(not bool(_gm.is_running), "导演把收工报给了 GameManager（计时停在 %.1fs）" % float(_gm.elapsed))


# ============================================================
#  第三段：守点 —— 圈内才走表 + 增援真的进得来
# ============================================================

func _tick_hold(which: String = "别墅") -> void:
    print("[OPS] ==== %s · 守点局 ====" % which)
    var row: Dictionary = _director.row
    var z: Dictionary = row["hold"]
    var center: Vector3 = z["center"]
    var pl := _player()
    _ok(int(_director.op) == Objectives.HOLD, "这一局的玩法是守点")
    var hc := _marker_counts()
    _ok(int(hc[0]) >= 1, "守圈环真画出来了（圈 %d 个）" % int(hc[0]))
    _ok(_director.takes_over_clear_rule(), "守点局接管了收工判据")
    _ok(int(_gm.enemy_total) == 6, "守点局开局只布 6 人（实际 %d）" % int(_gm.enemy_total))
    if pl == null:
        _ok(false, "守点局找不到玩家")
        return
    _nudge(pl, Vector3(0.0, 0.15, 13.2))
    var h_out := float(_director.held)
    for i in 120:
        _nudge(pl, Vector3(0.0, 0.15, 13.2))
        await get_tree().physics_frame
    _ok(absf(float(_director.held) - h_out) < 0.05,
            "站在圈外 2 秒表不走（%.3f → %.3f）" % [h_out, float(_director.held)])
    _ok(not _director.is_complete(), "圈外不算收工")
    _ok(String(_director.objective_line()).contains("守"), "HUD 目标行由导演给（%s）" % String(_director.objective_line()))
    # 简报抬头必须说这一局的目标。这里曾经直接用任务的 brief_head，
    # 于是守点局第一行写着「清除别墅内全部敌人」—— 屏幕上教的是另一种打法，headless 一行都看不出来
    var hud = _main.get("hud")
    var bt := "" if hud == null else str(hud.get("_briefing").text)
    _ok(bt.contains(str(row["brief_head"])), "简报第一行是这一局的行动抬头")
    _ok(not bt.contains("清除别墅内全部敌人"), "守点局简报里没有清剿那句抬头（当前：%s…）" % bt.left(40))
    _ok(bt.contains("站") or bt.contains("带") or bt.contains("拆") or bt.contains("守"),
            "简报里能读到『怎么才算打完』那句话")

    var h_in := float(_director.held)
    for i in 120:
        _nudge(pl, center)
        await get_tree().physics_frame
    var gained := float(_director.held) - h_in
    _ok(gained > 1.0, "站进客厅 2 秒，表走了 %.2fs" % gained)
    _ok(bool(_director._zone_inside), "导演认定玩家在圈内（圈心 %s 半径 %.1fm）" % [str(center), float(z["radius"])])

    var rein: Node = _director.rein_ref()
    _ok(rein != null, "守点局挂了增援生成器")
    if rein != null:
        # 波次表第一波在 16s，所以这一等要等到 24s：等 10 秒然后怪"没增援"是测试的问题，不是玩法的问题
        for i in 1440:
            _nudge(pl, center)
            await get_tree().physics_frame
            if _rein_seen >= 3:
                break
        _ok(_rein_seen >= 2, "开局 24 秒内进来 %d 名增援（第一波写在 16s）" % _rein_seen)
        _ok(int(_gm.enemy_total) > 6, "增援计入 enemy_total（现在 %d）" % int(_gm.enemy_total))
        _ok(int(rein.get("spawned")) == _rein_seen, "生成器自己数的与事件收到的对得上（%d / %d）" % [
            int(rein.get("spawned")), _rein_seen])
        var alive := 0
        for e in get_tree().get_nodes_in_group("enemies"):
            if e.get("state") != null and int(e.get("state")) != 7:
                alive += 1
        _ok(alive <= int(GameState.diff_cfg()["enemies"]) + 2,
                "场上活人 %d 名，没突破这一档清剿局的人数上限（顺延而不是叠加）" % alive)
        var bad := 0
        for ing in row["ingress"]:
            var at: Vector3 = ing
            var closest := NavigationServer3D.map_get_closest_point(_main.get_world_3d().navigation_map, at)
            if closest.distance_to(at) > 0.9:
                bad += 1
        _ok(bad == 0, "五个增援入口全贴在导航面上（不在网上的 %d 个）" % bad)
        # 行为账：量**生成器真放进来的那批人**，而且让玩家就站在圈里。
        # 前两版都在测自己造的东西：v1 每格手搓一个敌人给 8 秒（同一格跑出 1.9/2.2/5.5m，阈值卡在带里）；
        # v2 为了去掉"看见玩家就停下开枪"的混淆把玩家挪到地下室 —— 但那件事恰恰是玩法要的：
        # 增援进屋、看见你、压上来。把它去掉，测的就不再是这一局。
        # 现在等波次真发完人，再逐个问：进屋了吗（落在 Rooms 的哪一间）、离圈心多远、在不在打仗。
        var ids: Array = rein.get("spawned_ids")
        for i in 2400:
            _nudge(pl, center)
            await get_tree().physics_frame
            if ids.size() >= 5:
                break
        # 再给 10 秒整理时间：波次是踩着点来的，`ids.size() >= 5` 那一刻最后一名往往刚落地，
        # 拿"进没进屋"去问一个还没开始走的人，量的是时序不是玩法（实测就这么红过一次：6 名里 2 名还站在入口坐标上）。
        for i in 600:
            _nudge(pl, center)
            await get_tree().physics_frame
        var tried := 0
        var inside := 0
        var near := 0
        var engaged := 0
        # 样本固定取前五名：波次是踩点来的，第六名常常刚落地还没起步，
        # 样本数跟着秒表摆会让阈值失去意义（实测就这么红过一次：6 名里 2 名还站在入口坐标上）
        for id in ids:
            if tried >= 5:
                break
            var n := instance_from_id(id) as Node3D
            if n == null or not is_instance_valid(n):
                continue
            var d := n.global_position.distance_to(center)
            # 水平距离才是玩法认的那一条（Objectives.inside_zone 算 XZ 并带层高门槛），
            # 三维距离会把"隔一层楼板"混进来；房间名也不能直接信 Rooms.room_at ——
            # 那张 AABB 表是故意允许重叠、按表序取第一个命中（为了遮挡剔除），
            # 地下一层的 y 区间上沿正好压到 0.1，所以站在客厅地板上的 y=0.1 会被读成「地下大厅」。
            var flat := Vector2(n.global_position.x - center.x, n.global_position.z - center.z).length()
            var st := int(n.get("state"))
            var floor := "地下" if n.global_position.y < -1.0 else ("二层" if n.global_position.y > 2.0 else "一层")
            var room := Rooms.room_at(n.global_position)
            tried += 1
            if floor == "一层":
                inside += 1
            if flat <= float(z["radius"]) + 6.0:
                near += 1
            if st == 2 or st == 3 or st == 4:      # ALERT / COMBAT / SEARCH ＝ 在打或在读
                engaged += 1
            print("       增援 #%d：%s、水平离圈心 %.1fm（三维 %.1fm）、y=%.2f、%s、状态 %d" % [
                tried, floor, flat, d, n.global_position.y,
                ("在「" + room + "」" if room != "" else "屋外/未归属"), st])
        print("       增援现场汇总：取样 %d 人、%d 人站在一层、%d 人压到圈附近(水平≤%.1fm)、%d 人处在戒备／交战／搜索" % [
            tried, inside, near, float(z["radius"]) + 6.0, engaged])
        _ok(tried >= 5, "行为账样本数：生成器真放进来并取样 %d 人（第一波写在 16s）" % tried)
        # 阈值写成"最多一名还在路上"而不是"全部进屋"：踹门、被同伴堵在门口、绕一层楼都是真行为，
        # 要求 5/5 会把这些正常耗时读成红项
        _ok(inside >= tried - 1, "%d / %d 名增援进了这层楼（守点局要守的是进屋的人，不是屋外站着的人）" % [
            inside, tried])
        _ok(near >= tried - 2, "%d / %d 名增援压到守圈附近（水平≤%.1fm）" % [
            near, tried, float(z["radius"]) + 6.0])
        _ok(_beats.size() >= 2, "守点局的播报跟着战况走了 %d 句（第一波／过半／末波／最后三十秒）：%s" % [
            _beats.size(), str(_beats)])
        # 「他们到底找不找得到站在圈里的你」这条**不写成断言**：headless 里这个玩家不会动、
        # 不会开枪、也不会探头，视线一断增援的戒备就过期退回巡逻 —— 两轮实测 0/5 与 4/5 都出现过，
        # 差的是"玩家有没有被看见"，而那正是制作人在窗口里判的事。打印留着当现场。
    _director.held = float(row["hold_seconds"]) - 0.2
    _ok(not Objectives.hold_done(float(_director.held), float(row["hold_seconds"])),
            "反证：差 0.2 秒不算收工（%.1f / %.0f）" % [float(_director.held), float(row["hold_seconds"])])
    _director.held = float(row["hold_seconds"])
    for i in 90:
        _nudge(pl, center)
        await get_tree().physics_frame
    _ok(not bool(_gm.is_running) or bool(_gm._pending_win), "站满时限之后这一局收工")


## 把活人挪走：拆弹那一段要问的是"这套交互成不成立"，不是"书房里能不能活"。
## 为什么挪敌人而不给玩家开无敌：玩家的 is_dead 牵扯相机、输入与结算路径，
## 伪造它等于把这一段测的东西换掉；挪敌人只换掉无关变量。
func _evacuate_foes(away: Vector3) -> int:
    var n := 0
    for e in get_tree().get_nodes_in_group("enemies"):
        var en := e as Node3D
        if en != null and en.get("state") != null and int(en.get("state")) != 7:
            en.global_position = away
            n += 1
    return n


# ============================================================
#  第四段：突袭 —— 读秒、拆得掉、起爆那条失败分支
# ============================================================

func _tick_raid() -> void:
    print("[OPS] ==== 突袭局·拆弹 ====")
    var row: Dictionary = _director.row
    _ok(int(_director.op) == Objectives.RAID, "这一局的玩法是突袭")
    _ok(int(_gm.enemy_total) == 9, "突袭局开局布 9 人（实际 %d）" % int(_gm.enemy_total))
    var charges := get_tree().get_nodes_in_group("charges")
    _ok(charges.size() == 1, "场上挂了 1 枚装置（实际 %d）" % charges.size())
    if charges.is_empty():
        _ok(false, "突袭局没有装置，这一段跑不动")
        return
    var c = charges[0]
    var at: Vector3 = (c as Node3D).global_position
    # 装置不能压着人质：逐个候选点位量一遍（表里那个点位就是按这条推出来的，不是记下来的）。
    # 人质候选表从**本局那张图的构建器**上取，不写死别墅 —— 突袭以后铺到别的图时这条才仍然算数。
    # 人质候选表按本局这张图取（写死 LB 的话，突袭铺到北仓那天这条就成了"拿别墅的表量北仓的装置"）
    var spots: Array = Depot.HOSTAGE_SPOTS if int(GameState.mission) == 1 else LB.HOSTAGE_SPOTS
    var min_d := 999.0
    for grp in spots:
        for cand in (grp as Array):
            min_d = minf(min_d, Vector2((cand as Vector3).x - at.x, (cand as Vector3).z - at.z).length())
    _ok(min_d >= 2.0, "装置离%d个人质候选点位最近 %.2fm（≥2.0m：起爆不该把要救的人一起带走）" % [
        spots.size() * 3, min_d])
    var f0 := float(c.get("fuse_left"))
    for i in 120:
        await get_tree().physics_frame
    var f1 := float(c.get("fuse_left"))
    _ok(f1 < f0 - 1.0, "两秒过去引信从 %.1f 走到 %.1f" % [f0, f1])
    _ok(absf(f0 - float(row["fuse"])) < 1.0, "引信长度取自行动表（表 %.0fs / 现场 %.1fs）" % [
        float(row["fuse"]), f0])
    var pl := _player()
    if pl == null:
        _ok(false, "突袭局找不到玩家")
        return
    var moved_foes := _evacuate_foes(at + Vector3(70.0, 0.0, 70.0))
    _ok(moved_foes > 0, "拆弹段先把 %d 名活人挪出书房（这段测交互，不测生存）" % moved_foes)
    await get_tree().physics_frame
    # 反证：6m 外按住 F 拆不动
    Input.action_press("interact")
    for i in 180:
        _nudge(pl, at + Vector3(6.0, 0.0, 0.0), at)
        await get_tree().physics_frame
    Input.action_release("interact")
    _ok(float(c.get("defuse_timer")) < 0.05 and int(c.get("phase")) == 1,
            "反证：6m 外按住 F 拆不动（累计进度 %.2f、相位 %d）" % [float(c.get("defuse_timer")), int(c.get("phase"))])
    # 真拆：站到跟前、准心压上去、按住
    Input.action_press("interact")
    var saw_aimed := false
    var died := false
    for i in 400:
        _nudge(pl, at + Vector3(0.9, 0.0, 0.0), at + Vector3.UP * 0.15)
        await get_tree().physics_frame
        if bool(c.get("aimed")):
            saw_aimed = true
        if bool(pl.get("is_dead")):
            died = true
        if int(c.get("phase")) == 2:
            break
    Input.action_release("interact")
    print("       拆弹现场：aimed 出现＝%s、defuse_timer=%.2f、玩家阵亡＝%s" % [
        str(saw_aimed), float(c.get("defuse_timer")), str(died)])
    _ok(saw_aimed, "站到位之后装置认出了准心（aimed 至少有一帧为真）")
    _ok(_defused_seen == 1, "按住 3 秒之后装置被拆掉（charge_defused 报了 %d 次）" % _defused_seen)
    _ok(bool(_director.defused), "导演记下了拆弹")
    _ok(_beats.has(String(Scenarios.lookup(0, Objectives.RAID).get("beats", {}).get("defused", ""))),
            "拆掉之后播了那句收尾（当前播报：%s）" % str(_beats))
    _ok(int(c.get("phase")) == 2, "装置相位变成 DEFUSED")
    var f_after := float(c.get("fuse_left"))
    for i in 120:
        await get_tree().physics_frame
    _ok(absf(float(c.get("fuse_left")) - f_after) < 0.001, "拆完之后读秒停住（%.1f 不动）" % f_after)
    _ok(_explosion_seen == 0, "拆掉不该起爆（爆炸事件 %d 次）" % _explosion_seen)
    # 收工只认拆弹：物证一件没收也不挡（物证选收，2026-11-01 口径）
    _director.defused = true
    _gm.evidence_taken = 0
    _gm.evidence_total = 3
    _ok(bool(_director.is_complete()), "拆了弹就收工 —— 物证一件没收也不挡")
    _director.defused = false
    _ok(not bool(_director.is_complete()), "反证：装置没拆，物证收齐也不收工")
    _director.defused = true


func _tick_detonate() -> void:
    print("[OPS] ==== 突袭局·起爆 ====")
    var charges := get_tree().get_nodes_in_group("charges")
    if charges.is_empty():
        _ok(false, "起爆段场上没有装置")
        return
    var c = charges[0]
    _gm.evidence_taken = 99                 # 把"证没收齐"排掉，让失败只因引信走完
    (c as Node3D).global_position = Vector3(0.0, 60.0, 0.0)   # 抬到半空：炸不到人，只验失败分支
    c.set("fuse_left", 2.0)
    for i in 400:
        await get_tree().physics_frame
        if _detonated_seen >= 1:
            break
    _ok(_detonated_seen == 1, "引信走完报了 charge_detonated（%d 次）" % _detonated_seen)
    # 结构性证据：装置引爆是"生成一枚破片雷"，不是自己另写一套爆炸伤害 ——
    # 这条比事件计数更硬，因为它不问时序，只问"那玩意儿到底是被谁炸的"
    var frags := 0
    var fuse_min := 99.0
    for n in _main.get_children():
        var s = n.get("script")
        if s != null and String(s.resource_path).ends_with("weapons/throwable.gd"):
            frags += 1
            fuse_min = minf(fuse_min, float(n.get("_fuse")))
    _ok(frags >= 1, "起爆生成的是 Throwable 本体（场上 %d 枚，引信最短 %.2fs）" % [frags, fuse_min])
    _ok(fuse_min < 1.0, "那枚雷的引信被压成即时起爆（%.2fs），不是默认那 2.1s" % fuse_min)
    # 事件证据：爆炸事件走的是同一条 EventBus.explosion（致盲 / HUD / 音效都挂在它上面）。
    # 要等几帧：charge_detonated 与 Throwable 起爆不是同一瞬间，前者只负责"这局砸了"
    for i in 240:
        await get_tree().physics_frame
        if _explosion_seen >= 1:
            break
    _ok(_explosion_seen >= 1, "起爆走到 Throwable 那条唯一爆炸路径（爆炸事件 %d 次）" % _explosion_seen)
    for i: int in range(300):
        await get_tree().physics_frame
        if not bool(_gm.is_running) and not bool(_gm._pending_win) and not bool(_gm._pending_lose):
            break
    _ok(not bool(_gm.is_running), "起爆之后这一局结束")


## 地标网格：撤离圈／守圈环／光柱是不是真挂上了。
## 这条是被迫加的：TorusMesh 的属性写成 3.x 的名字（inner / outer / sides）不会报编译错，
## 只在运行时打一条 Invalid assignment 然后**整圈什么都不画**，而所有逻辑断言照旧全绿 ——
## "目标在屏幕上根本看不见"这种事，只能问节点与网格存不存在。
func _marker_counts() -> Array:
    var rings := 0
    var beams := 0
    if _main == null:
        return [0, 0]
    for n in _main.get_children():
        var mi := n as MeshInstance3D
        if mi == null:
            continue
        var me := mi.mesh
        if me is TorusMesh:
            rings += 1
        elif me is CylinderMesh:
            beams += 1
    return [rings, beams]


# ============================================================
#  第五段：清剿契约 —— 这一局必须还是原来那一局
# ============================================================

func _tick_sweep() -> void:
    print("[OPS] ==== 清剿局·契约复核 ====")
    _ok(int(_director.op) == Objectives.SWEEP and int(GameState.mission) == 0, "默认局＝别墅·清剿")
    _ok(not _director.takes_over_clear_rule(), "清剿局由 GameManager 原来那条判据收尾")
    _ok(_director.objective_line() == "", "HUD 目标行还是 hud.gd 自己拼的那一套")
    _ok(int(_gm.enemy_total) == 12, "别墅清剿局 12 名嫌犯（实际 %d）" % int(_gm.enemy_total))
    _ok(int(_gm.hostage_total) == 2, "2 名人质（实际 %d）" % int(_gm.hostage_total))
    _ok(int(_gm.evidence_total) == 3, "3 处物证（实际 %d）" % int(_gm.evidence_total))
    _ok(String(_director.debrief({"won": true})) == "", "清剿局结算屏不追加行动台词（那一局的结算与上一轮逐字相同）")
    _ok(_director.timer_line() == "", "清剿局顶部那一行留给卡车/读秒，不显示别的")
    _ok(_beats.is_empty(), "清剿局一局播了 0 句台本（%s）—— 那一局的电台与接玩法系统之前一样安静" % str(_beats))
    # 击倒/铐走满员才算收工：把 _handled 灌满，看它收工
    for i in 12:
        _gm._handled[i] = true
    for i in 200:
        await get_tree().physics_frame
        if not bool(_gm.is_running):
            break
    _ok(not bool(_gm.is_running), "12 人全部处理完 → 清剿判据收工（这条路径与接系统之前同一段代码）")


# ============================================================
#  记账与收尾
# ============================================================

func _ok(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("  OK   " + label)
    else:
        _errors += 1
        print("  [FAIL] " + label)


func _finish() -> void:
    for k in _back:
        GameState.set(k, _back[k])
    # 存盘也要还回去：op 是持久化字段，测试局一路跑完清剿→解救→守点→突袭，
    # 只改内存不写 cfg 的话，他下次开机直接落在突袭局上（实测污染过一次：cfg 里留下 op=3，
    # 于是主回归读到 9 名嫌犯，红的全是别人那几条老断言）。与主回归收尾那次 save 同一条纪律。
    GameState.save_settings()
    print("[OPS] 断言 %d 项，失败 %d 项" % [_checks, _errors])
    AudioManager.request_quit(_errors)
