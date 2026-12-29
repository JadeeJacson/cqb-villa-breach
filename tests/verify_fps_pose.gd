extends Node
## 第一人称姿态管线（scripts/fps/core/fps_pose_pipeline.gd）headless 回归：
## 逐帧连续性（跨状态切换不跳变）、帧率无关、有界、后坐/落地回正、冲刺压枪、ADS 压低、动作姿态端点。

const Machine := preload("res://scripts/fps/core/fps_state_machine.gd")
const Profile := preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Pipe := preload("res://scripts/fps/core/fps_pose_pipeline.gd")

var _checks := 0
var _failed := 0


func check(ok: bool, msg: String) -> void:
    _checks += 1
    if not ok:
        _failed += 1
        print("[FPS-POSE] FAIL: ", msg)


func _ready() -> void:
    t_enums()
    t_pose_math()
    t_recoil()
    t_handling()
    t_land()
    t_actions()
    t_sprint_ads()
    t_hit()
    t_continuity()
    t_framerate()
    t_determinism()
    print("[FPS-POSE] checks=%d failed=%d" % [_checks, _failed])
    get_tree().quit(1 if _failed > 0 else 0)


func mk_machine(seed_value: int = 1) -> Machine:
    var m := Machine.new(Profile.ak(), seed_value)
    var mag := [30]
    m.mag_query = func() -> int: return mag[0]
    m.reserve_query = func() -> int: return 90
    return m


## 以固定 dt 推进状态机 + 管线，返回每一帧的 xf 序列
func run(m: Machine, pipe: Pipe, seconds: float, dt: float, inp: Dictionary, log: Array = []) -> Array:
    var n := int(round(seconds / dt))
    for i in n:
        var evs := m.step(dt, inp)
        pipe.step(dt, m.snapshot(), {"speed": float(inp.get("speed", 0.0))}, evs)
        log.append(pipe.xf)
    return log


func max_step(frames: Array) -> Vector2:
    ## (最大位移跳变 米, 最大转角跳变 度)
    var mp := 0.0
    var mr := 0.0
    for i in range(1, frames.size()):
        var a: Transform3D = frames[i - 1]
        var b: Transform3D = frames[i]
        mp = maxf(mp, a.origin.distance_to(b.origin))
        mr = maxf(mr, rad_to_deg((a.basis.get_rotation_quaternion().inverse() * b.basis.get_rotation_quaternion()).get_angle()))
    return Vector2(mp, mr)


func max_extent(frames: Array) -> Vector2:
    var mp := 0.0
    var mr := 0.0
    for f in frames:
        var x: Transform3D = f
        mp = maxf(mp, x.origin.length())
        mr = maxf(mr, rad_to_deg(x.basis.get_rotation_quaternion().get_angle()))
    return Vector2(mp, mr)


func t_enums() -> void:
    var A = Machine.Action
    check(Pipe.A_NONE == A.NONE and Pipe.A_DRAW == A.DRAW and Pipe.A_HOLSTER == A.HOLSTER and Pipe.A_FIRE == A.FIRE, "action enum 0-3 matches state machine")
    check(Pipe.A_RELOAD_TAC == A.RELOAD_TAC and Pipe.A_RELOAD_EMPTY == A.RELOAD_EMPTY and Pipe.A_MELEE == A.MELEE, "action enum 4-6 matches")
    check(Pipe.A_THROW == A.THROW and Pipe.A_INTERACT == A.INTERACT and Pipe.A_INSPECT == A.INSPECT, "action enum 7-9 matches")


