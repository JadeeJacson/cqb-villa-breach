extends Node
## 队友小队逻辑探针：收俘 / 就地占区 / 三条遗留缺陷（避让永久关、尸体下沉、反水者隐形）。
##
## 为什么不并进 `verify.gd`：那张是并行热点（这一轮它身上还挂着商场那路 +530 行在制品），
## 而 `probe_achievements.tscn` 已经在仓库里立了「自己的探针自己所有」这条先例。
## 跑法与退出码口径与回归一致（**必须场景式启动**，`--script` 不注册 autoload）：
##   cd cqb && ../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/probe_buddy.tscn
## 末行打印「断言 N 项，失败 M 项」，退出码 = 失败项数。
##
## 三段账：
## ① **口径账**（不建关卡，开机即跑）：`SIGHT_MASK` 含 64 而 `MOVE_MASK` 不含 —— 这是
##    "反水者看得见"与"跪着的人不堵路"两件事唯一的结构依据；以及各条距离/时长旋钮之间的
##    大小关系（占区半径必须小于收俘 leash，否则 F4 这条命令自相矛盾）。
## ② **活体账**（别墅 + 双人小队）：收俘一趟的完整因果（`arrests` 差值**恰好 1**）、
##    leash 反证、玩家正在亲手铐的人他不抢（含松手反证）、反水者不再隐形、
##    "目标刚举手的那一帧不 put 这一枪"的安全门、避让不再永久关、倒地/拉起的开关往返、
##    F4 之后不出圈、尸体不沉到楼板以下。
## ③ **几何账**：`pick_post()` 是静态纯函数，所以能在整张图上按网格扫成密度图，
##    正反两套（选出来的点位必须同时满足圈内 / 同层 / 净空 / 与圆心同侧；
##    圈外无门的格子一个假点位都不许造）。这条是 headless 唯一量得动这类几何的办法。

enum Phase { BOOT, WAIT_LEVEL, NO_CMD, CUFF, SWEEP, REBEL_SYNC, SECTOR_RUN, SECTOR_LEAVE, CORPSE, POST, DONE }

var _phase := Phase.BOOT
var _t := 0
var _checks := 0
var _errors := 0
var _finished := false
var _mission_backup: Array = []
var _career_backup: Dictionary = {}
var _space: PhysicsDirectSpaceState3D = null
var _buddy: Buddy = null
var _pl: Node3D = null
var _fixture: Enemy = null
var _snap_arrests := 0
var _snap_runs := 0
var _max_off := 0.0
var _seen_cuffing := false
var _sector_anchor := Vector3.INF
var _max_in_sector := 0.0
var _rebel_ref: Enemy = null
var _rebel_stage := 0
## 一轮清扫的三个俘虏：leash 内该铐的 / 玩家自己在铐的（应让位）/ leash 外不该带走的
var _mid: Enemy = null
var _near: Enemy = null
var _far: Enemy = null
var _took_cmd := false
var _press_at := -1
var _min_gap := INF


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _check_calibers()
    _bootstrap.call_deferred()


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


func _group(name: String) -> Array[Node]:
    return get_tree().get_nodes_in_group(name)


func _player() -> Node3D:
    var ps := _group("player")
    return ps[0] as Node3D if not ps.is_empty() else null


func _gm() -> Object:
    var sc := get_tree().current_scene
    if sc == null:
        return null
    var gm: Object = sc.get("gm")
    return gm


func _face(who: Node3D, at: Vector3) -> void:
    var to: Vector3 = at - who.global_position
    who.rotation.y = atan2(to.x, to.z) + PI


## 队友的 F4/H 都走 `_unhandled_input`，而 `Input.action_press()` 只改按键状态、**不派发事件**
## （verify.gd 里那条老注释同一个坑）。所以注入真事件，让它按玩家实际按下键的那条路走一遍。
func _act(action: StringName, down: bool) -> void:
    var ev := InputEventAction.new()
    ev.action = String(action)
    ev.pressed = down
    Input.parse_input_event(ev)


## Vector3 打印成两位小数。Godot 4 的 `Vector3.round()` 不接受精度参数（`.round(2)` 直接
## parse error），别再按 Godot 3 的手感写。
func _v(p: Vector3) -> String:
    return "(%.2f, %.2f, %.2f)" % [p.x, p.y, p.z]


## 现场诊断（只打印，不计断言）：`pick_post` 在一个格子上到底为什么选不出点位。
## 红条只说"没选出来"不说"为什么"，而这里每一个拒因都对应一条完全不同的修法。
func _diagnose_post(anchor: Vector3) -> void:
    print("       [诊断] 圆心 ", anchor, " 半径 ", Buddy.SECTOR_R)
    var near := 0
    for n in _group("doors"):
        var d := n as Door
        if d == null:
            continue
        var at := d.opening_center()
        var dy := absf(anchor.y - d.global_position.y)
        var dr := anchor.distance_to(at)
        var side := d.side_of(anchor)
        if dy > 2.0 or dr > Buddy.SECTOR_R:
            continue
        near += 1
        var nn := Basis(Vector3.UP, float(d.get("_base_rot"))).z
        nn.y = 0.0
        print("         门 @%s 层高差=%.2f 圈距=%.2f side=%d 法线=%s" % [_v(d.global_position), dy, dr, side, _v(nn)])
        for dv in [Buddy.SECTOR_POST_NEAR, Buddy.SECTOR_POST_FAR]:
            var c := Vector3(at.x, d.global_position.y, at.z) + nn.normalized() * float(side) * float(dv)
            print("           候选 %.1fm → %s 圈内=%s 净空=%s 看见门=%s" % [
                float(dv), _v(c), c.distance_to(anchor) <= Buddy.SECTOR_R,
                Buddy._spot_clear(_space, c), Buddy._sees(_space, c, at)])
    if near == 0:
        print("         圈内没有任何门（同层且 ≤ 半径）→ 只能退回站圆心")


