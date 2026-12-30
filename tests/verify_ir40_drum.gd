extends Node3D
## ir40 转轮推进呈现的最小行为契约：
## 1) drum_ir40 件被引用为 _drum（launcher 建模分支生效）；
## 2) 击发账（_drum_index）逐发累加，目标角 = 72°×n；
## 3) 推进缓出到位（半途角 < 目标角，SPIN_TIME 后精确 72°×n，不欠帧）；
## 4) 换弹/整匣结算不动（mag_size=5）。
## 纯呈现层切片；专属手臂模型未做（路由表显式标记）。

const Ir40DrumPresent = preload("res://scripts/fps/launcher/ir40_drum_present.gd")

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var cam := Camera3D.new()
    add_child(cam)
    var w := Weapon.new()
    add_child(w)
    w.setup(null, cam, WeaponData.make("ir40"), null)

    # 1. 结构
    var drum := w.get("_drum") as Node3D
    ok(drum != null, "转轮件已引用（drum_ir40 → _drum）")
    ok(drum != null and absf(drum.rotation.z) < 0.001, "静止时转轮零位")

    # 2. 击发账与推进几何（直接驱动武器层的推进钩子；try_fire 需要真 Player 视线，
    #    弹道/声响由既有系统与 verify 覆盖——这里只验呈现层的账与角）
    var dt := 1.0 / 60.0
    w._drum_index += 1
    w._drum_spin = 0.0
    w.update(dt, 0.0, true)
    var half_target: float = Ir40DrumPresent.target_angle(1) * Ir40DrumPresent.eased(dt / Ir40DrumPresent.SPIN_TIME)
    ok(absf(drum.rotation.z - half_target) < 0.02, "击发后第一帧：缓出起步（未瞬时到位）")
    for i in int(Ir40DrumPresent.SPIN_TIME * 60.0) + 2:
        w.update(dt, 0.0, true)
    ok(absf(drum.rotation.z - Ir40DrumPresent.target_angle(1)) < 0.001,
        "推进完成：精确 72°（%.1f°）" % [absf(drum.rotation.z) * 180.0 / PI])

    # 3. 连发两发：目标角累计 144°，方向一致（负向换巢）
    w._drum_index += 2
    w._drum_spin = 0.0
    for i in int(Ir40DrumPresent.SPIN_TIME * 60.0) + 2:
        w.update(dt, 0.0, true)
    ok(absf(drum.rotation.z - Ir40DrumPresent.target_angle(3)) < 0.001,
        "三发累计：精确 216°（72°×3，负向换巢）")

    # 4. 弹药权威不动：换弹走整匣制，弹数与转轮账互不干扰
    var mag_before := int(w.ammo_in_mag)
    w.start_reload()
    var total: float = w.data.reload_time
    for i in int(total * 60.0) + 3:
        w.update(dt, 0.0, true)
    ok(not bool(w.is_reloading), "整匣换弹结束（弹药结算原路径）")
    ok(int(w.ammo_in_mag) == 5 and mag_before <= 5, "五巢满（mag_size=5，结算未被呈现层触碰）")
    ok(absf(drum.rotation.z - Ir40DrumPresent.target_angle(3)) < 0.001, "换弹不动转轮账（计数仍 3 发）")
    print("[IR40-DRUM] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