func t_pose_math() -> void:
    var x := Pipe.pose_xf(Vector3.ZERO, Vector3.ZERO)
    check(x.is_equal_approx(Transform3D.IDENTITY), "zero pose is identity")
    var r := Pipe.pose_xf(Vector3.ZERO, Vector3(0, 30, 0))
    var pivot_world := r * Pipe.PIVOT
    check(pivot_world.distance_to(Pipe.PIVOT) < 1e-5, "rotation keeps pivot fixed")
    var q := Pipe.pose_xf(Vector3(0.1, 0.0, 0.0), Vector3.ZERO)
    check((q * Vector3.ZERO).distance_to(Vector3(0.1, 0, 0)) < 1e-6, "pure translation")
    # +y 枪口向左：向前的向量 (0,0,-1) 经偏航后 x<0
    var fwd := Pipe.pose_xf(Vector3.ZERO, Vector3(0, 20, 0)).basis * Vector3(0, 0, -1)
    check(fwd.x < -0.2, "positive yaw turns muzzle left")
    var up := Pipe.pose_xf(Vector3.ZERO, Vector3(10, 0, 0)).basis * Vector3(0, 0, -1)
    check(up.y > 0.1, "positive pitch lifts muzzle")


func t_recoil() -> void:
    var m := mk_machine()
    var p := Pipe.new()
    p.reset(false)
    var idle := run(m, p, 0.3, 1.0 / 60.0, {})
    check(max_extent(idle).x < 1e-4 and max_extent(idle).y < 1e-3, "idle is still")
    # 单发
    p.on_shot(Vector2(0.0, 0.0), 0.0)
    var one := run(m, p, 0.6, 1.0 / 60.0, {})
    var ext := max_extent(one)
    check(ext.y > 0.4 and ext.y < 2.6, "single shot pitch peak %.2f deg in [0.4,2.6]" % ext.y)
    check(ext.x > 0.002 and ext.x < 0.02, "single shot back %.4f m in [2mm,2cm]" % ext.x)
    var last: Transform3D = one[one.size() - 1]
    check(last.origin.length() < 5e-4 and rad_to_deg(last.basis.get_rotation_quaternion().get_angle()) < 0.05, "single shot settles within 0.6s")
    # ADS 后坐更小
    var p2 := Pipe.new()
    p2.reset(false)
    var m2 := mk_machine()
    run(m2, p2, 0.5, 1.0 / 60.0, {"ads": true})
    p2.on_shot(Vector2.ZERO, 1.0)
    var ads_one := run(m2, p2, 0.6, 1.0 / 60.0, {"ads": true})
    check(max_extent(ads_one).y < ext.y, "ads recoil smaller (%.2f < %.2f)" % [max_extent(ads_one).y, ext.y])
    # 持续连发有界
    var m3 := mk_machine()
    var p3 := Pipe.new()
    p3.reset(false)
    var burst := run(m3, p3, 3.0, 1.0 / 60.0, {"fire": true})
    var be := max_extent(burst)
    check(be.y <= Pipe.RECOIL_MAX_PITCH + 3.0 and be.x <= 0.1, "sustained fire bounded pitch %.2f pos %.3f" % [be.y, be.x])
    var tail := run(m3, p3, 0.8, 1.0 / 60.0, {})
    var te: Transform3D = tail[tail.size() - 1]
    check(te.origin.length() < 1e-3 and rad_to_deg(te.basis.get_rotation_quaternion().get_angle()) < 0.1, "recoil returns after burst")


func t_land() -> void:
    var m := mk_machine()
    var p := Pipe.new()
    p.reset(false)
    run(m, p, 0.3, 1.0 / 60.0, {"on_floor": false, "vy": -12.0})
    var land := run(m, p, 0.8, 1.0 / 60.0, {"on_floor": true, "vy": 0.0})
    var ext := max_extent(land)
    check(ext.x > 0.003 and ext.x < 0.06, "landing dip %.4f m in range" % ext.x)
    var last: Transform3D = land[land.size() - 1]
    check(last.origin.length() < 2e-3, "landing settles (%.5f)" % last.origin.length())
    # 起跳不会甩飞
    var m2 := mk_machine()
    var p2 := Pipe.new()
    p2.reset(false)
    var air := run(m2, p2, 1.0, 1.0 / 60.0, {"on_floor": false, "vy": 5.0})
    check(max_extent(air).x < 0.05 and max_extent(air).y < 6.0, "airborne bounded")