## 现场诊断：`_can_see` 说不通时，那条射线第一个撞到的是谁。
func _diagnose_ray(from_body: Node3D, target: Node3D) -> void:
    var eye: Vector3 = from_body.global_position + Vector3.UP * 1.55
    var to: Vector3 = target.global_position + Vector3.UP * 1.2 - eye
    var dist := to.length()
    var dir: Vector3 = to / dist
    var facing: Vector3 = -from_body.global_transform.basis.z
    var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * dist, Buddy.SIGHT_MASK)
    var hit := _space.intersect_ray(q)
    var who := "<空>"
    if not hit.is_empty():
        var c: Object = hit["collider"]
        who = "%s@%s" % [str(c), _v(hit["position"] as Vector3)]
    print("       [诊断] 距 %.2fm FOV dot=%.2f(需≥%.2f) 射线首命中=%s" % [dist, facing.dot(dir), Buddy.SIGHT_FOV_COS, who])


## 把"要摆在玩家附近的人"放在玩家四周第一个净空合格的格子上。
## 净空用的是**被测代码自己那份谓词**（`Buddy._spot_clear`），不是拍脑袋的固定偏移 ——
## 审查里那条老坑：前置条件要用被测查询验证过的空位，否则红的往往夹具本身。
func _free_spot_around(who: Vector3, dist: float) -> Vector3:
    for cand in [Vector3(dist, 0, 0), Vector3(-dist, 0, 0), Vector3(0, 0, dist),
                 Vector3(0, 0, -dist), Vector3(dist, 0, dist), Vector3(-dist, 0, -dist)]:
        var at: Vector3 = who + cand
        if Buddy._spot_clear(_space, at):
            return at
    return who


# ============================================================
#  ① 口径账（不建关卡）
# ============================================================

func _check_calibers() -> void:
    print("[PROBE] 队友逻辑 · 口径账（不建关卡）")
    _ok(Buddy.SIGHT_MASK & 64 != 0,
        "SIGHT_MASK 含 64 层：反水的人（留在 SURRENDER_LAYER 上）在他眼里不再隐形")
    _ok(Buddy.MOVE_MASK & 64 == 0,
        "MOVE_MASK 不含 64 层：跪在门口的人不把整条通路堵死（制作人的第 1 条）")
    _ok(Buddy.SIGHT_MASK != Buddy.MOVE_MASK,
        "看/打 与 走位 是两个口径，不是同一个数抄两遍")
    _ok(Buddy.SOLID_MASK & (2 | 8 | 64) == 0 and Buddy.SOLID_MASK & 1 != 0 and Buddy.SOLID_MASK & 4 != 0,
        "选点位的净空口径只问实心几何（墙+门板），不含任何角色层：" +
        "含了 2 的话玩家站在哪儿那儿就『不净空』，占区永远选不出点位（这条是上一轮实测踩出来的）")
    _ok(Buddy.SIGHT_MASK & 8 != 0 and Buddy.SIGHT_MASK & 4 != 0,
        "64 是**加**上去的，不是把 8（人）与 4（门板）换掉 —— 换掉等于他连敌人和门都看不见")
    _ok(Buddy.CUFF_SWEEP_BUDGET > Buddy.CUFF_TRIP_TIMEOUT * 2.0,
        "一轮清扫的预算 %.0fs 至少够铐完两个人（单人封顶 %.0fs）：否则一条 H 实际只能收尾一个，跟『挨个下令』没区别" % [
            Buddy.CUFF_SWEEP_BUDGET, Buddy.CUFF_TRIP_TIMEOUT])
    _ok(Buddy.CUFF_LEASH > Buddy.SECTOR_R,
        "leash %.0fm 比占区半径 %.0fm 宽：H 是『跑一趟』的活，不该被 F4 那块地的大小卡住" % [
            Buddy.CUFF_LEASH, Buddy.SECTOR_R])
    _ok(Buddy.CLEAR_PROBE >= Buddy.AVOID_RADIUS,
        "点位净空探针 %.2fm ≥ 胶囊半径 %.2fm：否则『站得住』是假的" % [Buddy.CLEAR_PROBE, Buddy.AVOID_RADIUS])
    _ok(Buddy.CUFF_HOLD_TIME <= 1.2,
        "他上一副铐 %.1fs，不比玩家手工（0.8s）慢出一个量级：收俘是收尾，不是罚站" % Buddy.CUFF_HOLD_TIME)
    _ok(Buddy.CUFF_STANDOFF > 0.5,
        "落点离俘虏 %.2fm：站进人的体积里，靠角色层找人的系统（doorway_occupied）会跟着错位" % Buddy.CUFF_STANDOFF)
    _ok(Buddy.SECTOR_POST_NEAR < Buddy.SECTOR_POST_FAR,
        "近档 %.1fm 排在远档 %.1fm 之前（先试贴得住的，再试看得宽的）" % [Buddy.SECTOR_POST_NEAR, Buddy.SECTOR_POST_FAR])


# ============================================================
#  起局：别墅 + 双人小队
# ============================================================

