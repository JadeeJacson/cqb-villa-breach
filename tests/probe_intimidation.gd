extends Node
## 威慑度量具（第 4 批 4A）—— **这片不改任何行为**，只把审查稿 2.4 的验收口径
## （"背后喊话 ~80%、闪光进门 ~70%、掩体后对峙 ~15%、死硬 ≤5%"）变成能连跑的数。
##
## 为什么先做量具：回归里关于投降的断言全是"这一发之后他举手了"这种单点判据，
## 没有任何一处量过"这类局面下百分之多少的人会崩"。没有分母，改完只能靠看着像 ——
## 而"看着像"正是这批要消灭的东西。
##
## 跑法（**必须场景式启动**，`--script` 不注册 autoload）：
##   cd cqb && ../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/probe_intimidation.tscn
## 末行打印「断言 N 项，失败 M 项」，退出码 = **仪器自检**的失败数。
## 现状数字本身**不判红**：它是基线，不是判据（阈值要等 4B 之后按目标带定）。
##
## 一次跑完一个场景 × 若干名被测，每人一次；被测之间不重叠（同一时刻只有一个人在被观察）。
## 场景 = 一段对"玩家做了什么"的脚本化复刻：喊话走真实的声音事件总线，
## 指着走玩家真实的眼线（`_player_aiming_me()`），闪光走敌人自己的 `_on_explosion`。
##
## **实验室口径，不是整局口径**：玩家被摘出 AI 的视线（`collision_layer = 0`）、
## 被测每场复位（满士气 / 满血 / 没被压制 / 没瞎）并钉在原地。
## 第一版没做这两件事，量出来的是"上一场留下的残值 + 别人枪声混进来的噪声"——
## 同一个人被连试 5 次、士气一路减到 -208，而 `_update_morale` 只在交战态 clamp，
## 不交战的人可以带着负士气站着不动（这一条本身是个发现，见 4A 现状表第 3 列）。
## 所以这张表回答的是"**这几下刺激把人磨到哪**"，不回答"一局真实会抓到几个人"；
## 后者要等 4C 之后拿活体动线账量（`verify_ops` 那一类）。

enum Phase { BOOT, WAIT_LEVEL, NEXT_TARGET, RUN, GAP, REPORT, DONE }

## 每个场景最多观察多久（秒）。16s 够 aim_drain 把 100 磨到 0（12/s）两倍余。
const WATCH := 10.0
## 单帧步长：所有场景按 1/60 的逻辑秒推进（物理帧在 headless 里不均匀，用累加器）
const MAX_TRIALS := 12        # 每个场景 12 人：性格 25/50/25 由固定种子定死，
                              # 概率因此是确定性的 —— 每格数字都能钉成回归判据
                              #（被测之间不重叠由复位保证：举手过的捞回来重新当未戒备）
const MIN_SAMPLES := 4        # 少到这个数，这一行的百分比就没有意义（自检会红）

## 场景表。字段：
##   shouts  喊话时刻（秒）；aim_from 从这一刻起玩家一直指着他的胸口（到观察结束）
##   flash   闪光时刻（炸在他脚边 1.5m）；combat 这一刻把他推进交战态
##   wound   这一刻把他的血打到 20%（重伤残 → 士气上限压到 20）
##   没有 aim_from = 玩家站在同样 4m 处但**准心朝天**：这条是**反证** ——
##   它和 C 只差"被指着"这一件事。C 崩而 E 不崩，才说明掉胆来自那条 22m 眼线，
##   不是距离、不是我在场、也不是他刚被推进交战这档事本身。
const SCENARIOS := [
    {"id": "0 静置（对照：什么都不做）", "aim_from": 99.0, "last_stim": 2.0},
    {"id": "A 背后清房：喊三遍 + 指着", "shouts": [0.5, 3.0, 5.5], "aim_from": 7.0, "last_stim": 7.0},
    {"id": "B 闪光进门：闪一下 + 喊 + 指着", "flash": 0.5, "shouts": [1.0, 3.0], "aim_from": 1.5, "last_stim": 4.5},
    {"id": "C 交战中对峙：只指着不打", "combat": 0.2, "aim_from": 0.5},
    {"id": "D 重伤残 + 指着", "combat": 0.2, "wound": 0.3, "aim_from": 1.0, "last_stim": 4.0},
    {"id": "E 同距离但准心朝天（反证）", "combat": 0.2, "aim_from": 99.0},
]