func t_actions() -> void:
    # 拔枪：从低位升到零；收枪：升到低位
    var m := mk_machine()
    var p := Pipe.new()
    p.reset(true)
    m.start_draw()
    var draw := run(m, p, 0.7, 1.0 / 60.0, {})
    var first: Transform3D = draw[0]
    var last: Transform3D = draw[draw.size() - 1]
    check(first.origin.y < -0.10, "draw starts low (%.3f)" % first.origin.y)
    check(last.origin.length() < 1e-3 and rad_to_deg(last.basis.get_rotation_quaternion().get_angle()) < 0.05, "draw ends at rest")
    var dm := max_step(draw)
    check(dm.x < 0.03 and dm.y < 4.5, "draw smooth step %.4f m %.2f deg" % [dm.x, dm.y])
    var hol: Array = []
    m.request(&"switch", 1)
    var evs := m.step(0.0, {})
    # 收枪到 0.22s 结束
    run(m, p, 0.22, 1.0 / 60.0, {}, hol)
    var hl: Transform3D = hol[hol.size() - 1]
    check(hl.origin.y < -0.10, "holster ends low (%.3f)" % hl.origin.y)
    # 近战：峰值在 hit 标记附近、全程小幅、结束回零
    var mm := mk_machine()
    var pm := Pipe.new()
    pm.reset(false)
    mm.request(&"melee")
    var mel := run(mm, pm, 0.8, 1.0 / 120.0, {})
    var best := 0
    var best_z := 0.0
    for i in mel.size():
        var z: float = (mel[i] as Transform3D).origin.z
        if z < best_z:
            best_z = z
            best = i
    var t_peak := float(best) / 120.0
    check(absf(t_peak - 0.15) < 0.06, "melee thrust peaks near the hit marker (%.3f s)" % t_peak)
    var wind := 0.0
    for i in range(0, 15):
        wind = maxf(wind, (mel[i] as Transform3D).origin.z)
    check(wind < 0.06, "melee wind-up small (%.3f m)" % wind)
    var ml: Transform3D = mel[mel.size() - 1]
    check(ml.origin.length() < 1e-3, "melee returns to rest")
    var me := max_extent(mel)
    check(me.x < 0.30 and me.y < 25.0, "melee bounded %.3f m %.1f deg" % [me.x, me.y])
    # 投掷：下沉后回正
    var mt := mk_machine()
    var pt := Pipe.new()
    pt.reset(false)
    mt.request(&"throw")
    var thr := run(mt, pt, 1.0, 1.0 / 60.0, {})
    check(max_extent(thr).x > 0.05 and (thr[thr.size() - 1] as Transform3D).origin.length() < 1e-3, "throw dips then returns")


func t_sprint_ads() -> void:
    var m := mk_machine()
    var p := Pipe.new()
    p.reset(false)
    var sp := run(m, p, 1.0, 1.0 / 60.0, {"sprint": true, "speed": 6.5})
    var e := max_extent(sp)
    check(e.y > 20.0 and e.y < 45.0, "sprint pose cant %.1f deg" % e.y)
    check(e.x < 0.25, "sprint offset bounded %.3f m" % e.x)
    var stop := run(m, p, 0.6, 1.0 / 60.0, {})
    var sl: Transform3D = stop[stop.size() - 1]
    check(sl.origin.length() < 2e-3, "sprint pose released")
    # ADS：冲刺姿态不叠加
    var m2 := mk_machine()
    var p2 := Pipe.new()
    p2.reset(false)
    var ads := run(m2, p2, 0.6, 1.0 / 60.0, {"ads": true, "speed": 4.0})
    check(max_extent(ads).x < 1e-3, "ads walk leaves pipeline at rest")