func _bootstrap() -> void:
    print("[PROBE] 队友逻辑 · 活体账（别墅 + 双人小队）")
    var tree := get_tree()
    get_parent().remove_child(self)
    tree.root.add_child(self)
    _career_backup = GameState.career.duplicate(true)
    _mission_backup = [GameState.difficulty, GameState.level_variant, GameState.mission,
        GameState.with_buddy, GameState.daily_mode]
    GameState.difficulty = GameState.DIFF_STANDARD
    GameState.level_variant = 0
    GameState.mission = 0
    GameState.with_buddy = true
    GameState.daily_mode = false
    GameState.pending_seed = 20261009
    GameState.auto_start = true
    tree.change_scene_to_file("res://scenes/main.tscn")
    tree.create_timer(200.0).timeout.connect(func() -> void:
        print("[PROBE] TIMEOUT，卡在 ", Phase.keys()[_phase])
        _errors += 1
        _finish())
    _phase = Phase.WAIT_LEVEL


func _process(_delta: float) -> void:
    _t += 1
    match _phase:
        Phase.WAIT_LEVEL:
            _wait_level()
        Phase.NO_CMD:
            _tick_no_cmd()
        Phase.CUFF:
            _tick_cuff_case()
        Phase.SWEEP:
            _tick_sweep()
        Phase.REBEL_SYNC:
            _tick_rebel_sync()
        Phase.SECTOR_RUN:
            _tick_sector_run()
        Phase.SECTOR_LEAVE:
            _tick_sector_leave()
        Phase.CORPSE:
            if _t > 45:
                _after_corpse()
        _:
            pass


func _wait_level() -> void:
    var buds := _group("buddies")
    var foes := _group("enemies")
    if buds.is_empty() or foes.size() < 12 or _player() == null or _gm() == null:
        if _t > 900:
            _ok(false, "900 帧还没凑齐「12 名嫌犯 + 队友 + GameManager」（队友=%d 敌人=%d）—— 后面全部无意义" % [buds.size(), foes.size()])
            _finish()
        return
    _buddy = buds[0] as Buddy
    _pl = _player()
    # 空间查询必须用**队友自己所在的那个世界**，不是场景根的：关卡容器可以带自己的 World3D，
    # 拿错世界的 direct_space_state 时所有射线都打空，于是"净空"永远合格、"看不见人"永远查不出原因。
    _space = _buddy.get_world_3d().direct_space_state
    _ok(_space != null, "拿到空间查询了")
    var down := PhysicsRayQueryParameters3D.create(_buddy.global_position + Vector3.UP * 1.0,
            _buddy.global_position + Vector3.UP * -2.0, Buddy.SOLID_MASK)
    var floor_hit := _space.intersect_ray(down)
    _ok(not floor_hit.is_empty(),
        "这条空间查询真的打得到楼板（命中 %s）—— 拿错世界时它永远返回空，后面每一条净空账都是假的" % [
            str(floor_hit.get("collider", "<空>"))])
    _ok(_buddy.global_position.y < 30.0, "队友站在图上（y=%.2f）" % _buddy.global_position.y)
    _ok(_buddy != null, "双人小队真的起了：场上有一个队友")
    _ok(_buddy._nav.avoidance_enabled, "开局他在避让图里（后面还要验他开火之后**仍然**在）")
    _ok(InputMap.has_action("squad_area"),
        "F4 的键位注册在 buddy 自己身上也注册得出来（没往 game_state 的键位表里插行）")
    _setup_cuff_case()


## 除了夹具那一个，其他人都从"看与被打"两头摘掉：
## `collision_layer = 0` → 队友的射线找不到他；process 关掉 → 他不开枪也不走掉。
## **不杀他们**：`_handled` 一涨上去，收尾条件与后面每一条整局账就全变了（审查里那条"夹具只动它要测的那一层"）。
func _neutralise(keep: Array) -> void:
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or keep.has(e):
            continue
        e.process_mode = Node.PROCESS_MODE_DISABLED
        e.collision_layer = 0


func _setup_cuff_case() -> void:
    var foes := _group("enemies")
    _fixture = foes[0] as Enemy
    _neutralise([_fixture])
    _fixture.process_mode = Node.PROCESS_MODE_DISABLED
    _fixture.global_position = _free_spot_around(_pl.global_position, 2.6)
    _fixture._surrender()
    _ok(_fixture.state == Enemy.State.SURRENDER,
        "夹具真走了 `_surrender()`：他举手、换到 64 层、姿势成跪地，不是我们手改 state 的假人")
    _ok(_fixture.collision_layer == 64,
        "举手的人在 64 层上（制作人自己上铐用的那条射线就是奔着这层去的）")
    _buddy.global_position = _pl.global_position       # 他得在 REJOIN_DIST 内才接活
    _buddy.set_order(Buddy.Order.FOLLOW)
    _snap_arrests = int(_gm().get("arrests"))
    _snap_runs = int(Buddy.cuff_runs)
    _t = 0
    _phase = Phase.NO_CMD


# ============================================================
#  ② 收俘：先验"没下令他一个都不碰"，再验下令之后的完整因果
# ============================================================

## 制作人 2026-10-10 的口径是**对着队友按 H，他自己去把举手的挨个铐掉**。
## 所以这一轮最重要的一条判据不是"他能铐"，而是**"没人下令时他绝对不自己去铐"** ——
## 自动收俘已经被否掉，这条就是它不会再溜回来的哨兵。
func _tick_no_cmd() -> void:
    if _t < 240:
        return
    _ok(int(_gm().get("arrests")) == _snap_arrests,
        "没有命令时 240 帧里 arrests 一动不动（%d）：场上就跪着一个俘虏，他也没自己去铐" % _snap_arrests)
    _ok(int(Buddy.cuff_runs) == _snap_runs, "他自己的收俘账也没 +（cuff_runs %d）" % _snap_runs)
    _ok(_fixture.state == Enemy.State.SURRENDER, "那个举手者还跪着（既没被铐、也没被打死）")
    _ok(not _buddy.cuffing, "HUD 那侧读到的也不是『上铐中』")
    _ok(int(_buddy.order) == int(Buddy.Order.FOLLOW), "他还在跟随（没自己进入什么清扫状态）")
    _start_cuff()