var _phase := Phase.BOOT
var _t := 0
var _checks := 0
var _errors := 0
var _clock := 0.0
var _sc_i := 0
var _trial := 0
var _rows: Array = []
var _pinned: Enemy = null
var _pinned_at := Vector3.ZERO
var _used := {}     # 本场景已经试过谁（instance_id）：同一个人不能被试两次
var _next_shout := 0
var _did := {"flash": false, "combat": false, "wound": false}
var _aimed_frames := 0
var _combat_frames := 0   # 他在交战态的帧占比：士气只在 _tick_combat 里结算，
                                        # 这一列不报出来，0% 举手就分不清是"没磨动"还是"根本没结算"
var _frames := 0
var _mission_backup: Array = []
var _career_backup: Dictionary = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _bootstrap.call_deferred()


func _bootstrap() -> void:
    print("[PROBE] 威慑度量具 · 现状基线（不改行为）")
    var tree := get_tree()
    get_parent().remove_child(self)
    tree.root.add_child(self)
    _career_backup = GameState.career.duplicate(true)
    _mission_backup = [GameState.difficulty, GameState.level_variant, GameState.mission,
        GameState.with_buddy, GameState.daily_mode]
    GameState.difficulty = GameState.DIFF_STANDARD
    GameState.level_variant = 0
    GameState.mission = 0
    GameState.with_buddy = false
    GameState.daily_mode = false
    GameState.pending_seed = 20261012
    GameState.auto_start = true
    tree.change_scene_to_file("res://scenes/main.tscn")
    tree.create_timer(900.0).timeout.connect(func() -> void:
        print("[PROBE] TIMEOUT，卡在 ", Phase.keys()[_phase])
        # 卡住时要知道卡在哪一步的哪个人身上：帧数不涨 = 树被暂停/没在跑；时钟不涨 = delta 是 0
        print("       [诊断] 场景 %d/%d 第 %d 次，_clock %.2fs，_frames %d，靶子 %s，paused=%s"
            % [_sc_i, SCENARIOS.size(), _trial, _clock, _frames,
                "null" if _pinned == null else String(_pinned.name),
                str(get_tree().is_paused())])
        _errors += 1
        _finish())
    _phase = Phase.WAIT_LEVEL


func _physics_process(delta: float) -> void:
    match _phase:
        Phase.WAIT_LEVEL:
            _t += 1
            if _t > 90:
                _phase = Phase.NEXT_TARGET
        Phase.NEXT_TARGET:
            _pick_next()
        Phase.RUN:
            _tick_trial(delta)
        Phase.GAP:
            _t -= 1
            if _t <= 0:
                _phase = Phase.NEXT_TARGET
        _:
            pass


# ================================================================ 被测与观察

func _player() -> Player:
    var ps := get_tree().get_nodes_in_group("player")
    return null if ps.is_empty() else ps[0] as Player


func _foes() -> Array:
    var out: Array = []
    for n in get_tree().get_nodes_in_group("enemies"):
        var e := n as Enemy
        if e != null and not e.is_dead:
            out.append(e)
    return out


func _sc() -> Dictionary:
    return SCENARIOS[_sc_i]


