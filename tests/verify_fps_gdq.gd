extends SceneTree
## 【实验】GDQuest 参照层（scripts/fps/exp/fps_gdq_layers.gd）结构/数值断言。
## 运行：godot --headless --path . -s res://tests/verify_fps_gdq.gd
## 只验：关闭时与原管线逐位一致、各层方向/幅度/回正/帧率无关/确定性、导演开关与视角速率；手感好不好以制作人 F9 A/B 为准。

const Pipe := preload("res://scripts/fps/core/fps_pose_pipeline.gd")
const Layers := preload("res://scripts/fps/exp/fps_gdq_layers.gd")
const Director := preload("res://scripts/fps/fps_director.gd")

var checks := 0
var failed := 0


func check(ok: bool, msg: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("FAIL ", msg)


func _init() -> void:
    _run.call_deferred()


func _snap(ads := 0.0, sprint := 0.0, action := 0) -> Dictionary:
    return {"move": 0, "action": action, "action_t": 0.0, "action_p": 0.0, "ads": ads, "sprint": sprint,
            "crouch": 0.0, "air": 0.0, "land": 0.0, "hit": 0.0, "hit_dir": Vector2.ZERO, "dead": false, "slot": 0}


## 跑 secs 秒；fps 可变；motion/events 由回调给
func _run_layers(L, secs: float, fps: int, motion: Dictionary, snap: Dictionary = {}, events_at_start: Array = []) -> void:
    var dt := 1.0 / fps
    var n := int(round(secs * fps))
    for i in n:
        L.step(dt, snap if not snap.is_empty() else _snap(), motion, events_at_start if i == 0 else [])


func _ev(name: StringName, data := {}) -> Array:
    return [{"name": name, "data": data}]


func _run() -> void:
    await process_frame
    t_off_identical()
    t_idle_identity()
    t_look_sway()
    t_fps_independent()
    t_walk()
    t_fire()
    t_dry_and_land()
    t_trigger()
    t_determinism()
    t_director_switch()
    print("[FPS-GDQ] checks=%d failed=%d" % [checks, failed])
    print("FPS_GDQ_DONE %d/%d" % [checks - failed, failed])
    quit(1 if failed > 0 else 0)


func t_off_identical() -> void:
    var a := Pipe.new()
    var b := Pipe.new()
    a.reset(false)
    b.reset(false)
    var same := true
    var ev0 := _ev(&"shot", {"jitter": Vector2(0.3, -0.2)})
    for i in 240:
        var evs: Array = ev0 if i == 10 else []
        var m := {"speed": 3.0 if i < 120 else 0.0, "yaw_rate": 200.0, "vy": -2.0}
        var xa: Transform3D = a.step(1.0 / 60.0, _snap(), m, evs)
        var xb: Transform3D = b.step(1.0 / 60.0, _snap(), m, evs)
        if not xa.is_equal_approx(xb) or xa.origin != xb.origin:
            same = false
    check(same, "关闭时（gdq=null）输出逐位一致，多余的运动键被忽略")
    var L := Layers.new()
    var c := Pipe.new()
    c.reset(false)
    c.gdq = L
    var d := Pipe.new()
    d.reset(false)
    var diff := false
    for i in 60:
        var m2 := {"speed": 4.0, "yaw_rate": 150.0}
        if not (c.step(1.0 / 60.0, _snap(), m2, []) as Transform3D).origin.is_equal_approx((d.step(1.0 / 60.0, _snap(), m2, []) as Transform3D).origin):
            diff = true
    check(diff, "开启后确实改变了输出")
    # 强度：gain=0 ≡ 关；gain=0.5 的偏移约为 gain=1 的一半
    var o1: Vector3 = Vector3.ZERO
    var o5: Vector3 = Vector3.ZERO
    var o0: Vector3 = Vector3.ZERO
    var base: Vector3 = Vector3.ZERO
    var pp: Array = []
    for gk in [1.0, 0.5, 0.0, -1.0]:
        var q := Pipe.new()
        q.reset(false)
        if gk >= 0.0:
            q.gdq = Layers.new()
            q.gdq_gain = gk
        var last := Transform3D.IDENTITY
        for i in 90:
            last = q.step(1.0 / 60.0, _snap(), {"speed": 4.0, "yaw_rate": 150.0}, [])
        pp.append(last.origin)
    base = pp[3]
    o1 = (pp[0] as Vector3) - base
    o5 = (pp[1] as Vector3) - base
    o0 = (pp[2] as Vector3) - base
    check(o0.length() < 1.0e-6, "gain=0：与关闭一致")
    check(o1.length() > 1.0e-4 and absf(o5.length() / o1.length() - 0.5) < 0.12, "gain=0.5：偏移约为标准的一半（%.3f）" % (o5.length() / maxf(o1.length(), 1.0e-9)))


func t_idle_identity() -> void:
    var L := Layers.new()
    _run_layers(L, 2.0, 60, {"speed": 0.0, "yaw_rate": 0.0, "pitch_rate": 0.0, "vy": 0.0})
    check(L.xf.origin.length() < 1.0e-6 and L.xf.basis.is_equal_approx(Basis.IDENTITY), "站立不动：实验层输出恒等（不会凭空漂）")
    check(L.trigger == 0.0, "站立不动：扳机为 0")


func t_look_sway() -> void:
    # 向右转头（Godot 里 yaw 减小 → 负速率）：枪口应相对视角向左滞后（+y），夹在 ±SWAY_MAX_YAW
    var L := Layers.new()
    _run_layers(L, 1.0, 120, {"yaw_rate": -150.0})
    var want := 150.0 * Layers.SWAY_GAIN_YAW
    check(absf(L.parts["sway_yaw"] - want) < want * 0.03, "转头稳态偏航滞后≈速率×增益（%.2f vs %.2f）" % [L.parts["sway_yaw"], want])
    check(L.parts["sway_yaw"] > 0.0, "向右转头 → 枪口向左滞后（符号）")
    check((L.parts["rot"] as Vector3).y > 0.0 and (L.parts["pos"] as Vector3).x < 0.0, "偏航滞后：枪口偏左 + 枪身偏左")
    var L2 := Layers.new()
    _run_layers(L2, 1.0, 120, {"yaw_rate": -900.0, "pitch_rate": 900.0})
    check(absf(L2.parts["sway_yaw"]) <= Layers.SWAY_MAX_YAW + 1.0e-4, "偏航夹在上限内")
    check(absf(L2.parts["sway_pitch"]) <= Layers.SWAY_MAX_PITCH + 1.0e-4, "俯仰夹在上限内")
    check(L2.parts["sway_pitch"] < 0.0, "向上抬头 → 枪口向下滞后")
    var L3 := Layers.new()
    _run_layers(L3, 1.0, 120, {"yaw_rate": -150.0}, _snap(1.0))
    check(absf((L3.parts["rot"] as Vector3).y) < absf((L.parts["rot"] as Vector3).y) * 0.35, "机瞄时惯性只留一小部分")
    # 停止转头后回正：0.6s 内回到 <3% 峰值
    var pk := absf(L.parts["sway_yaw"])
    _run_layers(L, 0.6, 120, {"yaw_rate": 0.0})
    check(absf(L.parts["sway_yaw"]) < pk * 0.03, "停止转头 0.6s 内回正")


func t_fps_independent() -> void:
    var vals := []
    for fps in [30, 60, 144, 240]:
        var L := Layers.new()
        _run_layers(L, 0.5, fps, {"yaw_rate": -120.0, "speed": 3.0, "vy": -2.0})
        vals.append([L.parts["sway_yaw"], L.parts["walk_w"], (L.parts["pos"] as Vector3).y])
    var ok := true
    for v in vals:
        if absf(v[0] - vals[0][0]) > 0.02 or absf(v[1] - vals[0][1]) > 0.02 or absf(v[2] - vals[0][2]) > 0.0006:
            ok = false
    check(ok, "30/60/144/240 fps 下惯性/走路权重/垂直量一致 %s" % str(vals))


func t_walk() -> void:
    var L := Layers.new()
    var pk_x := 0.0
    var pk_y := 0.0
    for i in 240:
        L.step(1.0 / 120.0, _snap(), {"speed": 4.5}, [])
        if i > 60:
            pk_x = maxf(pk_x, absf((L.parts["pos"] as Vector3).x))
            pk_y = maxf(pk_y, absf((L.parts["pos"] as Vector3).y))
    check(L.parts["walk_w"] > 0.99, "走路权重淡入到满")
    check(pk_x > Layers.WALK_POS.x * 0.9 and pk_x < Layers.WALK_POS.x * 1.1, "走路横摆幅度≈常量（%.4f）" % pk_x)
    check(pk_y > 0.0 and pk_y < Layers.WALK_POS.y * 1.1, "走路竖向幅度不超常量")
    var S := Layers.new()
    _run_layers(S, 1.0, 120, {"speed": 6.0}, _snap(0.0, 1.0))
    check(S.parts["walk_w"] < 0.01, "冲刺时走路层让位")
    var A := Layers.new()
    _run_layers(A, 1.0, 120, {"speed": 4.5}, _snap(0.0, 0.0, 6))
    check(A.parts["walk_w"] < 0.4, "近战/换弹等动作期间走路层压低")
    var W := Layers.new()
    _run_layers(W, 1.0, 120, {"speed": 4.5}, _snap(1.0))
    var ax := 0.0
    for i in 120:
        W.step(1.0 / 120.0, _snap(1.0), {"speed": 4.5}, [])
        ax = maxf(ax, absf((W.parts["pos"] as Vector3).x))
    check(ax < pk_x * 0.3, "机瞄走路只留一点点")


func t_fire() -> void:
    var L := Layers.new()
    var pk_back := 0.0
    var pk_pitch := 0.0
    var t_pk := 0.0
    var evs := _ev(&"shot", {"jitter": Vector2.ZERO})
    for i in 120:
        L.step(1.0 / 120.0, _snap(), {}, evs if i == 0 else [])
        var p: Vector3 = L.parts["pos"]
        if p.z > pk_back:
            pk_back = p.z
            t_pk = i / 120.0
        pk_pitch = maxf(pk_pitch, (L.parts["rot"] as Vector3).x)
    check(pk_back > 0.004 and pk_back < 0.020, "追加后坐峰值 4~20mm（%.4f）" % pk_back)
    check(pk_pitch > 0.4 and pk_pitch < 2.5, "追加俯仰峰值 0.4~2.5°（%.2f）" % pk_pitch)
    check(t_pk > 0.015 and t_pk < 0.06, "峰值时刻 15~60ms（GDQuest 约 70ms；%.3f）" % t_pk)
    # 回正：0.30s 内回到 <0.5mm
    _run_layers(L, 0.0, 120, {})
    var rest := 0.0
    for i in int(0.30 * 120):
        L.step(1.0 / 120.0, _snap(), {}, [])
    rest = (L.parts["pos"] as Vector3).length()
    check(rest < 0.0005, "0.5s 内追加后坐回正（残余 %.5f）" % rest)
    # 与原管线叠加后总量
    var P := Pipe.new()
    P.reset(false)
    P.gdq = Layers.new()
    var base := Pipe.new()
    base.reset(false)
    var pk_c := 0.0
    var pk_b := 0.0
    for i in 120:
        var e: Array = evs if i == 0 else []
        var xc: Transform3D = P.step(1.0 / 120.0, _snap(), {}, e)
        var xb: Transform3D = base.step(1.0 / 120.0, _snap(), {}, e)
        pk_c = maxf(pk_c, xc.origin.z)
        pk_b = maxf(pk_b, xb.origin.z)
    check(pk_c > pk_b * 1.5 and pk_c < pk_b * 3.2, "叠加后单发后坐总量约 ×1.5~3.2（原 %.4f → %.4f）" % [pk_b, pk_c])
    # ADS 缩小
    var Ladsrun := Layers.new()
    var pk_ads := 0.0
    for i in 60:
        Ladsrun.step(1.0 / 120.0, _snap(1.0), {}, evs if i == 0 else [])
        pk_ads = maxf(pk_ads, (Ladsrun.parts["pos"] as Vector3).z)
    check(pk_ads < pk_back * 0.75, "机瞄后坐更小")


func t_dry_and_land() -> void:
    var L := Layers.new()
    var pk := 0.0
    var cross := 0
    var last := 0.0
    for i in 90:
        L.step(1.0 / 120.0, _snap(), {}, _ev(&"dry_fire") if i == 0 else [])
        var z: float = (L.parts["rot"] as Vector3).z
        pk = maxf(pk, absf(z))
        if z * last < 0.0:
            cross += 1
        if absf(z) > 1.0e-4:
            last = z
    check(pk > 0.5 and pk <= Layers.SHAKE_ROLL + 0.01, "空枪抖动滚转峰值在 (0.5, %.1f]°（%.2f）" % [Layers.SHAKE_ROLL, pk])
    check(cross >= 2, "空枪抖动至少来回两次（过零 %d）" % cross)
    for i in int(0.5 * 120):
        L.step(1.0 / 120.0, _snap(), {}, [])
    check((L.parts["rot"] as Vector3).length() < 0.02, "空枪抖动结束后归零")
    var G := Layers.new()
    var low := 0.0
    for i in 60:
        G.step(1.0 / 120.0, _snap(), {}, _ev(&"land", {"strength": 0.5}) if i == 0 else [])
        low = minf(low, (G.parts["pos"] as Vector3).y)
    check(low < -0.003 and low > -0.04, "落地追加下沉 3~40mm（%.4f）" % low)
    for i in 120:
        G.step(1.0 / 120.0, _snap(), {}, [])
    check((G.parts["pos"] as Vector3).length() < 0.0005, "落地 1.0s 内回正")


func t_trigger() -> void:
    var L := Layers.new()
    var shot := _ev(&"shot", {"jitter": Vector2.ZERO})
    var t_up := -1.0
    for i in 30:
        L.step(1.0 / 120.0, _snap(), {}, shot if i == 0 else [])
        if L.trigger >= 0.999 and t_up < 0.0:
            t_up = i / 120.0
    check(t_up > 0.0 and t_up < 0.04, "扳机 40ms 内扣到底（%.3f）" % t_up)
    for i in 60:
        L.step(1.0 / 120.0, _snap(), {}, [])
    check(L.trigger == 0.0, "单发后 0.5s 内松开")
    # 全自动 0.1s 间隔：扳机始终保持较高
    var M := Layers.new()
    var mn := 1.0
    for i in 120:
        M.step(1.0 / 120.0, _snap(), {}, shot if i % 12 == 0 else [])
        if i > 20:
            mn = minf(mn, M.trigger)
    check(mn > 0.4, "全自动连发扳机不会每发都松到底（最低 %.2f）" % mn)


func t_determinism() -> void:
    var a := Layers.new()
    var b := Layers.new()
    for i in 300:
        var m := {"yaw_rate": sin(i * 0.1) * 200.0, "pitch_rate": cos(i * 0.07) * 90.0, "speed": 3.0, "vy": sin(i * 0.05) * 3.0}
        var e: Array = _ev(&"shot", {"jitter": Vector2(0.2, 0.1)}) if i % 17 == 0 else []
        a.step(1.0 / 90.0, _snap(), m, e)
        b.step(1.0 / 90.0, _snap(), m, e)
    check(a.xf == b.xf, "同一输入两次运行逐位相同（无随机）")


func t_director_switch() -> void:
    var d = Director.new()
    d.pipe.reset(false)
    check(d.pipe.gdq == null and not d.gdq_on, "导演未进树（未跑 _ready）时：增强层未挂")
    d.set_gdq(true)
    check(d.pipe.gdq != null and d.gdq_on, "set_gdq(true) 挂上实验层")
    d.set_gdq(false)
    check(d.pipe.gdq == null and not d.gdq_on, "set_gdq(false) 摘掉实验层")
    var src := GDScript.new()
    src.source_code = "extends Node\nvar _yaw := 0.0\nvar _pitch := 0.0\n"
    src.reload()
    var pl := Node.new()
    pl.set_script(src)
    d.player = pl
    var m0: Dictionary = d._motion(1.0 / 60.0, {"speed": 0.0, "vy": 0.0})
    check(not m0.has("yaw_rate"), "第一帧没有速率（无基准）")
    pl._yaw = deg_to_rad(3.0)
    pl._pitch = deg_to_rad(-1.5)
    var m1: Dictionary = d._motion(1.0 / 60.0, {"speed": 2.0, "vy": -1.0})
    check(absf(float(m1["yaw_rate"]) - 180.0) < 0.5 and absf(float(m1["pitch_rate"]) + 90.0) < 0.5, "视角速率 °/s 换算正确（%s）" % str(m1))
    pl._yaw = deg_to_rad(179.0)
    d._look_yaw = -179.0
    var m2: Dictionary = d._motion(1.0 / 60.0, {"speed": 0.0})
    check(absf(float(m2["yaw_rate"])) <= 900.0, "跨 ±180° 回绕不产生尖峰")
    pl.free()
    # ---- P8 设置档位：0 关 / 1 减弱 / 2 标准 ----
    var e = Director.new()
    e.apply_levels(2, 2)
    check(e.gdq_on and e.pipe.gdq != null and is_equal_approx(e.pipe.gdq_gain, 1.0) and is_equal_approx(e.hurt_intensity, 1.0), "标准：增强层开、强度 1、受击画面 1")
    e.apply_levels(1, 1)
    check(e.gdq_on and is_equal_approx(e.pipe.gdq_gain, 0.5) and is_equal_approx(e.hurt_intensity, 0.5), "减弱：强度 0.5")
    e.apply_levels(0, 0)
    check(not e.gdq_on and e.pipe.gdq == null and is_equal_approx(e.hurt_intensity, 0.0), "关：增强层摘掉、受击画面 0")
    e.apply_levels(0, 0)
    check(not e.gdq_on, "同档位重复应用无副作用")
    e.free()
    var f = Director.new()
    f.apply_levels(2, 2, true)
    check(not f.gdq_on and f.pipe.gdq == null, "环境变量 CQB_FPS_GDQ=0：启动即关（设置为标准也不开）")
    f.free()
    d.free()