## 下令：先要"指着队友"（与 Z/U/N 同一条指派规则），再注入真实按键。
## 一条**探针自己的坑**：`Input.parse_input_event()` 是**排队**的，`_unhandled_input` 要到输入
## 冲刷那一帧才跑得起来 —— 所以下完令不能在同一帧断言"他接到了"，只能等下一帧去读。
## 上一轮我就是在这儿红了 4 条，看着像命令没生效，其实是判据问早了。
func _start_cuff() -> void:
    _snap_arrests = int(_gm().get("arrests"))
    _snap_runs = int(Buddy.cuff_runs)
    _aim_at_buddy()
    _took_cmd = false
    _t = 0
    _min_gap = INF
    _max_off = 0.0
    _press_at = 4               # 见 _press_cuff()：朝向要等几帧才真的落到相机上
    _phase = Phase.CUFF


## 把玩家摆到队友 6.5m 内、并让他**真的看着队友**（`_buddy_aimed()` 要距离 + 视线锥两个都过）。
## 朝向必须写 `_yaw`：`player.gd` 每帧用 `_yaw/_pitch` 重写 rotation，直接写 rotation.y 等于没写。
func _aim_at_buddy() -> void:
    _buddy.global_position = _pl.global_position + Vector3(1.5, 0, 0)
    var v: Vector3 = _buddy.global_position - _pl.eye_position()
    _pl.set("_yaw", atan2(-v.x, -v.z))
    _pl.set("_pitch", 0.0)
    _pl.set("_recoil_yaw", 0.0)


## 按下 H 之前先等几帧：`_unhandled_input` 跑在输入阶段，比 idle 阶段的 `_process` 早，
## 而 `_yaw` 要到玩家自己的 `_process` 才落到相机上 —— 同帧按下去，`_buddy_aimed()` 看到的
## 还是旧朝向，指派不成立（上一轮那条"接到了=false"就是这么来的，不是命令没实现）。
func _press_cuff() -> void:
    _act(&"squad_cuff", true)
    _act(&"squad_cuff", false)


func _tick_cuff_case() -> void:
    if _t == _press_at:
        _press_cuff()
    if not _took_cmd and int(_buddy.order) == int(Buddy.Order.CUFF):
        _took_cmd = true
        _seen_cuffing = true
    if _buddy.cuffing:
        _seen_cuffing = true
    _max_off = maxf(_max_off, _buddy.global_position.distance_to(_pl.global_position))
    _min_gap = minf(_min_gap, _buddy.global_position.distance_to(_fixture.global_position))
    if _fixture.state == Enemy.State.ARRESTED and int(_buddy.order) == int(Buddy.Order.FOLLOW):
        _ok(_took_cmd, "指着队友按 H，下一帧他进入了 CUFF（按键是排队生效的，不是同帧）")
        _ok(_seen_cuffing, "他确实接了这轮活（中间 `cuffing` 为真），不是别人替他把铐上了")
        var d_ar := int(_gm().get("arrests")) - _snap_arrests
        _ok(d_ar == 1,
            "队友铐走一个人，GameManager.arrests 恰好 %+d（%d → %d）：这条是「计入逮捕、也认 S/A 的活口门槛」的实现依据" % [d_ar, _snap_arrests, int(_gm().get("arrests"))])
        var d_run := int(Buddy.cuff_runs) - _snap_runs
        _ok(d_run == 1, "他自己的账也 %+d（cuff_runs %d → %d），不是空转" % [d_run, _snap_runs, int(Buddy.cuff_runs)])
        _ok(_fixture.get("surrendered") == true, "上铐之后『举过手』这个事实还在：再打死他仍算处决，不会被洗白")
        _ok(_min_gap <= Buddy.CUFF_REACH + 0.15,
            "他真的走到跟前才动手（全程最近 %.2fm ≤ 够得着 %.2fm = 落点 %.2fm + 导航自身停止半径 1.0m）" % [
                _min_gap, Buddy.CUFF_REACH, Buddy.CUFF_STANDOFF])
        _ok(int(_buddy.order) == int(Buddy.Order.FOLLOW),
            "场上再没有举手的人，他自己收工回跟随（一轮清扫是有终点的，不会永远挂着）")
        _ok(not _buddy.cuffing, "收工之后 HUD 不再显示『上铐中』")
        _start_sweep()
        return
    if _t > 1500:
        _ok(false, "1500 帧没铐上（现场：接到了=%s cuffing=%s 最近 %.2fm 离玩家 %.2fm order=%s 目标=%s）" % [
            _took_cmd, _buddy.cuffing, _min_gap, _buddy.global_position.distance_to(_pl.global_position),
            Buddy.Order.keys()[int(_buddy.order)], str(_buddy.get("_target"))])
        _start_sweep()


