extends Node3D
## 潜行片 E+D 契约：see_rate 真值表与确认节奏 + HUD 噪声读数文案/标签门控 +
## see_acc 回落。跑法：run_regression --suites stealth_e；完成标记 [STEALTH-E]。

const LB = preload("res://scripts/world/level_builder.gd")
const Hears = preload("res://scripts/core/hears.gd")
const EnemyRef = preload("res://scripts/ai/enemy.gd")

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
        print("[STEALTH-E] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()

func _run() -> void:
    GameState.mission = 0
    GameState.difficulty = 0

    # ---- see_rate 真值表（纯函数）----
    _ok(is_equal_approx(EnemyRef.see_rate(true, false, false, 1.0), EnemyRef.SEE_RATE_CONE), "锥内基准 2.8/s → 0.36s 开战")
    _ok(is_equal_approx(EnemyRef.see_rate(false, false, false, 1.0), EnemyRef.SEE_RATE_OFFCONE), "锥外（余光）1.0/s → 1.0s")
    _ok(is_equal_approx(EnemyRef.see_rate(true, true, false, 1.0), EnemyRef.SEE_RATE_CONE * EnemyRef.SEE_RATE_CROUCH_K),
        "蹲着确认更慢 ×%.2f" % EnemyRef.SEE_RATE_CROUCH_K)
    _ok(is_equal_approx(EnemyRef.see_rate(true, false, true, 1.0), EnemyRef.SEE_RATE_CONE * EnemyRef.SEE_RATE_LIT_K),
        "亮手电确认更快 ×%.2f" % EnemyRef.SEE_RATE_LIT_K)
    _ok(is_equal_approx(EnemyRef.see_rate(true, false, false, 0.9), EnemyRef.SEE_RATE_CONE * 0.9), "时段倍率乘现成的 _perc see")

    # ---- 确认节奏：锥内 0.12s 一拍，3 拍（0.36s）接敌；蹲着要 5 拍 ----
    var per := EnemyRef.see_rate(true, false, false, 1.0) * 0.12
    _ok(ceilf(1.0 / per) <= 3.0, "锥内 3 拍内接敌（%.0f 拍）" % ceilf(1.0 / per))
    var per_c: float = EnemyRef.see_rate(true, true, false, 1.0) * 0.12
    _ok(ceilf(1.0 / per_c) >= 5.0, "蹲着 %.0f 拍才接敌（窗口更宽）" % ceilf(1.0 / per_c))

    # ---- 片 D：噪声读数文案 + HUD 标签门控 ----
    _ok(HUD.noise_text(10.0) == "噪声 10m · 隔门 4m", "噪声文案给「隔门」折算（×0.35）")
    var hud := HUD.new()
    add_child(hud)
    _ok(hud._noise_lbl != null and not hud._noise_lbl.visible, "噪声标签默认隐藏（默认档 HUD 不变）")
    _ok(hud._watched_lbl != null and not hud._watched_lbl.visible, "被目击标签默认隐藏")
    hud.queue_free()

    # ---- see_acc 回落（真实哨位 + LOS 为空 → 半速衰减）----
    LB.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    LB.spawn_enemies(self, 20261005, GameState.diff_cfg())
    var enemies: Array = get_tree().get_nodes_in_group("enemies")
    _ok(not enemies.is_empty(), "哨位布点 %d 人" % enemies.size())
    GameState.stealth = true
    Hears.enabled = true
    var e0: Enemy = enemies[0]
    e0.process_mode = Node.PROCESS_MODE_DISABLED
    e0.see_acc = 0.9
    e0._update_vision()          # 无玩家可见 → 走回落分支
    _ok(e0.see_acc < 0.9 and e0.see_acc >= 0.9 - 0.5 * EnemyRef.see_rate(true, false, false, 1.0) * 0.12 - 0.001,
        "没看见时确认计量半速回落（%.2f → %.2f）" % [0.9, e0.see_acc])
    GameState.stealth = false
    Hears.enabled = false

    print("[STEALTH-E] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)
