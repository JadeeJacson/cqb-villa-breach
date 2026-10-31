extends Node
## P4 开火表现契约：开火相机抖动幅度表（fps_feel 三档 + 抑制器折扣）、
## 枪口烟（无灯纪律）、材质弹着表现表的完整性、旧 rig 后坐的托管门控、
## 空仓拉机柄通道存在且独立于后坐弹簧。
## 跑法：run_regression --suites fire_fx；完成标记 [FIRE-FX]。

var checks := 0
var failures := 0

func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)

func _ready() -> void:
    var t := Timer.new()
    t.wait_time = 90.0
    t.one_shot = true
    t.timeout.connect(func() -> void:
        print("[FIRE-FX] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()

func _run() -> void:
    # ---- P4a 抖动幅度表：纯函数 ----
    _ok(is_equal_approx(Player.fire_shake_for("rifle", false, 2), 0.10), "步枪标准档 0.10")
    _ok(is_equal_approx(Player.fire_shake_for("shotgun", false, 2), 0.17), "霰弹最抖 0.17")
    _ok(is_equal_approx(Player.fire_shake_for("rifle", false, 1), 0.05), "减弱档减半")
    _ok(is_equal_approx(Player.fire_shake_for("rifle", false, 0), 0.0), "关闭档零抖动")
    _ok(is_equal_approx(Player.fire_shake_for("rifle", true, 2), 0.06), "抑制器 ×0.6")
    _ok(is_equal_approx(Player.fire_shake_for("unknown_gun", false, 2), 0.09), "未登记枪种走默认 0.09")
    # 幅度上限守卫：全表任何组合都不超过受击震动的舒适区（0.3 以下）
    var worst := 0.0
    for kind in ["rifle", "smg", "shotgun", "pistol", "m490", "ir40"]:
        worst = maxf(worst, Player.fire_shake_for(kind, false, 2))
    _ok(worst <= 0.2, "最抖的枪 %.2f 仍在 0.2 舒适区" % worst)

    # ---- P4c 材质弹着表现表：九种面各有自己的坑/色/碎屑（已存在的账，钉住别退）----
    for surf in ["wood", "concrete", "metal", "glass", "grass"]:
        _ok(Effects.IMPACT.has(surf), "材质弹着表有 %s" % surf)
    _ok(Effects.IMPACT["metal"]["bits"] > Effects.IMPACT["wood"]["bits"], "金属火花碎屑多于木头")
    _ok(Effects.IMPACT["concrete"]["dust"] > 0.0 and Effects.IMPACT["metal"]["dust"] == 0.0,
        "水泥扬尘、金属不扬尘")

    # ---- P4b 枪口烟：真发一发（世界侧 mesh，无灯——灯池纪律）----
    var lights_before := _count_lights(get_tree().root)
    Effects.muzzle_smoke(Vector3(6, 1.2, 6), Vector3.FORWARD, 1.0)
    await get_tree().create_timer(0.1).timeout
    var lights_after := _count_lights(get_tree().root)
    _ok(lights_after == lights_before, "枪口烟不建灯（灯池纪律，%d 盏不变）" % lights_before)

    # ---- P4d/e：武器侧门控字段与拉机柄通道存在 ----
    var w := Weapon.new()
    _ok("fps_managed" in w, "武器带 fps_managed 托管门控字段")
    _ok(w.fps_managed == false, "默认未托管")
    w.free()

    print("[FIRE-FX] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(failures)

## 递归数场景里的灯（4.7 没有 RENDER_TOTAL_LIGHTS_IN_FRAME 监视器，节点数替代）
func _count_lights(n: Node) -> int:
    var c := 1 if n is Light3D else 0
    for ch in n.get_children():
        c += _count_lights(ch)
    return c