## 一轮清扫 = 多个俘虏，两条过滤判据 + 一条反证。
## 「让位」这条**必须同步问一次** `_next_prisoner()`：`player._tick_cuff` 每帧会把 `_cuff_target`
## 清回 null（准心没指着那个人就归零），所以"玩家正在铐"这个状态活不过一帧，跨帧断言必然假。
func _start_sweep() -> void:
    var foes := _group("enemies")
    _mid = foes[2] as Enemy
    _near = foes[6] as Enemy
    _far = foes[1] as Enemy
    for e in [_mid, _near, _far]:
        (e as Enemy).process_mode = Node.PROCESS_MODE_DISABLED
    # `_near` 摆成离队友最近的那个：跳过最近的人才叫"让位"，跳过一个本来就轮不到的人才叫恒真
    _near.global_position = _pl.global_position + Vector3(2.4, 0, 0)
    _mid.global_position = _pl.global_position + Vector3(4.0, 0, 0)
    _far.global_position = _pl.global_position + Vector3(0, 0, -(Buddy.CUFF_LEASH + 3.0))
    for e in [_near, _mid]:
        (e as Enemy)._surrender()
    _far._surrender()
    _aim_at_buddy()
    _pl.set("_cuff_target", _near)
    var skipped: Enemy = _buddy._next_prisoner()
    _ok(skipped != null and skipped != _near,
        "玩家正按住 F 亲手铐着的那个人他让位（明明 _near 就在脚边，挑的是别人 %s）" % str(skipped))
    _pl.set("_cuff_target", null)
    _ok(_buddy._next_prisoner() == _near,
        "反证：玩家一松手，同一个人他立刻接得住（上面那条不是『永远跳过最近的那个』）")
    _snap_arrests = int(_gm().get("arrests"))
    _took_cmd = false
    _t = 0
    _press_at = 4               # 同上：先转朝向，再按
    _phase = Phase.SWEEP


func _tick_sweep() -> void:
    if _t == _press_at:
        _press_cuff()
    if not _took_cmd and int(_buddy.order) == int(Buddy.Order.CUFF):
        _took_cmd = true
    # 完成条件要带"已经回跟随"：最后一个人铐上的那一帧 order 还是 CUFF，
    # 下一帧 `_next_prisoner()` 挑不到人才收工 —— 少这一条就是拿 1 帧的竞态当判据。
    var finished: bool = _mid.state == Enemy.State.ARRESTED             and _near.state == Enemy.State.ARRESTED             and int(_buddy.order) == int(Buddy.Order.FOLLOW)
    if _t < 900 and not finished:
        return
    _ok(_took_cmd, "第二次下令他也接住了（同一套排队生效）")
    _ok(_mid.state == Enemy.State.ARRESTED and _near.state == Enemy.State.ARRESTED,
        "一条 H 铐走了 leash 内**两个**举手者（%s / %s）—— 这就是『一轮清扫』而不是『一个人一条命令』" % [
            Enemy.State.keys()[int(_near.state)], Enemy.State.keys()[int(_mid.state)]])
    _ok(_far.state == Enemy.State.SURRENDER,
        "离玩家 %.1fm 的举手者他**没**顺手带走（leash %.0fm）：不能为一个人把玩家一个人丢在屋里" % [
            _far.global_position.distance_to(_pl.global_position), Buddy.CUFF_LEASH])
    _ok(int(_gm().get("arrests")) - _snap_arrests == 2,
        "这一轮账上恰好 %+d（leash 内两个都算数、leash 外那个不算）" % (int(_gm().get("arrests")) - _snap_arrests))
    _ok(int(_buddy.order) == int(Buddy.Order.FOLLOW), "清完自动收工回跟随")
    _run_chain()


# ============================================================
#  ② 的后续：反水可见 + 安全门 + 避让往返 + 就地占区
# ============================================================

func _run_chain() -> void:
    # leash 与"不抢玩家的活"两条已经在 _tick_sweep / _start_sweep2 里验过了，
    # 这里只剩三段：反水（要跨帧解冻）、开火安全门、避让往返，然后是占区。
    _rebel_case()          # 这条要跨帧（解冻同步），后面三段由 _tick_rebel_sync 末尾接着跑


func _rebel_case() -> void:
    var foes := _group("enemies")
    var reb: Enemy = foes[3] as Enemy
    reb.process_mode = Node.PROCESS_MODE_INHERIT      # ②：先解冻，让他把状态推给物理服务器
    _rebel_ref = reb
    reb.set_physics_process(false)
    _rebel_stage = 0
    _phase = Phase.REBEL_SYNC
    _t = 0