## 受击后仰（W5）：小伤害看得出、大伤害封顶、不抖成一团、结束回零；方向影响横向
func t_hit() -> void:
    for dmg in [10.0, 25.0, 50.0, 200.0]:
        var m := mk_machine()
        var p := Pipe.new()
        p.reset(false)
        run(m, p, 0.2, 1.0 / 60.0, {})
        m.on_damaged(dmg, Vector2(1, 0))
        var fr := run(m, p, 0.8, 1.0 / 60.0, {})
        var e := max_extent(fr)
        if dmg == 10.0:
            check(e.x > 0.003 and e.y > 1.5, "small hit visible %.4f m / %.2f deg" % [e.x, e.y])
        check(e.x < 0.040 and e.y < 7.0, "hit %.0f capped %.4f m / %.2f deg" % [dmg, e.x, e.y])
        var st := max_step(fr)
        check(st.x < 0.012 and st.y < 2.5, "hit %.0f smooth step %.4f m / %.2f deg" % [dmg, st.x, st.y])
        var last: Transform3D = fr[fr.size() - 1]
        check(last.origin.length() < 5e-4, "hit %.0f settles" % dmg)
    # 方向：来自右侧与左侧横向位移符号相反
    var xs: Array = []
    for d in [Vector2(1, 0), Vector2(-1, 0)]:
        var m2 := mk_machine()
        var p2 := Pipe.new()
        p2.reset(false)
        m2.on_damaged(30.0, d)
        var f2 := run(m2, p2, 0.3, 1.0 / 60.0, {})
        var mx := 0.0
        for f in f2:
            var o: Vector3 = (f as Transform3D).origin
            if absf(o.x) > absf(mx):
                mx = o.x
        xs.append(mx)
    check(xs[0] * xs[1] < 0.0, "hit direction flips lateral kick (%.4f vs %.4f)" % [xs[0], xs[1]])


## 把一堆随机输入灌进去：每帧跳变有限、整体有界
func t_continuity() -> void:
    for dt in [1.0 / 240.0, 1.0 / 120.0, 1.0 / 60.0, 1.0 / 30.0]:
        var m := mk_machine(7)
        var p := Pipe.new()
        p.reset(true)
        m.start_draw()
        var r := RandomNumberGenerator.new()
        r.seed = 99
        var frames: Array = []
        var inp := {}
        var t := 0.0
        var nxt := 0.0
        while t < 40.0:
            if t >= nxt:
                nxt = t + r.randf_range(0.1, 0.8)
                inp = {"fire": r.randf() < 0.4, "ads": r.randf() < 0.4, "sprint": r.randf() < 0.3, "crouch": r.randf() < 0.15,
                    "speed": r.randf_range(0.0, 7.0), "on_floor": r.randf() > 0.1, "vy": r.randf_range(-12.0, 6.0)}
                var k: StringName = [&"reload", &"melee", &"throw", &"inspect", &"switch", &"interact"][r.randi() % 6]
                if r.randf() < 0.5:
                    m.request(k, r.randi() % 3)
            var evs := m.step(dt, inp)
            p.step(dt, m.snapshot(), {"speed": float(inp["speed"])}, evs)
            frames.append(p.xf)
            t += dt
        var ms := max_step(frames)
        var ex := max_extent(frames)
        # 每帧跳变上限 = 固定量化误差 + 速度上限×帧长；最快的一段是近战出击（≈3.4 m/s、≈560°/s），其余远低于此
        var lim_p: float = 0.012 + 4.5 * maxf(dt, 1.0 / 120.0)
        var lim_r: float = 1.5 + 620.0 * maxf(dt, 1.0 / 120.0)
        check(ms.x < lim_p, "dt=%.4f max pos step %.4f < %.4f" % [dt, ms.x, lim_p])
        check(ms.y < lim_r, "dt=%.4f max rot step %.2f < %.2f" % [dt, ms.y, lim_r])
        check(ex.x < 0.45 and ex.y < 70.0, "dt=%.4f bounded extent %.3f m %.1f deg" % [dt, ex.x, ex.y])