## 换下一个被测：跳过已经举手/被铐/正在交战的 —— 那都不是"这个局面把他怎么了"。
func _pick_next() -> void:
    if _sc_i >= SCENARIOS.size():
        _report()
        return
    if _trial >= MAX_TRIALS:
        _next_scenario()
        return
    var p := _player()
    if p == null:
        _ok(false, "场上要有玩家（指着这一判据要拿他的眼线）")
        _finish()
        return
    for e in _foes():
        var en := e as Enemy
        if en.state == Enemy.State.DEAD:
            continue          # 死人复活不了；其余状态都由下面的复位拉回未戒备
        if _used.has(en.get_instance_id()):
            continue          # 本场景已经试过他：同一个人不能被算两次分母
        # 4B 量具实测踩过：复位必须发生在"跳过已举手"**之前** —— 上一场景举手了 10 个，
        # 本场景就在残池里凑数（B 4 人 / E 1 人）。复位放在挑选处，每一场都是满员满士气的池子。
        _used[en.get_instance_id()] = true
        _pinned = en
        _pinned_at = en.global_position
        # 复位：不把他清回"满士气、没被压制、没瞎、血满"，量到的就是上一场的残值
        # （第一版就是栽在这儿：同一个人被连试 5 次，士气一路 -40 减到 -208）。
        en.morale = float(Enemy.MORALE["start"])
        en.hp = float(en.get("_hp_max"))
        en.set("_suppression", 0.0)
        en.set("_blind_timer", 0.0)
        # 4B 复位补充：**状态与戒备也一并清回未戒备** —— 4B 量具实测踩过：前面场景的
        # 枪声把后面场景的被测提前打进了 ALERT/交战，"措手不及"从此不成立，
        # A 场景（背后喊话 ~80%）被锁死在 25%。被上一场举了手的也捞回来
        # （不然 E 场景会凑不齐 4 个样本）。C/D 的 combat 刺激会在 0.2s 重新推进交战。
        en.surrendered = false
        if en.has_meta("orig_layer"):
            en.collision_layer = int(en.get_meta("orig_layer"))
        else:
            en.set_meta("orig_layer", int(en.collision_layer))
        en.state = Enemy.State.PATROL
        en.set("alertness", 0.0)
        en.set("_caught_t", 0.0)
        en.set("_friend_down_t", 0.0)
        if en.has_method("_rig_set_pose"):
            en.call("_rig_set_pose", "relaxed")
        _clock = 0.0
        _trial += 1
        _aimed_frames = 0
        _combat_frames = 0
        _frames = 0
        _next_shout = 0
        _did = {"flash": false, "combat": false, "wound": false}
        _phase = Phase.RUN
        print("  ▶ %-30s 第 %d 人：%s id=%d（士气 %.0f / 底线 %.0f）"
            % [String(_sc()["id"]), _trial, String(en.name), en.get_instance_id(), en.morale,
                float(en.get("_morale_floor"))])
        return
    _next_scenario()


func _next_scenario() -> void:
    _pinned = null
    _trial = 0
    _used.clear()
    _sc_i += 1
    _phase = Phase.GAP
    _t = 30


## 每物理帧：钉住被测 → 摆玩家 → 按时钟放刺激 → 看结果。
func _tick_trial(delta: float) -> void:
    var e := _pinned
    var p := _player()
    if e == null or p == null:
        _next_scenario()
        return
    _clock += delta
    _frames += 1
    # 钉住：他是活 AI，不管就顺巡逻线走掉（这条坑记在案），也别让他自己找掩体把弹道挡了
    e.global_position = _pinned_at
    e.velocity = Vector3.ZERO
    e.set("_nav_active", false)
    # "指着"这一维由 aim_from 决定；没到点之前相机得真的朝天 ——
    # 只改 _pitch 不够：那要等玩家自己的 _process 才落到相机上，而我每物理帧直接写相机。
    _place_player(p, e, _clock >= float(_sc().get("aim_from", 99.0)))
    _apply_stimuli(p, e)
    if _frames == 30:
        # 半秒时打一次现场：被指着这一维如果压根没成立，整张表的"指着"列就是假的
        var eye: Vector3 = p.call("eye_position")
        var fw: Vector3 = p.call("eye_forward")
        var want := (e.global_position + Vector3(0, 1.16, 0) - eye).normalized()
        var q := PhysicsRayQueryParameters3D.create(eye, eye + fw * 22.0, 1 | 4 | 8 | 64)
        var hit: Dictionary = e.get_world_3d().direct_space_state.intersect_ray(q)
        print("       [诊断] 离 %.1fm 夹角 %.1f° aiming=%s｜他的 layer %d｜这条眼线打到 %s"
            % [eye.distance_to(e.global_position), rad_to_deg(acos(clampf(fw.dot(want), -1.0, 1.0))),
                str(bool(e.call("_player_aiming_me"))), int(e.collision_layer),
                str(hit.get("collider"))])
    if bool(e.call("_player_aiming_me")):
        _aimed_frames += 1
    if e.state == Enemy.State.COMBAT:
        _combat_frames += 1
    if e.surrendered or e.state == Enemy.State.SURRENDER:
        _record(e, true)
        return
    if e.is_dead or e.state == Enemy.State.DEAD or e.state == Enemy.State.ARRESTED:
        _record(e, false)
        return
    # last_stim：最后一次刺激（+犹豫上限+余量）过后还没举手 = 这个人就是没举手
    # （12 样本 × 6 场景不早退要 10 分钟墙钟，探针自己的看门狗等不起；C/E 例外，跑满 WATCH）
    if _clock >= float(_sc().get("last_stim", WATCH + 1.0)):
        _record(e, false)
        return
    if _clock >= WATCH:
        _record(e, false)