func _tick_rebel_sync() -> void:
    if _rebel_stage in [4,5]:
        return # asynchronous physics-commit wait is already in progress
    var reb := _rebel_ref
    if _rebel_stage == 0:
        if _t < 5:return
        reb._surrender()
        _rebel_stage = 1
        _t = 0
    if _rebel_stage == 1:
        reb._update_rig(1.0 / 60.0)
        if reb._rig.restraint.phase() != "surrender_hold":return
        var rifle: RigidBody3D = reb._gun_world
        if is_instance_valid(rifle):
            rifle.linear_velocity = Vector3.ZERO;rifle.angular_velocity = Vector3.ZERO
            # The shipped floor may sit above the actor's authored spawn origin.
            # Position the actual collider on real support, then let PhysicsServer
            # settle it BEFORE claiming. Never embed an origin-based .12m fixture.
            var point:=reb.global_position-reb.global_basis.z*.5
            var floor_query:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*.8,point-Vector3.UP*.8,1|4,[reb.get_rid(),rifle.get_rid()])
            var support:Dictionary=_space.intersect_ray(floor_query)
            var basis:=Basis(Vector3.UP,reb.rotation.y)
            if not support.is_empty():
                point.y=support.position.y+.30
                print("[BUDDY-PICKUP-SUPPORT] real_ground=",support.position," actor=",reb.global_position)
            else:point.y+=.6
            rifle.global_transform=Transform3D(basis,point)
            rifle.freeze=false;rifle.sleeping=false
            _rebel_stage=5
            for frame in 180:await get_tree().physics_frame
        reb._rebel()
        _rebel_stage = 2
        _t = 0
    if _rebel_stage == 2:
        reb._update_rig(1.0 / 60.0)
        if reb._rig.pickup.active():reb._tick_weapon_pickup(1.0 / 60.0)
        if reb.state != Enemy.State.COMBAT and _t < 1000 and reb._rig.pickup.active():return
        print("[BUDDY-REAL-PICKUP] state=",reb.state," reason=",reb._rig.pickup.reason," separation=",reb._rig.pickup.support_separation)
        _rebel_stage = 4
        await get_tree().physics_frame
        await get_tree().physics_frame
    _ok(not reb.out_of_fight(), "他完成真实捡枪后反水（举手 → 抓枪提起站稳 → 交战）")
    _ok(reb.collision_layer == 8,
        "enemy 那侧的 #1 确实修了：反水之后他回到角色层 8（`enemy.gd:1265`）")
    var chest := reb.global_position + Vector3.UP * 1.2
    var stood := false
    for cand in [Vector3(2.0, 0, 0), Vector3(-2.0, 0, 0), Vector3(0, 0, 2.0), Vector3(0, 0, -2.0),
                 Vector3(1.4, 0, 1.4), Vector3(-1.4, 0, -1.4), Vector3(1.4, 0, -1.4), Vector3(-1.4, 0, 1.4)]:
        var p: Vector3 = reb.global_position + cand
        if not Buddy._spot_clear(_space, p):
            continue
        _buddy.global_position = p
        _face(_buddy, reb.global_position)
        var eye: Vector3 = p + Buddy.EYE_OFFSET
        var q := PhysicsRayQueryParameters3D.create(eye, chest, Buddy.SIGHT_MASK)
        if _space.intersect_ray(q).get("collider") != reb:
            continue
        stood = true
        break
    _ok(stood, "找到一个格子：队友站上去后『眼睛→他胸口』这条射线的第一命中就是他本人（夹具自己的前置条件）")
    _face(_buddy, reb.global_position)
    _buddy._scan_enemies()
    var sees: bool = _buddy.get("_target") == reb
    _ok(sees,
        "队友看得见反水的人（离他 %.2fm 站着、正面朝着他）" % _buddy.global_position.distance_to(reb.global_position))
    if not sees:
        _diagnose_ray(_buddy, reb)
    var hp0 := reb.hp
    _buddy.set("_fire_cooldown", 0.0)
    _buddy.set("_burst_left", 1)
    _buddy.set("_mag", 30)
    _buddy.set("_reload_timer", 0.0)
    if not sees:
        _ok(false, "（这一条问不了：他连人都没选中，`_fire_one_shot` 会踩空）")
    else:
        _buddy._fire_one_shot()
        _ok(reb.hp < hp0, "而且真的挨了一枪（hp %.1f → %.1f），看得见不等于打不到" % [hp0, reb.hp])
    # 摘掉他：下面几条要的是"场上没有活的可见敌人"，留着这个反水的人会被 `_scan_enemies` 抓走，
    # 于是"重扫一次也选不到人"那条会因为一个无关的活人而红。
    reb.collision_layer = 0
    reb.process_mode = Node.PROCESS_MODE_DISABLED
    _mercy_guard_case()
    _avoidance_case()
    _sector_case()


## 安全门：目标在两次扫描之间举了手，这一帧这一枪必须不打。
## （SIGHT_MASK 加 64 之后他第一次"打得到跪着的人"，所以这条是配套防线，不是可选项：
##   队友替玩家犯一次处决，评级封顶 B，而玩家根本不知道是谁开的枪。）
func _mercy_guard_case() -> void:
    var foes := _group("enemies")
    var foe2: Enemy = foes[4] as Enemy
    foe2.process_mode = Node.PROCESS_MODE_DISABLED
    foe2.global_position = _free_spot_around(_pl.global_position, 2.0)
    foe2.collision_layer = 8                    # 让他重新"可被选中"，好构造这个竞态
    _buddy.set("_target", foe2)
    _buddy.set("_has_los", true)
    var h0 := foe2.hp
    foe2._surrender()                           # 就在这一帧，他举手了
    _buddy.set("_fire_cooldown", 0.0)
    _buddy.set("_burst_left", 1)
    _buddy.set("_mag", 30)
    _buddy.set("_reload_timer", 0.0)
    _buddy._tick_firing(1.0 / 60.0)
    _ok(absf(foe2.hp - h0) < 0.001, "目标刚举手的那一帧，他不会把这一枪打出去（hp %.1f 未变）" % foe2.hp)
    _ok(_buddy.get("_target") == null, "而且这一枪不打就算了，目标同时被清掉（不留『还有人可打』的错觉）")
    _buddy._scan_enemies()
    _ok(_buddy.get("_target") == null, "重扫一次也选不到举手/已铐的人（`_scan_enemies` 那头同样拦着）")


