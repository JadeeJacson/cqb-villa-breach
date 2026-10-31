extends Node3D
## 潜行片 A1 契约：消费侧（enemy._on_heard / _on_other_died / _enter_combat）与
## hears.gd 纯函数**同口径**——断言写「与 eff_radius 一致」而不是写死某个房间的数字，
## 对布点几何稳健。默认档哨兵（开关关着 = 距离即听到）是第一条。
## 夹具：level_builder 的轻量别墅 + 真实哨位布点（probe_hears 同款）；AI 全冻结，
## 听觉/死亡/喊话走直接调用（verify 的 _ai_frozen 同款姿势：信号驱动不受冻结影响）。
## 跑法：run_regression --suites stealth_a1；完成标记 [STEALTH-A1]。

const LB = preload("res://scripts/world/level_builder.gd")
const Hears = preload("res://scripts/core/hears.gd")
const EnemyRef = preload("res://scripts/ai/enemy.gd")
const Floors = preload("res://scripts/world/floors.gd")
const Rooms = preload("res://scripts/world/rooms.gd")

var checks := 0
var failures := 0

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    # fail-fast 看门狗（墙钟）：编译失败/挂死也必须退出，绝不空转
    var t := Timer.new()
    t.wait_time = 120.0
    t.one_shot = true
    t.timeout.connect(func() -> void:
        print("[STEALTH-A1] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()

func _run() -> void:
    GameState.mission = 0
    GameState.difficulty = 0
    LB.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    LB.spawn_enemies(self, 20261005, GameState.diff_cfg())
    var enemies: Array = []
    for n in get_tree().get_nodes_in_group("enemies"):
        enemies.append(n)
        (n as Node).process_mode = Node.PROCESS_MODE_DISABLED
    _ok(enemies.size() >= 6, "哨位布点 %d 人" % enemies.size())
    var doors := get_tree().get_nodes_in_group("doors")

    # ---- 哨兵：开关关着 = 距离即听到（默认档老手感逐字不变的契约）----
    Hears.enabled = false
    var a: Enemy = enemies[0]
    var b: Enemy = enemies[1]
    _ok(is_equal_approx(Hears.eff_radius(doors, b.global_position, a.global_position, 46.0), 46.0),
        "开关关着 eff==radius（默认档哨兵）")

    # ---- 开着：同房间恒 1.0；异房间至少有一对 < 1.0（介质在工作）----
    GameState.stealth = true
    Hears.enabled = true
    var same_atten := -1.0
    var min_atten := 2.0
    var min_pair: Array = [a, b]
    for i in enemies.size():
        for j in enemies.size():
            if i == j:
                continue
            var ei: Enemy = enemies[i]
            var ej: Enemy = enemies[j]
            var att := float(Hears.propagate(doors, ei.global_position, ej.global_position)["atten"])
            if Hears.room_of(ei.global_position) == Hears.room_of(ej.global_position):
                same_atten = att if same_atten < 0.0 else same_atten
            if att < min_atten:
                min_atten = att
                min_pair = [ei, ej]
    _ok(same_atten < 0.0 or is_equal_approx(same_atten, 1.0), "同房间衰减恒 1.0")
    _ok(min_atten < 1.0, "存在异房间衰减 < 1.0（最小 %.2f）" % min_atten)

    # ---- A2 楼梯口径（2026-10-31 拍板「当 bug 修」）：楼梯边 0.45，不再与窗共用 0.7 ----
    _ok(is_equal_approx(Hears.edge_atten({"a": "地下大厅", "b": "走廊", "door": null, "stair": true}), Hears.STAIRWELL),
        "楼梯边按 STAIRWELL %.2f 算" % Hears.STAIRWELL)
    _ok(is_equal_approx(Hears.edge_atten({"a": "客厅", "b": Rooms.OUTDOOR, "door": null}), Hears.INDOOR_OUTDOOR),
        "窗/外墙边不受楼梯口径影响")
    # 真实图上的楼梯边全部带 marker 且按新口径算（多跳乘积由 hear_map 的连乘保证）
    var stair_count := 0
    var stair_ok := true
    for e in Hears.edges_cached(doors):
        if (e as Dictionary).get("stair", false):
            stair_count += 1
            if not is_equal_approx(Hears.edge_atten(e), Hears.STAIRWELL):
                stair_ok = false
    _ok(stair_count >= 2 and stair_ok, "真实图 %d 条楼梯边全部按 STAIRWELL 算" % stair_count)

    # ---- 消费一致性：_on_heard 的「听到没有」与纯函数同口径 ----
    var sh: Enemy = min_pair[0]
    var li: Enemy = min_pair[1]
    var d: float = sh.global_position.distance_to(li.global_position)
    var eff: float = Hears.eff_radius(doors, sh.global_position, li.global_position, SoundBus.RADIUS[SoundBus.GUNSHOT_SUPPRESSED])
    var a0: float = li.alertness
    li._on_heard(sh.global_position, SoundBus.RADIUS[SoundBus.GUNSHOT_SUPPRESSED], SoundBus.GUNSHOT_SUPPRESSED, null)
    if d > eff:
        _ok(is_equal_approx(li.alertness, a0), "隔介质抑制枪声（eff %.1fm < d %.1fm）听不到" % [eff, d])
    else:
        _ok(li.alertness > a0, "抑制枪声在 eff 内（eff %.1fm ≥ d %.1fm）警觉上升" % [eff, d])

    # ---- MATE_DOWN：闷响增量与纯函数同口径（远对、无目击）----
    var far0: Enemy = min_pair[0]
    var far1: Enemy = min_pair[1]
    var dfar: float = far0.global_position.distance_to(far1.global_position)
    var seen_corpse: bool = dfar < 14.0 and Floors.same_floor(GameState.mission, far0.global_position, far1.global_position) \
        and far1._sees_corpse(far0)
    var a_far0: float = far1.alertness
    far1._on_other_died(far0)
    if seen_corpse:
        _ok(is_equal_approx(far1.alertness, a_far0 + 35.0), "目击同伴倒下恰 +35")
    else:
        var eff_m: float = Hears.eff_radius(doors, far0.global_position + Vector3.UP * 1.0,
            far1.global_position, SoundBus.RADIUS[SoundBus.MATE_DOWN])
        if dfar > eff_m:
            _ok(is_equal_approx(far1.alertness, a_far0), "闷响传不到（eff %.1fm < d %.1fm）不再 14m 全知" % [eff_m, dfar])
        else:
            var closeness := clampf(1.0 - dfar / maxf(eff_m, 0.001), 0.0, 1.0)
            var expected: float = SoundBus.ALERT_GAIN[SoundBus.MATE_DOWN] * (0.45 + 0.55 * closeness) * far1._hear_mult()
            _ok(absf(far1.alertness - a_far0 - expected) < 0.5, "闷响增量与纯函数同口径（%.1f）" % (far1.alertness - a_far0))

    # ---- 目击分支：同房间的对，尸位无墙遮挡 → 恰 +35（14m 全知撤掉后「看见」这一半还在）----
    var wit0: Enemy = null
    var wit1: Enemy = null
    for i in enemies.size():
        for j in enemies.size():
            if i == j:
                continue
            var ei: Enemy = enemies[i]
            var ej: Enemy = enemies[j]
            if Hears.room_of(ei.global_position) == Hears.room_of(ej.global_position) \
                    and ei.global_position.distance_to(ej.global_position) < 14.0 and ej._sees_corpse(ei):
                wit0 = ei
                wit1 = ej
                break
        if wit0 != null:
            break
    if wit0 != null:
        var a_w: float = wit1.alertness
        wit1._on_other_died(wit0)
        _ok(is_equal_approx(wit1.alertness, a_w + 35.0), "目击同伴倒下恰 +35（同房间对）")
    else:
        _ok(true, "本布点无同房间目击对（目击分支由闷响对的反面覆盖）")

    # ---- 情报不再瞬移：8m 外的人不再被 +55 / 不被拉进交战（远对：CONTACT 与纯函数同口径）----
    var c0: Enemy = null
    var c1: Enemy = null
    for i in enemies.size():
        for j in enemies.size():
            if i == j:
                continue
            var ei: Enemy = enemies[i]
            var ej: Enemy = enemies[j]
            var dd: float = ei.global_position.distance_to(ej.global_position)
            if dd >= 8.0 and float(Hears.propagate(doors, ei.global_position, ej.global_position)["atten"]) < 1.0:
                c0 = ei
                c1 = ej
                break
        if c0 != null:
            break
    if c0 != null:
        var d_c: float = c0.global_position.distance_to(c1.global_position)
        var a_c: float = c1.alertness
        var st_c: int = c1.state
        c0._enter_combat(true)
        var eff_c: float = Hears.eff_radius(doors, c0.global_position + Vector3.UP * 1.5,
            c1.global_position, SoundBus.RADIUS[SoundBus.CONTACT])
        if d_c <= eff_c:
            var closeness_c := clampf(1.0 - d_c / maxf(eff_c, 0.001), 0.0, 1.0)
            var expected_c: float = SoundBus.ALERT_GAIN[SoundBus.CONTACT] * (0.45 + 0.55 * closeness_c) * c1._hear_mult()
            _ok(absf(c1.alertness - a_c - expected_c) < 0.5, "CONTACT 增量与纯函数同口径（%.1f，d %.1f ≤ eff %.1f）" % [c1.alertness - a_c, d_c, eff_c])
        else:
            _ok(is_equal_approx(c1.alertness, a_c), "喊声传不到（eff %.1fm < d %.1fm）情报不再瞬移" % [eff_c, d_c])
        _ok(c1.state != EnemyRef.State.COMBAT, "8m 外的人不被拉进交战（state=%d）" % c1.state)
    else:
        _ok(true, "本布点无 d≥8m 的衰减对（瞬移断言受限，本布点）")

    # 还原全局（套件即退，不留给别的套件脏开关）
    GameState.stealth = false
    Hears.enabled = false
    print("[STEALTH-A1] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)