## 玩家摆到被测正前方 4m、脚与被测同高；`aiming=false` 时准心朝天（E 场景就靠这个做反证）。
## 只写 `_yaw`/`_pitch` 不够：那两条要等玩家自己的 `_process` 才落到相机上，
## 而探针是在 `_physics_process` 里读的 —— 第一版就量到"被指着 0%"，因为相机还朝向上帧的方向。
## 所以这里连身体与相机一起摆，并强制刷新一次全局变换。
func _place_player(p: Player, e: Enemy, aiming: bool) -> void:
    var fwd := -e.global_transform.basis.z
    fwd.y = 0.0
    if fwd.length_squared() < 0.01:
        fwd = Vector3(0, 0, -1)
    var feet := e.global_position + fwd.normalized() * 4.0
    feet.y = e.global_position.y
    p.global_position = feet
    p.set("velocity", Vector3.ZERO)
    p.rotation.y = 0.0
    p.force_update_transform()
    # 用玩家**实际**的眼睛位置算朝向，而不是我以为放下他的那个点：
    # CharacterBody3D 被几何顶开的话（25m 那一位就常被墙挤回来），按理想点算的 yaw/pitch
    # 会让相机偏掉几十度 —— 那样 E 的"没被指着"就是靠歪着头做到的，反证不作数。
    var eye0: Vector3 = p.call("eye_position")
    var to := (e.global_position + Vector3(0, 1.16, 0)) - eye0
    var yaw := atan2(-to.x, -to.z)
    var pitch := atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.001))
    p.set("_yaw", yaw)
    p.set("_pitch", pitch if aiming else -1.4)
    p.set("_recoil_yaw", 0.0)
    p.set("_recoil_pitch", 0.0)
    p.set("hp", 100000.0)                 # 别的敌人会还击：别让观察被"玩家先死了"打断
    p.set("is_dead", false)
    p.rotation.y = yaw
    var c: Camera3D = p.get("cam")
    if c != null:
        p.force_update_transform()
        c.rotation.x = pitch if aiming else -1.4
        c.force_update_transform()
    p.collision_layer = 0                 # 摘出 AI 的视线：见文件头"实验室口径"


## 刺激按场景表放。全部走被测/运行时自己的入口，不在探针里另写一套等价判断。
func _apply_stimuli(p: Player, e: Enemy) -> void:
    var sc := _sc()
    var shouts: Array = sc.get("shouts", [])
    while _next_shout < shouts.size() and _clock >= float(shouts[_next_shout]):
        SoundBus.ping(p.global_position, SoundBus.SHOUT, 1.0, p)
        _next_shout += 1
    if sc.has("flash") and not _did.flash and _clock >= float(sc["flash"]):
        _did.flash = true
        e.call("_on_explosion", e.global_position + Vector3(0, 1.2, 0), true)
    if sc.has("combat") and not _did.combat and _clock >= float(sc["combat"]):
        _did.combat = true
        e.call("_enter_combat", false)
    if sc.has("wound") and not _did.wound and _clock >= float(sc["wound"]):
        _did.wound = true
        e.hp = e.get("_hp_max") * 0.2


# ================================================================ 记账

func _record(e: Enemy, gave_up: bool) -> void:
    var floor_v := float(e.get("_morale_floor"))
    var row := {
        "sc": String(_sc()["id"]), "who": String(e.name), "gave": gave_up,
        "t": _clock, "morale": e.morale, "floor": floor_v,
        "below": e.morale <= floor_v and not gave_up,
        "aim_pct": 100.0 * float(_aimed_frames) / maxf(float(_frames), 1.0),
        "combat_pct": 100.0 * float(_combat_frames) / maxf(float(_frames), 1.0),
        "state": int(e.state),
    }
    _rows.append(row)
    print("[REC] %s id=%d gave=%s t=%.2f st=%d mor=%.0f" % [String(row["sc"]).left(1), e.get_instance_id(), str(gave_up), _clock, int(e.state), e.morale])
    _pinned = null
    _phase = Phase.GAP
    _t = 20


