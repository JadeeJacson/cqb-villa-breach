extends Node3D
## m490 折转双管动作机的最小行为契约：铰链结构重挂、开→抛壳→合拢的进度几何、
## 开铰期间不可开火、弹药结算仍走 Weapon 原路径（整匣制不变）。
## 纯呈现层切片（折转语义 + 枪口上翘几何）；专属手臂模型未做，显式标记见
## docs/WEAPONS-SPEC.md#weapon-routing-2026-10-25。

const M490BreakPresent = preload("res://scripts/fps/shotgun/m490_break_present.gd")

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    seed(20261025)
    Effects.level_root = self
    var cam := Camera3D.new()
    add_child(cam)
    cam.position = Vector3(0, 1.62, 0)
    var w := Weapon.new()
    add_child(w)
    w.setup(null, cam, WeaponData.make("m490"), null)

    # 1. 结构：枢轴存在，两管+护木已重挂到枢轴下（折转几何的前提）
    var pivot := w.get("_break_pivot") as Node3D
    ok(pivot != null, "折转枢轴已创建（m490 专属建模分支生效）")
    if pivot != null:
        var l := pivot.get_node_or_null("tube_m490_l")
        var r := pivot.get_node_or_null("tube_m490_r")
        var fw := pivot.get_node_or_null("forewood_m490")
        ok(l != null and r != null and fw != null, "两根管与前护木都在枢轴下（reparent 完成）")
        ok(absf(pivot.rotation.x) < 0.001, "静止时铰链全合（角度 0）")

    # 2. 空壳账前置：模拟「双管打一发剩一发」（直接设弹药——呈现层测试不进弹道栈，
    #    try_fire 需要真 Player 视线；击发时的抛壳由既有系统覆盖并有 verify 红线）
    var casings_before := Effects._casings.size()
    w.ammo_in_mag = 1
    ok(int(w.ammo_in_mag) == 1, "双管打一发剩一发（mag_size=2）")

    # 3. 换弹进度几何：25% 开到位、50% 保持、100% 合拢归零
    var casings_at_reload := Effects._casings.size()
    w.start_reload()
    ok(bool(w.is_reloading), "折转换弹开始（is_reloading）")
    ok(not w.can_fire(), "开铰期间不可开火（can_fire 被 is_reloading 挡住）")
    var dt := 1.0 / 60.0
    var total: float = w.data.reload_time
    for i in int(total * 0.25 / dt):
        w.update(dt, 0.0, true)
    ok(pivot != null and pivot.rotation.x <= -0.55, "进度 25%%：铰开到位（%.2f rad，枪口上翘）" % (pivot.rotation.x if pivot != null else 0.0))
    for i in int(total * 0.25 / dt):
        w.update(dt, 0.0, true)
    # 抛壳计数放在 50% 之后：int() 截断可能让前一段恰好停在 25% 线前一帧，
    # 抛壳发生在跨线的那一帧 —— 按设计时刻（开铰后第一次推进）对账，不按循环边界。
    ok(int(Effects._casings.size()) - casings_at_reload == 1, "开铰后恰好抛出 1 枚空壳（=已击发数）")
    ok(pivot != null and absf(pivot.rotation.x - M490BreakPresent.OPEN_ANGLE) < 0.01, "进度 50%：保持开铰（丢两发压两发窗口）")
    for i in int(total * 0.55 / dt) + 3:
        w.update(dt, 0.0, true)
    ok(not bool(w.is_reloading), "进度 100%：换弹结束")
    ok(pivot != null and absf(pivot.rotation.x) < 0.001, "合拢归位（角度回到 0，不欠最后一帧）")

    # 4. 弹药结算走 Weapon 原路径：整匣制，换完是满的 2 发
    ok(int(w.ammo_in_mag) == 2, "换弹后双管满（整匣结算未动）")
    ok(w.can_fire(), "合拢后恢复可开火")
    print("[M490-BREAK] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
