extends Node3D
## S4 自适应导演契约：决定性（同输入同值）、有上限（±30% 全域成立）、
## 三杠杆消费口径（开=乘杠杆、关=逐字不变——默认档哨兵）。
## 跑法：run_regression --suites adaptive；完成标记 [ADAPTIVE]。

const LB = preload("res://scripts/world/level_builder.gd")
const Adaptive = preload("res://scripts/world/adaptive_director.gd")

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
        print("[ADAPTIVE] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()

func _run() -> void:
    GameState.mission = 0
    GameState.difficulty = 0

    # ---- 决定性：同输入必同值 ----
    var d1 := Adaptive.digest(20261024, {"runs": 12, "wins": 7, "badges": {}, "ach": {"a": 1}})
    var d2 := Adaptive.digest(20261024, {"runs": 12, "wins": 7, "badges": {}, "ach": {"a": 1}})
    _ok(d1 == d2, "同种子同档案 → 同摘要")
    _ok(Adaptive.digest(20261024, {"runs": 0}) != Adaptive.digest(20261025, {"runs": 0}),
        "不同种子 → 不同摘要")
    _ok(Adaptive.digest(1, {"runs": 5}) != Adaptive.digest(1, {"runs": 6}), "档案变化 → 摘要变化")

    # ---- 有上限：全域 ±30% ----
    var in_range := true
    var seen := {}
    for i in 500:
        for name in [&"hear", &"hesitate", &"morale"]:
            var v: float = Adaptive.lever(name, i * 7919)
            if v < Adaptive.CLAMP_LO - 0.0001 or v > Adaptive.CLAMP_HI + 0.0001:
                in_range = false
            seen[snappedf(v, 0.01)] = true
    _ok(in_range, "500 组摘要 × 3 杠杆全部落在 ±30% 内")
    _ok(Adaptive.clamp30(0.2) == Adaptive.CLAMP_LO and Adaptive.clamp30(2.0) == Adaptive.CLAMP_HI,
        "clamp30 是唯一出口")
    _ok(seen.size() > 50, "杠杆值有分布（%d 档，不是恒 1.0 的摆设）" % seen.size())

    # ---- 消费口径：真实哨位上，开 = 乘杠杆，关 = 逐字不变 ----
    LB.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    LB.spawn_enemies(self, 20261005, GameState.diff_cfg())
    var enemies: Array = get_tree().get_nodes_in_group("enemies")
    var e0: Enemy = enemies[0]
    e0.process_mode = Node.PROCESS_MODE_DISABLED
    GameState.adaptive = false
    var dist := 10.0
    var closeness := clampf(1.0 - dist / SoundBus.RADIUS[SoundBus.GLASS], 0.0, 1.0)
    var base_gain: float = SoundBus.alert_gain(SoundBus.GLASS) * (0.45 + 0.55 * closeness) * e0._hear_mult()
    var a0: float = e0.alertness
    e0._on_heard(e0.global_position + Vector3.FORWARD * dist, SoundBus.RADIUS[SoundBus.GLASS],
        SoundBus.GLASS, null)
    _ok(is_equal_approx(e0.alertness - a0, base_gain), "导演关：警觉增量逐字等于老口径（哨兵）")
    var gain_off: float = e0.alertness - a0

    GameState.adaptive = true
    var a1: float = e0.alertness
    var lv: float = Adaptive.lever(&"hear", e0._ad_digest)
    e0._on_heard(e0.global_position + Vector3.FORWARD * dist, SoundBus.RADIUS[SoundBus.GLASS],
        SoundBus.GLASS, null)
    var gain_on: float = e0.alertness - a1
    _ok(is_equal_approx(gain_on, base_gain * lv), "导演开：增量 × 杠杆（lever %.2f）" % lv)

    # 接敌犹豫杠杆：进入交战后的首枪冷却在 ±30% 的界内
    e0._enter_combat(false)
    var cd: float = e0._fire_cooldown
    _ok(cd >= 0.35 * Adaptive.CLAMP_LO - 0.001 and cd <= 0.8 * Adaptive.CLAMP_HI + 0.001,
        "接敌犹豫 %.2fs 在 ±30%% 界内" % cd)
    GameState.adaptive = false

    print("[ADAPTIVE] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)
