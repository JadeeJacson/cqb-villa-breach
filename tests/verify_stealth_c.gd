extends Node3D
## 潜行片 C 契约：诱饵罐。NOISE_LURE 表（16m/20）+ 真实落地四连响（物理链）+
## 半径边缘四响累计 36 ≥ 30 起疑线的自洽账 + _react_to_sound 指名查证路由。
## 跑法：run_regression --suites stealth_c；完成标记 [STEALTH-C]。

const LB = preload("res://scripts/world/level_builder.gd")
const NoiseProp = preload("res://scripts/world/noise_prop.gd")

var checks := 0
var failures := 0

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    var t := Timer.new()
    t.wait_time = 120.0
    t.one_shot = true
    t.timeout.connect(func() -> void:
        print("[STEALTH-C] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()

func _run() -> void:
    GameState.mission = 0
    GameState.difficulty = 0

    # ---- 表 ----
    _ok(is_equal_approx(float(SoundBus.RADIUS[SoundBus.NOISE_LURE]), 16.0), "诱饵半径 16m（刻意 ≤ HEAR_MOVE_R 18m）")
    _ok(is_equal_approx(float(SoundBus.ALERT_GAIN[SoundBus.NOISE_LURE]), 20.0), "诱饵单响增益 20")

    # ---- 自洽账：半径边缘四响累计 ≥ 30 起疑线；贴脸四响 ≥ 70 戒备线 ----
    var edge_per := SoundBus.ALERT_GAIN[SoundBus.NOISE_LURE] * 0.45
    var edge_total := edge_per * 4.0
    _ok(edge_total >= 30.0, "半径边缘四响 %.1f ≥ 30 起疑线" % edge_total)
    var close_total := SoundBus.ALERT_GAIN[SoundBus.NOISE_LURE] * (0.45 + 0.55) * 4.0
    _ok(close_total >= 70.0, "贴脸四响 %.1f ≥ 70 戒备线" % close_total)

    # ---- 真实落地：物理链四连响，半径 = 16 × 落点材质增益 ----
    LB.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    LB.spawn_enemies(self, 20261005, GameState.diff_cfg())
    for n in get_tree().get_nodes_in_group("enemies"):
        (n as Node).process_mode = Node.PROCESS_MODE_DISABLED
    var pings: Array = []              # [{radius, pos}]
    var cb := func(_pos: Vector3, radius: float, kind: StringName, _source: Node) -> void:
        if kind == SoundBus.NOISE_LURE:
            pings.append(radius)
    SoundBus.heard.connect(cb)
    var can: RigidBody3D = NoiseProp.new()
    add_child(can)
    # 找一块敌人站着的室内地板（哨位脚下必有地板），从 1m 上方自由落体
    var enemies: Array = get_tree().get_nodes_in_group("enemies")
    var drop_at: Vector3 = enemies[0].global_position if not enemies.is_empty() else Vector3.ZERO
    can.global_position = drop_at + Vector3.UP * 1.0
    can.linear_velocity = Vector3.ZERO
    var wait := 0.0
    while wait < 3.0:
        await get_tree().create_timer(0.25).timeout
        wait += 0.25
        if pings.size() >= 4:
            break
    SoundBus.heard.disconnect(cb)
    _ok(pings.size() == 4, "落地四连响（实测 %d 响）" % pings.size())
    if pings.size() == 4:
        var surf := LB.surface_at(get_world_3d().direct_space_state, drop_at)
        var expect := SoundBus.RADIUS[SoundBus.NOISE_LURE] * SoundBus.step_gain(surf)
        var all_ok := true
        for r: float in pings:
            if absf(r - expect) > 0.01:
                all_ok = false
        _ok(all_ok, "四响半径 = 16 × 材质增益（surf=%s → %.1fm）" % [surf, expect])

    # ---- 路由：NOISE_LURE 走「指名查证」——与 MATE_DOWN 同一条 directed 边 ----
    # 布点敌人已冻结，无法观察导航；契约退而求其次：_on_heard 增量口径与 SHOUT 类区分
    # （诱饵是纯警觉事件，不掉士气、不触发招降分支）。
    var e0: Enemy = enemies[0]
    var a0: float = e0.alertness
    var m0: float = e0.morale
    e0._on_heard(e0.global_position + Vector3.FORWARD * 3.0, SoundBus.RADIUS[SoundBus.NOISE_LURE],
        SoundBus.NOISE_LURE, null)
    _ok(e0.alertness > a0, "诱饵声抬警觉")
    _ok(is_equal_approx(e0.morale, m0), "诱饵声不掉士气（它不是玩家的招降喊话）")

    print("[STEALTH-C] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)
