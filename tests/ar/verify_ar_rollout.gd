extends Node
## AR 家族时间轴推广验证（未注册套件，手动跑）：
##   godot --headless --path . tests/ar/verify_ar_rollout.tscn
## 覆盖 qbz / br01（各自数据文件）与 ar_longrail（与 ar15 共用数据）：
## ① 纯数据——采样对 ArProfile 语义锚点的对齐/连续性（断言风格同 ar15 样板）；
## ② 集成——真 Director + 真 AR 视图，三枪都走时间轴、弹药只在 mag_seat
## 落账一次、结束时弹匣归位；③ 共存——空 gun_id 视图保持存量快照路径不变。
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const View = preload("res://scripts/fps/ar/fps_ar_view.gd")
const Profile = preload("res://scripts/fps/ar/fps_ar_profile.gd")
const QbzTimeline = preload("res://scripts/fps/ar/fps_qbz_reload_timeline.gd")
const Br01Timeline = preload("res://scripts/fps/ar/fps_br01_reload_timeline.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
var checks := 0
var failures: Array[String] = []
func check(ok: bool, text: String) -> void:
    checks += 1
    if not ok: failures.append(text); print("FAIL ", text)

func make(gun: String, reload_time: float, mag_size: int) -> Dictionary:
    var r := {"wm":Fixtures.FakeWm.new(),"player":Fixtures.FakePlayer.new(),"rig":Fixtures.FakeRig.new(),"input":{}}
    add_child(r.wm);add_child(r.player);add_child(r.rig)
    for i in 3:
        var w = Fixtures.FakeWeapon.new()
        w.data.id = gun if i == 0 else "p17"
        w.data.model_kind = "rifle" if i == 0 else "pistol"
        w.data.rpm = 780.0; w.data.reload_time = reload_time; w.data.mag_size = mag_size
        var full: Array[int] = [mag_size, mag_size, mag_size]
        w.mags = full
        r.wm.add_child(w); r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new(); r.wm.add_child(r.d)
    r.d.input_source = func(key:String)->bool:return bool(r.input.get(key,false))
    var fam := gun if gun in ["br01", "qbz"] else "ar"
    var factory := func():
        var v = View.new(); v.use_v4 = true; v.optic_id = "sq01_frameless"
        v.family = fam; v.gun_id = gun; return v
    check(r.d.setup(r.wm, r.player, r.rig, factory), "setup real view for " + gun)
    r.d.set_gdq(false); r.d.set_process(false)
    r.wm.director = r.d; r.d.on_weapon_changed(); r.view = r.d.view
    return r

func step(r: Dictionary, seconds: float, dt := 1.0/120.0) -> void:
    for i in int(round(seconds/dt)):
        r.d.tick(dt)
        for w in r.wm.weapons: w._fire_cd = maxf(0, w._fire_cd - dt)

func dispose(r: Dictionary) -> void:
    r.wm.free(); r.player.free(); r.rig.free()

func prof_for(reload_time: float) -> Dictionary:
    var d = Fixtures.FakeData.new()
    d.reload_time = reload_time
    return Profile.make(d)

func _ready() -> void:
    t_data("qbz", func(t, dur, mk, e, s): return QbzTimeline.sample_reload(t, dur, mk, e, s),
        Vector3(0, -0.035, 0.014), QbzTimeline.PULL, QbzTimeline.PULL_DIST, 2.05)
    t_data("br01", func(t, dur, mk, e, s): return Br01Timeline.sample_reload(t, dur, mk, e, s),
        Vector3(0, -0.04, -0.11), Br01Timeline.PULL, Br01Timeline.PULL_DIST, 2.30)
    t_tac("qbz", 2.05, 30)
    t_tac("br01", 2.30, 20)
    t_tac("ar_longrail", 2.15, 30)
    t_empty_qbz()
    t_legacy_coexist()
    t_fingers("qbz", func(t, dur, mk, e, fs): return QbzTimeline.sample_fingers(t, dur, mk, e, fs), QbzTimeline.PULL_DUR, 2.05)
    t_fingers("br01", func(t, dur, mk, e, fs): return Br01Timeline.sample_fingers(t, dur, mk, e, fs), Br01Timeline.PULL_DUR, 2.30)
    print("[AR-ROLLOUT] checks=", checks, " failed=", failures.size())
    get_tree().quit(1 if failures.size() > 0 else 0)

## ① 纯数据：锚点对齐与连续性（与 ar15 样板同断言口径，逐枪常量注入）
func t_data(gun: String, sample_fn: Callable, seated: Vector3, pull: Vector3, pull_dist: float, reload_time: float) -> void:
    var prof := prof_for(reload_time)
    var tac: Dictionary = prof.reload_tac
    var emp: Dictionary = prof.reload_empty
    var markers: Dictionary = tac.markers
    var dur := float(tac.dur)
    var seat := float(markers.mag_seat)
    var s0: Dictionary = sample_fn.call(0.0, dur, markers, false, seated)
    check(float(s0.present) == 0.0 and float(s0.grip_mag) == 0.0, gun + " t=0 present/grip zero")
    check((s0.mag_xf as Transform3D).origin.is_equal_approx(seated), gun + " t=0 mag seated")
    var s_end: Dictionary = sample_fn.call(dur, dur, markers, false, seated)
    check(float(s_end.present) == 0.0 and float(s_end.grip_mag) == 0.0, gun + " t=dur present/grip zero")
    check((s_end.mag_xf as Transform3D).origin.is_equal_approx(seated), gun + " t=dur mag seated")
    var pull_end := float(markers.mag_release) + 0.30
    var sp: Dictionary = sample_fn.call(pull_end - 0.001, dur, markers, false, seated)
    check((sp.mag_xf as Transform3D).origin.distance_to(seated + pull * pull_dist) < 0.004, gun + " pull end == display_pull end")
    var sc0: Dictionary = sample_fn.call(pull_end, dur, markers, false, seated)
    check(int(sc0.mag_mode) == 1 and float(sc0.carry_u) == 0.0, gun + " carry arc starts exactly at pull end")
    var sb: Dictionary = sample_fn.call(seat - 0.002, dur, markers, false, seated)
    check((sb.mag_xf as Transform3D).origin.distance_to(seated) < 0.012, gun + " insert reaches seated at mag_seat")
    var worst := 0.0
    var t := 0.0
    var prev_mode := -1
    var prev_origin := Vector3.INF
    var modes: Array[int] = []
    while t <= dur:
        var s: Dictionary = sample_fn.call(t, dur, markers, false, seated)
        check(float(s.present) >= 0.0 and float(s.present) <= 1.0, gun + " present in range")
        check(float(s.stroke) == 0.0, gun + " tac has no charge stroke")
        var mode := int(s.mag_mode)
        if mode != prev_mode:
            modes.append(mode); prev_mode = mode
        if mode == 0:
            var o := (s.mag_xf as Transform3D).origin
            if prev_origin != Vector3.INF:
                worst = maxf(worst, o.distance_to(prev_origin))
            prev_origin = o
        else:
            prev_origin = Vector3.INF
        t += 0.01
    check(worst < 0.02, gun + " weapon-space mag path continuous (worst step %.4f)" % worst)
    check(modes == [0, 1, 2, 1, 0], gun + " phase order weapon->carry->belt->carry->weapon %s" % str(modes))
    var em: Dictionary = emp.markers
    var edur := float(emp.dur)
    var charge := float(em.charge_handle)
    var sc: Dictionary = sample_fn.call(charge, edur, em, true, seated)
    check(float(sc.stroke) > 0.95, gun + " empty: stroke peaks at charge_handle marker")
    var se: Dictionary = sample_fn.call(edur, edur, em, true, seated)
    check(float(se.stroke) == 0.0 and float(se.grip_handle) == 0.0 and float(se.present) == 0.0, gun + " empty: all weights zero at end")
    check((se.mag_xf as Transform3D).origin.is_equal_approx(seated), gun + " empty: mag seated at end")

## ② 集成：战术换弹（导演驱动，逐枪真实 reload_time / mag_size）
func t_tac(gun: String, reload_time: float, mag_size: int) -> void:
    var r := make(gun, reload_time, mag_size)
    step(r, 0.5)
    check(r.view.use_timeline, gun + " view uses timeline")
    var prof := prof_for(reload_time)
    var markers: Dictionary = prof.reload_tac.markers
    var seat := float(markers.mag_seat)
    var pull_end := float(markers.mag_release) + 0.30
    r.weapon.ammo_in_mag = 7
    check(r.d.sm.request(&"reload"), gun + " tac reload accepted")
    step(r, pull_end - 0.02)
    var pulled := (r.view.magazine.transform.origin as Vector3).distance_to(r.view.mag_rest.origin)
    check(pulled > 0.20, gun + " mag physically pulled out (%.3f)" % pulled)
    step(r, seat - pull_end - 0.08)
    check(r.weapon.ammo_in_mag == 7 and r.weapon.finishes == 0, gun + " no ammo commit before mag_seat")
    step(r, reload_time - seat + 0.45)
    check(r.weapon.ammo_in_mag == mag_size and r.weapon.finishes == 1, gun + " seat commits exactly once")
    check(r.view.magazine.transform.is_equal_approx(r.view.mag_rest) and r.view.magazine.visible, gun + " reload finishes seated+visible")
    check(r.view.solver_failures.is_empty(), gun + " IK targets reachable " + str(r.view.solver_failures.slice(0, 1)))
    dispose(r)

## ② 集成：qbz 空仓换弹（牛犊式拉机柄段）
func t_empty_qbz() -> void:
    var r := make("qbz", 2.05, 30)
    step(r, 0.5)
    r.weapon.ammo_in_mag = 0
    check(r.d.sm.request(&"reload"), "qbz empty reload accepted")
    var prof := prof_for(2.05)
    var em: Dictionary = prof.reload_empty.markers
    var charge := float(em.charge_handle)
    step(r, charge - 0.12)
    check(not r.view.handle.position.is_equal_approx(r.view.handle_rest), "qbz charge handle stroked during empty reload")
    step(r, 0.85)
    check(r.weapon.finishes == 1, "qbz empty reload commits once")
    check(r.view.handle.position.is_equal_approx(r.view.handle_rest), "qbz charge handle returned at end")
    check(r.view.magazine.transform.is_equal_approx(r.view.mag_rest), "qbz empty reload finishes seated")
    check(r.view.solver_failures.is_empty(), "qbz IK targets reachable (empty) " + str(r.view.solver_failures.slice(0, 1)))
    dispose(r)

## ③ 共存：空 gun_id 视图走存量快照路径、行为不变（视图级直喂快照——
## 导演只按真实 id 路由，空 id 不是合法生产输入；存量路径的导演级回归
## 由 fps_ar 套件覆盖，其夹具不写 gun_id、视图默认走存量路径）。
func t_legacy_coexist() -> void:
    var v = View.new()
    v.use_v4 = true; v.optic_id = "sq01_frameless"
    add_child(v)
    check(not v.use_timeline, "empty gun_id view stays on legacy snapshot path")
    check(v.failure.is_empty(), "legacy view builds " + v.failure)
    for i in 216:
        v.sync_fps_snapshot({"action": A.RELOAD_TAC, "action_p": float(i) / 215.0, "ads": 0.0}, 0.01)
    check(v.magazine.transform.is_equal_approx(v.mag_rest) and v.magazine.visible, "legacy finishes seated+visible")
    check(v.solver_failures.is_empty(), "legacy IK targets reachable " + str(v.solver_failures.slice(0, 1)))
    v.free()

## ⑦ 手指层（数据，逐枪）：四通道范围/连续/起止归零 + 语义 marker 锚定
## （断言口径与 ar15 样板 t_fingers 一致，逐枪 Callable 注入）
func t_fingers(gun: String, fingers_fn: Callable, pull_dur: float, reload_time: float) -> void:
    var prof := prof_for(reload_time)
    for cfg in [[prof.reload_tac, false], [prof.reload_empty, true]]:
        var def: Dictionary = cfg[0]
        var empty: bool = cfg[1]
        var markers: Dictionary = def.markers
        var dur := float(def.dur)
        var rel := float(markers.mag_release)
        var seat := float(markers.mag_seat)
        var tag := gun + (" empty" if empty else " tac")
        var prev := {}
        var worst := 0.0
        var open_pre := 0.0
        var open_seat := 0.0
        var squeeze_pull := 0.0
        var trig_mid := 0.0
        var handle_pk := 0.0
        var t := 0.0
        while t <= dur + 0.0001:
            var f: Dictionary = fingers_fn.call(minf(t, dur), dur, markers, empty, false)
            for ch in ["open_L", "squeeze_L", "curl_handle", "trigger_R"]:
                var v := float(f[ch])
                check(v >= 0.0 and v <= 1.0, tag + " finger " + ch + " in range")
                if prev.has(ch):
                    worst = maxf(worst, absf(v - float(prev[ch])))
                prev[ch] = v
            if t >= rel - 0.13 and t <= rel + 0.02: open_pre = maxf(open_pre, float(f.open_L))
            if t >= seat and t <= seat + 0.10: open_seat = maxf(open_seat, float(f.open_L))
            if t >= rel + 0.05 and t <= rel + pull_dur: squeeze_pull = maxf(squeeze_pull, float(f.squeeze_L))
            if t >= rel and t <= seat: trig_mid = maxf(trig_mid, float(f.trigger_R))
            if empty and t >= seat: handle_pk = maxf(handle_pk, float(f.curl_handle))
            t += 0.005
        check(worst <= 0.09, tag + " finger curves continuous (worst 5ms step %.3f)" % worst)
        check(open_pre >= 0.25, tag + " fingers loosen ahead of mag_release (%.2f)" % open_pre)
        check(open_seat >= 0.30, tag + " fingers release at mag_seat (%.2f)" % open_seat)
        check(squeeze_pull >= 0.80, tag + " grip firms during pull (%.2f)" % squeeze_pull)
        check(trig_mid >= 0.90, tag + " trigger finger indexed mid-reload (%.2f)" % trig_mid)
        if empty:
            check(handle_pk >= 0.70, tag + " fingers hook the charge handle (%.2f)" % handle_pk)
        var f0: Dictionary = fingers_fn.call(0.0, dur, markers, empty, false)
        var f1: Dictionary = fingers_fn.call(dur, dur, markers, empty, false)
        for ch in ["open_L", "squeeze_L", "curl_handle", "trigger_R"]:
            check(float(f0[ch]) == 0.0 and float(f1[ch]) == 0.0, tag + " finger " + ch + " zero at both ends")
    var emp: Dictionary = prof.reload_empty
    var em: Dictionary = emp.markers
    var edur := float(emp.dur)
    var eseat := float(em.mag_seat)
    var pk := 0.0
    var tt := eseat
    while tt <= edur + 0.0001:
        pk = maxf(pk, float(fingers_fn.call(minf(tt, edur), edur, em, true, true).curl_handle))
        tt += 0.005
    check(pk >= 0.70, gun + " charge_only fingers hook the handle (%.2f)" % pk)
    var dwell_s: Dictionary
    if gun == "qbz":
        dwell_s = QbzTimeline.sample_reload(float(em.charge_handle) + QbzTimeline.STROKE_DWELL * 0.5, edur, em, true, Vector3.ZERO)
    else:
        dwell_s = Br01Timeline.sample_reload(float(em.charge_handle) + Br01Timeline.STROKE_DWELL * 0.5, edur, em, true, Vector3.ZERO)
    check(float(dwell_s.stroke) >= 0.99, gun + " stroke dwells at full travel before release (%.3f)" % float(dwell_s.stroke))
    check(float(fingers_fn.call(eseat, edur, em, true, true).trigger_R) == 0.0, gun + " charge_only trigger finger neutral at start")
    check(float(fingers_fn.call(edur, edur, em, true, true).trigger_R) == 0.0, gun + " charge_only trigger finger neutral at end")