## 同一段输入在不同帧率下，同一时刻的姿态应一致（允许 1 个状态机 tick 的差）
func t_framerate() -> void:
    var samples := {}
    for dt in [1.0 / 120.0, 1.0 / 60.0, 1.0 / 30.0]:
        var m := mk_machine(3)
        var p := Pipe.new()
        p.reset(false)
        var inp := {"sprint": true, "speed": 6.0}
        run(m, p, 0.5, dt, inp)
        m.request(&"melee")
        var fr := run(m, p, 1.0, dt, {"speed": 0.0})
        samples[dt] = fr[fr.size() - 1]
        var mid: Transform3D = fr[int(round(0.25 / dt)) - 1]
        samples[str(dt) + "mid"] = mid
    var a: Transform3D = samples[1.0 / 120.0]
    for dt in [1.0 / 60.0, 1.0 / 30.0]:
        var b: Transform3D = samples[dt]
        check(a.origin.distance_to(b.origin) < 2e-3, "end pose same at dt=%.4f (%.5f)" % [dt, a.origin.distance_to(b.origin)])
    var am: Transform3D = samples[str(1.0 / 120.0) + "mid"]
    for dt in [1.0 / 60.0, 1.0 / 30.0]:
        var bm: Transform3D = samples[str(dt) + "mid"]
        check(am.origin.distance_to(bm.origin) < 0.012, "mid pose same at dt=%.4f (%.5f)" % [dt, am.origin.distance_to(bm.origin)])


func t_determinism() -> void:
    var out: Array = []
    for k in 2:
        var m := mk_machine(5)
        var p := Pipe.new()
        p.reset(true)
        m.start_draw()
        var frames := run(m, p, 2.0, 1.0 / 60.0, {"fire": true, "ads": false, "speed": 3.0})
        out.append(frames)
    var same := true
    for i in out[0].size():
        if not (out[0][i] as Transform3D).is_equal_approx(out[1][i]):
            same = false
    check(same, "pipeline replay identical")


func t_handling() -> void:
    var kick := {}
    for id in ["ak","ar15","m870"]:
        var pipe := Pipe.new()
        pipe.handling = Pipe.HANDLING[id]
        pipe.feel = 1.0
        pipe.reset(false)
        pipe.on_shot(Vector2.ZERO,0.0)
        var at_30 := pipe.step(1.0/30,{}, {})
        kick[id] = pipe.parts.spring_pos.z
        pipe.reset(false)
        pipe.on_shot(Vector2.ZERO,0.0)
        for i in 4: pipe.step(1.0/120,{}, {})
        check(pipe.xf.is_equal_approx(at_30),id+" recoil cadence independence")
        for i in 120: pipe.step(1.0/120,{}, {})
        check(pipe.xf.is_equal_approx(Transform3D.IDENTITY),id+" settled")
        pipe.step(.2,{"clearance":1.0},{})
        check(pipe.parts.spring_pos.z>.05,id+" close wall retracts stock")
        pipe.step(.1,{"clearance":1.0,"ads":1.0},{})
        check(pipe.xf.is_equal_approx(Transform3D.IDENTITY),id+" sights exempt")
        pipe.reset(false)
        check(pipe.step(0.0,{},{}).is_equal_approx(Transform3D.IDENTITY),id+" no tuck after switch")
        var plain := Pipe.new()
        plain.reset(false)
        pipe.feel = 0.0
        for test in [pipe,plain]: test.on_shot(Vector2.ZERO,.5)
        check(pipe.step(.05,{"clearance":1.0},{})==plain.step(.05,{},{}),id+" off keeps old curve")
    check(kick.m870>kick.ak and kick.ak>kick.ar15,"three distinct impulses")