## 遗留 #3：避让不再永久关；倒地退出、拉起回来这两条既有口径不许被我顺手改掉。
func _avoidance_case() -> void:
    _buddy.global_position = _pl.global_position
    _buddy.set("_target", null)
    _buddy.set("_has_los", false)
    _ok(_buddy._nav.avoidance_enabled,
        "打过一枪之后他**还在**避让图里（以前这句是 false，而重新打开只在 revive() 一处）")
    _buddy.damage(9999.0, _pl.global_position)
    _ok(_buddy.is_downed, "血打空先倒地，不当场牺牲")
    _ok(not _buddy._nav.avoidance_enabled, "倒地的人退出避让（V2.8 口径保留，没被顺手改回去）")
    _buddy.revive()
    _ok(_buddy._nav.avoidance_enabled, "拉起来就回到避让图")
    _ok(int(_buddy.order) == int(Buddy.Order.FOLLOW), "救起来回到跟随")


## 圆心挑在"圈内真的有门"的位置。上一轮这条红得有价值：诊断把圆心打出来是 (0,0,13.2)
## —— 玩家出生点在院子里，离最近那扇门 7m > 半径 6m，在那一格下 F4 本来就无事可守，
## `pick_post` 退回"站圆心"是完全正确的兜底。所以夹具要搬进门内来验这条命令的内容。
func _spot_near_a_door() -> Vector3:
    for n in _group("doors"):
        var d := n as Door
        if d == null:
            continue
        var at := d.opening_center()
        var nn := Basis(Vector3.UP, float(d.get("_base_rot"))).z
        nn.y = 0.0
        if nn.length_squared() < 0.01:
            continue
        nn = nn.normalized()
        for s in [1.0, -1.0]:
            for dv in [2.5, 3.5]:
                var p := Vector3(at.x, d.global_position.y, at.z) + nn * float(s) * float(dv)
                # 要求"这一格和再往外 1m 都净空"：只验一格的话，挑出来的往往正好贴着墙，
                # pick_post 那两个候选位（1.6/2.8m）一个都站不下
                if Buddy._spot_clear(_space, p) and Buddy._spot_clear(_space, p + nn * float(s)):
                    return p
    return _pl.global_position


## 就地占区：下令、点位几何、不出圈、F1 解掉、倒地拉起不留残留区域。
func _sector_case() -> void:
    # 再把所有人摘一遍：上面几段留下的俘虏/反水者都还在场上，而占区这几条要的是
    # "没有活的可见敌人 + 他手上没有别的活"，否则 `_max_in_sector` 量到的是交战位移不是占区位移。
    _neutralise([])
    _buddy.global_position = _spot_near_a_door()
    _buddy.set_order(Buddy.Order.FOLLOW)
    _ok(_buddy.sector_at == Buddy.SECTOR_NONE, "开局他没有区域")
    var where := _buddy.global_position
    _buddy.command_hold_area()
    _ok(int(_buddy.order) == int(Buddy.Order.SECTOR), "F4 他接住了：进入占区")
    _ok(_buddy.sector_at.distance_to(where) < 0.01,
        "圆心就是他下令那一刻脚下那一格（差 %.3fm，不是玩家站的那儿）" % _buddy.sector_at.distance_to(where))
    _sector_anchor = _buddy.sector_at
    _max_in_sector = 0.0
    _t = 0
    _phase = Phase.SECTOR_RUN


func _tick_sector_run() -> void:
    _max_in_sector = maxf(_max_in_sector, _buddy.global_position.distance_to(_sector_anchor))
    if _t < 60:
        return
    var post: Vector3 = _buddy.get("_sector_post")
    if post == Buddy.SECTOR_NONE:
        _ok(false, "在这一格（圈内明明有门）还是选不出观察点（场上 %d 扇门）：兜底本身是对的，但这条命令在这儿等于没内容" % _group("doors").size())
        _diagnose_post(_sector_anchor)
    else:
        _ok(post.distance_to(_sector_anchor) <= Buddy.SECTOR_R + 0.001,
            "点位在圈里：离圆心 %.2fm（半径 %.0fm）" % [post.distance_to(_sector_anchor), Buddy.SECTOR_R])
        _ok(Buddy._spot_clear(_space, post),
            "点位站得住（拿被测代码自己那份净空谓词反查，不是信他自报）")
        var door := _buddy.get("_sector_door") as Door
        _ok(door != null, "这个点位守着某一扇**具体**的门，不是一句『他在这儿看着』")
        if door != null:
            _ok(door.side_of(_sector_anchor) == door.side_of(post) and door.side_of(_sector_anchor) != 0,
                "点位和圆心在门的同一侧：他守自己这一边，不会站到对面房间里去")
            _ok(_sector_anchor.distance_to(door.opening_center()) <= Buddy.SECTOR_R + 0.001,
                "他守的这扇门确实在圈内（%.2fm）" % _sector_anchor.distance_to(door.opening_center()))
    # 玩家走远 9m：他不能跟
    _pl.global_position = _sector_anchor + Vector3(0, 0, -9.0)
    _phase = Phase.SECTOR_LEAVE
    _t = 0


func _tick_sector_leave() -> void:
    _max_in_sector = maxf(_max_in_sector, _buddy.global_position.distance_to(_sector_anchor))
    if _t < 90:
        return
    _ok(_max_in_sector <= Buddy.SECTOR_R + 0.9,
        "玩家走远 9m 之后他最远只到离圆心 %.2fm：占区期间没有任何归队引力，这就是 F4 的全部意义" % _max_in_sector)
    _ok(_buddy.global_position.distance_to(_pl.global_position) > 8.0,
        "他和玩家之间确实拉开了 %.1fm（上一条不是『玩家根本没走远』凑出来的）" % _buddy.global_position.distance_to(_pl.global_position))
    _buddy.set_order(Buddy.Order.FOLLOW)
    _ok(int(_buddy.order) == int(Buddy.Order.FOLLOW) and _buddy.sector_at == Buddy.SECTOR_NONE,
        "F1 解掉占区（命令是一次性的，不会替他守完整局）")
    # revive 不经过 set_order，是最容易残留的一处
    _buddy.command_hold_area()
    _buddy.damage(9999.0, _pl.global_position)
    _buddy.revive()
    _ok(_buddy.sector_at == Buddy.SECTOR_NONE,
        "他被拉起来之后不会还守着上一轮那块地（revive() 直接写 order，不经过 set_order）")
    _corpse_case()