func _report() -> void:
    print("")
    print("=== 现状基线（每个场景最多 %d 人；观察上限 %.0fs）===" % [MAX_TRIALS, WATCH])
    print("%-30s %8s %8s %10s %12s %10s %10s" % ["场景", "举手", "样本", "中位耗时", "到线没举手", "被指着%", "在交战%"])
    for sc in SCENARIOS:
        var id := String(sc["id"])
        var got: Array = []
        for r in _rows:
            if String(r["sc"]) == id:
                got.append(r)
        if got.is_empty():
            print("%-30s %8s %8d" % [id, "—", 0])
            continue
        var yes := 0
        var below := 0
        var ts: Array = []
        var aim := 0.0
        var comb := 0.0
        for r in got:
            if bool(r["gave"]):
                yes += 1
                ts.append(float(r["t"]))
            if bool(r["below"]):
                below += 1
            aim += float(r["aim_pct"])
            comb += float(r["combat_pct"])
        ts.sort()
        var med := 0.0
        if not ts.is_empty():
            med = float(ts[ts.size() / 2])
        print("%-30s %5d/%-3d %7.0f%% %9.1fs %12d %9.0f%% %9.0f%%" % [id, yes, got.size(),
            100.0 * yes / got.size(), med, below, aim / got.size(), comb / got.size()])
    print("")
    _check_instrument()
    _finish()


## 仪器自检：这几条红了说明**数字不可信**，不是游戏坏了。
func _check_instrument() -> void:
    print("=== 仪器自检 ===")
    for sc in SCENARIOS:
        var id := String(sc["id"])
        var got: Array = []
        for r in _rows:
            if String(r["sc"]) == id:
                got.append(r)
        _ok(got.size() >= MIN_SAMPLES,
            "%s 样本够（%d 人，下限 %d）" % [id, got.size(), MIN_SAMPLES])
    # 对照组必须一个都不崩：否则掉士气的是别的东西，整张表都白记
    var ctrl_ok := true
    var ctrl_n := 0
    for r in _rows:
        if String(r["sc"]).begins_with("0"):
            ctrl_n += 1
            if bool(r["gave"]):
                ctrl_ok = false
    _ok(ctrl_ok, "对照组（什么都不做）举手 0 人（%d 人）—— 有别的来源在掉士气就说明量具不干净" % ctrl_n)
    # C 必须真的被指着过：aim_drain 没跑，那 50% 就是别的东西磨出来的
    var any_aim := false
    for r in _rows:
        if String(r["sc"]).begins_with("C") and float(r["aim_pct"]) > 50.0:
            any_aim = true
    _ok(any_aim, "C 场景里玩家的眼线确实钉在他身上（被指着帧占比 >50%）")
    # D 在 4B 之后要成立的是另一件事：**不存在 0.5s 内的瞬时举手** ——
    # 血条不再是开关：重伤残只触发遭遇评估，走 HESITATE（≥0.5s 枪口下垂）再跪。
    # wound 时刻取场景表 0.3s；任何 t < 0.3+0.45 的举手都算"血条还是开关"。
    var d_instant := 0
    var d_yes := 0
    for r in _rows:
        if String(r["sc"]).begins_with("D") and bool(r["gave"]):
            d_yes += 1
            if float(r["t"]) < 0.75:
                d_instant += 1
    _ok(d_instant == 0,
        "D 场景没有 0.75s 内的瞬时举手（0/%d）—— 血条不再是开关，举手必过犹豫窗口"
            % [d_yes])
    # E 是反证：楼板挡住了就不该被指着 —— 它证明"掉士气"来自那条射线而不是别的
    var e_blocked := true
    for r in _rows:
        if String(r["sc"]).begins_with("E") and float(r["aim_pct"]) > 5.0:
            e_blocked = false
    _ok(e_blocked, "反证：E 场景（同距离、准心朝天）被指着帧占比 ≤5% —— aim_drain 确实只来自那条眼线")


func _ok(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("  OK   ", label)
    else:
        _errors += 1
        print("[FAIL] ", label)


func _finish() -> void:
    if _phase == Phase.DONE:
        return
    _phase = Phase.DONE
    GameState.career = _career_backup
    if _mission_backup.size() == 5:
        GameState.difficulty = int(_mission_backup[0])
        GameState.level_variant = int(_mission_backup[1])
        GameState.mission = int(_mission_backup[2])
        GameState.with_buddy = bool(_mission_backup[3])
        GameState.daily_mode = bool(_mission_backup[4])
    print("")
    print("=========================================")
    print("断言 %d 项，失败 %d 项" % [_checks, _errors])
    AudioManager.request_quit(_errors)