func _corpse_case() -> void:
    _buddy.global_position = _pl.global_position
    _buddy.velocity = Vector3.ZERO
    _buddy._die()
    _phase = Phase.CORPSE
    _t = 0


func _after_corpse() -> void:
    _ok(_buddy.is_dead, "阵亡：他会被打死，但这一局不因此失败")
    _ok(not _buddy._nav.avoidance_enabled, "倒下的人退出避让（躺平的不该当障碍物）")
    var vis := _buddy.get("_visual") as Node3D
    _ok(vis != null and vis.global_position.y >= _buddy.global_position.y - 0.10,
        "身体没有沉到脚底那块板以下（网格 y=%.2f / 脚 y=%.2f）：遗留 #4 那个 -0.72 会让一楼的尸体从地下室天花板里露出来" % [
            vis.global_position.y if vis != null else 0.0, _buddy.global_position.y])
    _post_scan()
    _finish()


# ============================================================
#  ③ 几何账：pick_post 整图密度图（正反两套）
# ============================================================

func _post_scan() -> void:
    print("[PROBE] pick_post 整图密度账（别墅三层 × 2m 网格）")
    var doors: Array = []
    for n in _group("doors"):
        var d := n as Door
        if d != null:
            doors.append(d)
    _ok(doors.size() >= 10, "别墅这一局挂着 %d 扇门可当候选（少于 10 时下面这套账会恒真）" % doors.size())
    var tried := 0
    var hits := 0
    var bad := 0
    var first_bad := "-"
    for fy in [0.2, 3.4, -2.0]:
        for xi in range(-12, 13, 2):
            for zi in range(-6, 7, 2):
                var anchor := Vector3(float(xi), float(fy), float(zi))
                tried += 1
                var post: Dictionary = Buddy.pick_post(anchor, anchor, doors, _space)
                if post.is_empty():
                    continue
                hits += 1
                var at: Vector3 = post["at"]
                var door := post["door"] as Door
                var ok_r := at.distance_to(anchor) <= Buddy.SECTOR_R + 0.001
                var ok_floor := absf(at.y - anchor.y) <= 2.0
                var ok_clear := Buddy._spot_clear(_space, at)
                var ok_side := door != null and door.side_of(anchor) != 0 and door.side_of(anchor) == door.side_of(at)
                if not (ok_r and ok_floor and ok_clear and ok_side):
                    bad += 1
                    if first_bad == "-":
                        first_bad = "圆心 %s → 点位 %s｜圈内=%s 同层=%s 净空=%s 同侧=%s" % [
                            str(anchor), str(at), ok_r, ok_floor, ok_clear, ok_side]
    _ok(bad == 0,
        "%d 个站位里几何不合格的 %d 个（点位必须同时满足：圈内 / 同层 / 净空 / 与圆心在门的同一侧）" % [hits, bad])
    if first_bad != "-":
        print("       首个不合格现场：", first_bad)
    _ok(hits >= int(tried * 0.20),
        "整图 %d 个站位里 %d 个选得出点位（%.0f%%）：这套账不是空转，样本足够说话" % [
            tried, hits, 100.0 * float(hits) / float(maxi(tried, 1))])
    # 反证：门外远处、半径内一扇门都没有的格子，一个假点位都不许造
    var fake := 0
    for k in 8:
        var anchor := Vector3(-30.0 + float(k) * 4.0, 0.2, 34.0)
        if not Buddy.pick_post(anchor, anchor, doors, _space).is_empty():
            fake += 1
    _ok(fake == 0, "院子外 30m 开外的 8 个格子里造出了 %d 个假点位：『拿不准就不造』这条守住了" % fake)
    # 反证二：门在圈内但圆心正好站在门平面上（side_of 返回 0）时不许造点
    var plane := 0
    for d in doors:
        var dd := d as Door
        if dd == null:
            continue
        var on_plane: Vector3 = dd.opening_center()
        on_plane.y = dd.global_position.y
        if not Buddy.pick_post(on_plane, on_plane, [dd], _space, Buddy.SECTOR_R).is_empty():
            plane += 1
    _ok(plane == 0, "把圆心正好摆在门平面上（%d 扇门都试了）造出了 %d 个点：side_of==0 那一支确实跳过了" % [doors.size(), plane])


# ============================================================
#  收尾
# ============================================================

func _finish() -> void:
    if _finished:
        return
    _finished = true
    _phase = Phase.DONE
    # 这一轮真改了 GameState（选图/难度/带队友），必须原样还回去：
    # 存档是明文可改的，别的 agent 下一轮的基线不能被我这一份盖掉。
    if _mission_backup.size() == 5:
        GameState.difficulty = int(_mission_backup[0])
        GameState.level_variant = int(_mission_backup[1])
        GameState.mission = int(_mission_backup[2])
        GameState.with_buddy = bool(_mission_backup[3])
        GameState.daily_mode = bool(_mission_backup[4])
    GameState.career = _career_backup
    GameState.save_settings()
    print("[PROBE] 断言 %d 项，失败 %d 项" % [_checks, _errors])
    AudioManager.request_quit(_errors)
