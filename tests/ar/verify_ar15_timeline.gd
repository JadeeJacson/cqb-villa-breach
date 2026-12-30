extends Node
## ar15 专属时间轴样板验证（未注册套件，手动跑）：
##   godot --headless --path . tests/ar/verify_ar15_timeline.tscn
## 两层：① 纯数据——时间轴采样对 ArProfile 语义锚点的对齐/连续性；
## ② 集成——真 Director + 真 AR 视图（factory 注入 gun_id），ar15 走时间轴、
## qbz 走存量路径，两者弹药都只在 mag_seat 落账一次、结束时弹匣归位。
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const View = preload("res://scripts/fps/ar/fps_ar_view.gd")
const Profile = preload("res://scripts/fps/ar/fps_ar_profile.gd")
const Timeline = preload("res://scripts/fps/ar/fps_ar15_reload_timeline.gd")
var checks := 0
var failures: Array[String] = []
func check(ok: bool, text: String) -> void:
    checks += 1
    if not ok: failures.append(text); print("FAIL ", text)

func make(gun: String) -> Dictionary:
    var r := {"wm":Fixtures.FakeWm.new(),"player":Fixtures.FakePlayer.new(),"rig":Fixtures.FakeRig.new(),"input":{}}
    add_child(r.wm);add_child(r.player);add_child(r.rig)
    for i in 3:
        var w = Fixtures.FakeWeapon.new()
        w.data.id = gun if i == 0 else "p17"
        w.data.model_kind = "rifle" if i == 0 else "pistol"
        w.data.rpm = 780.0; w.data.reload_time = 2.15
        r.wm.add_child(w); r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new(); r.wm.add_child(r.d)
    r.d.input_source = func(key:String)->bool:return bool(r.input.get(key,false))
    var factory := func():
        var v = View.new(); v.use_v4 = true; v.optic_id = "sq01_frameless"; v.gun_id = gun; return v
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

func _ready() -> void:
    t_data()
    t_tac()
    t_empty()
    t_qbz_coexist()
    t_fingers()
    t_finger_geometry()
    print("[AR15-TIMELINE] checks=", checks, " failed=", failures.size())
    get_tree().quit(1 if failures.size() > 0 else 0)

## ① 纯数据：锚点对齐与连续性
func t_data() -> void:
    var prof := Profile.make()
    var tac: Dictionary = prof.reload_tac
    var emp: Dictionary = prof.reload_empty
    var markers: Dictionary = tac.markers
    var dur := float(tac.dur)
    var seat := float(markers.mag_seat)
    var seated := Vector3(0, -0.04, -0.108)
    var s0: Dictionary = Timeline.sample_reload(0.0, dur, markers, false, seated)
    check(float(s0.present) == 0.0 and float(s0.grip_mag) == 0.0, "t=0 present/grip zero")
    check((s0.mag_xf as Transform3D).origin.is_equal_approx(seated), "t=0 mag seated")
    check((s0.weapon_offset as Transform3D).basis.is_equal_approx(Basis.IDENTITY), "t=0 weapon identity")
    var s_end: Dictionary = Timeline.sample_reload(dur, dur, markers, false, seated)
    check(float(s_end.present) == 0.0 and float(s_end.grip_mag) == 0.0, "t=dur present/grip zero")
    check((s_end.mag_xf as Transform3D).origin.is_equal_approx(seated), "t=dur mag seated")
    # 拔出终点 = interface 的 WPN_MagazineOut（边界归携带段，弧线以拔出位为起点）
    var pull_end := float(markers.mag_release) + Timeline.PULL_DUR
    var sp: Dictionary = Timeline.sample_reload(pull_end - 0.001, dur, markers, false, seated)
    check((sp.mag_xf as Transform3D).origin.distance_to(seated + Timeline.PULL * Timeline.PULL_DIST) < 0.004, "pull end == MagazineOut anchor")
    var sc0: Dictionary = Timeline.sample_reload(pull_end, dur, markers, false, seated)
    check(int(sc0.mag_mode) == 1 and float(sc0.carry_u) == 0.0, "carry arc starts exactly at pull end")
    # 落座对齐：seat 前一瞬与 seat 后回稳终点都贴着 seated（过冲有界）
    var sb: Dictionary = Timeline.sample_reload(seat - 0.002, dur, markers, false, seated)
    check((sb.mag_xf as Transform3D).origin.distance_to(seated) < 0.012, "insert reaches seated at mag_seat")
    var worst := 0.0
    var t := 0.0
    var prev_mode := -1
    var prev_origin := Vector3.INF
    var modes: Array[int] = []
    while t <= dur:
        var s: Dictionary = Timeline.sample_reload(t, dur, markers, false, seated)
        check(float(s.present) >= 0.0 and float(s.present) <= 1.0, "present in range")
        check(float(s.grip_mag) >= 0.0 and float(s.grip_mag) <= 1.0, "grip in range")
        check(float(s.stroke) == 0.0, "tac has no charge stroke")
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
    check(worst < 0.02, "weapon-space mag path continuous (worst step %.4f)" % worst)
    check(modes == [0, 1, 2, 1, 0], "phase order weapon->carry->belt->carry->weapon %s" % str(modes))
    # 空仓：stroke 在 charge_handle 附近达峰、结束归零；grip_handle 接管
    var em: Dictionary = emp.markers
    var edur := float(emp.dur)
    var charge := float(em.charge_handle)
    var sc: Dictionary = Timeline.sample_reload(charge, edur, em, true, seated)
    check(float(sc.stroke) > 0.95, "empty: stroke peaks at charge_handle marker")
    var se: Dictionary = Timeline.sample_reload(edur, edur, em, true, seated)
    check(float(se.stroke) == 0.0 and float(se.grip_handle) == 0.0 and float(se.present) == 0.0, "empty: all weights zero at end")
    check((se.mag_xf as Transform3D).origin.is_equal_approx(seated), "empty: mag seated at end")

## ② 集成：ar15 战术换弹（导演驱动）
func t_tac() -> void:
    var r := make("ar15")
    step(r, 0.5)
    check(r.view.use_timeline, "ar15 view uses timeline")
    r.weapon.ammo_in_mag = 7
    check(r.d.sm.request(&"reload"), "ar15 tac reload accepted")
    step(r, 0.50)  # 拔出段末（pull_end 0.525 之前，仍在武器空间）
    var pulled := (r.view.magazine.transform.origin as Vector3).distance_to(r.view.mag_rest.origin)
    check(pulled > 0.20, "mag physically pulled out by 0.50s (%.3f)" % pulled)
    step(r, 1.10)  # t=1.60 < seat 1.70
    check(r.weapon.ammo_in_mag == 7 and r.weapon.finishes == 0, "no ammo commit before mag_seat")
    step(r, 0.75)  # t=2.35 > dur 2.15
    check(r.weapon.ammo_in_mag == 30 and r.weapon.finishes == 1, "seat commits exactly once")
    check(r.view.magazine.transform.is_equal_approx(r.view.mag_rest) and r.view.magazine.visible, "reload finishes seated+visible")
    check(r.view.solver_failures.is_empty(), "IK targets reachable " + str(r.view.solver_failures.slice(0, 1)))
    dispose(r)

## ② 集成：ar15 空仓换弹（拉机柄段）
func t_empty() -> void:
    var r := make("ar15")
    step(r, 0.5)
    r.weapon.ammo_in_mag = 0
    check(r.d.sm.request(&"reload"), "ar15 empty reload accepted")
    step(r, 2.20)  # charge 后拉中段（charge_handle 2.275 前）
    check(not r.view.handle.position.is_equal_approx(r.view.handle_rest), "charge handle stroked during empty reload")
    step(r, 0.75)  # t=2.95 > dur 2.60
    check(r.weapon.finishes == 1, "empty reload commits once")
    check(r.view.handle.position.is_equal_approx(r.view.handle_rest), "charge handle returned at end")
    check(r.view.magazine.transform.is_equal_approx(r.view.mag_rest), "empty reload finishes seated")
    check(r.view.solver_failures.is_empty(), "IK targets reachable (empty) " + str(r.view.solver_failures.slice(0, 1)))
    dispose(r)

## ⑤ 手指层（数据）：四通道范围/连续/起止归零 + 每个语义 marker 有手指事件锚定
func t_fingers() -> void:
    var prof := Profile.make()
    for cfg in [[prof.reload_tac, false], [prof.reload_empty, true]]:
        var def: Dictionary = cfg[0]
        var empty: bool = cfg[1]
        var markers: Dictionary = def.markers
        var dur := float(def.dur)
        var rel := float(markers.mag_release)
        var seat := float(markers.mag_seat)
        var tag := "empty" if empty else "tac"
        var prev := {}
        var worst := 0.0
        var open_pre := 0.0
        var open_seat := 0.0
        var squeeze_pull := 0.0
        var trig_mid := 0.0
        var handle_pk := 0.0
        var t := 0.0
        while t <= dur + 0.0001:
            var f: Dictionary = Timeline.sample_fingers(minf(t, dur), dur, markers, empty, false)
            for ch in ["open_L", "squeeze_L", "curl_handle", "trigger_R"]:
                var v := float(f[ch])
                check(v >= 0.0 and v <= 1.0, tag + " finger " + ch + " in range")
                if prev.has(ch):
                    worst = maxf(worst, absf(v - float(prev[ch])))
                prev[ch] = v
            if t >= rel - 0.13 and t <= rel + 0.02: open_pre = maxf(open_pre, float(f.open_L))
            if t >= seat and t <= seat + 0.10: open_seat = maxf(open_seat, float(f.open_L))
            if t >= rel + 0.05 and t <= rel + Timeline.PULL_DUR: squeeze_pull = maxf(squeeze_pull, float(f.squeeze_L))
            if t >= rel and t <= seat: trig_mid = maxf(trig_mid, float(f.trigger_R))
            if empty and t >= seat: handle_pk = maxf(handle_pk, float(f.curl_handle))
            t += 0.005
        check(worst <= 0.09, tag + " finger curves continuous (worst 5ms step %.3f)" % worst)
        check(open_pre >= 0.25, tag + " fingers loosen ahead of mag_release (%.2f)" % open_pre)
        check(open_seat >= 0.30, tag + " fingers release at mag_seat (%.2f)" % open_seat)
        check(squeeze_pull >= 0.80, tag + " grip firms during pull (%.2f)" % squeeze_pull)
        check(trig_mid >= 0.90, tag + " trigger finger indexed mid-reload (%.2f)" % trig_mid)
        if empty:
            check(handle_pk >= 0.70, "empty fingers hook the charge handle (%.2f)" % handle_pk)
        var f0: Dictionary = Timeline.sample_fingers(0.0, dur, markers, empty, false)
        var f1: Dictionary = Timeline.sample_fingers(dur, dur, markers, empty, false)
        for ch in ["open_L", "squeeze_L", "curl_handle", "trigger_R"]:
            check(float(f0[ch]) == 0.0 and float(f1[ch]) == 0.0, tag + " finger " + ch + " zero at both ends")
    # charge_only（from_seat 支，t 在 [seat, dur] 段）：钩柄达峰、扳机指两端中立
    var emp: Dictionary = prof.reload_empty
    var em: Dictionary = emp.markers
    var edur := float(emp.dur)
    var eseat := float(em.mag_seat)
    var pk := 0.0
    var tt := eseat
    while tt <= edur + 0.0001:
        pk = maxf(pk, float(Timeline.sample_fingers(minf(tt, edur), edur, em, true, true).curl_handle))
        tt += 0.005
    check(pk >= 0.70, "charge_only fingers hook the handle (%.2f)" % pk)
    var dwell_s: Dictionary = Timeline.sample_reload(float(em.charge_handle) + Timeline.STROKE_DWELL * 0.5, edur, em, true, Vector3.ZERO)
    check(float(dwell_s.stroke) >= 0.99, "stroke dwells at full travel before release (%.3f)" % float(dwell_s.stroke))
    check(float(Timeline.sample_fingers(eseat, edur, em, true, true).trigger_R) == 0.0, "charge_only trigger finger neutral at start")
    check(float(Timeline.sample_fingers(edur, edur, em, true, true).trigger_R) == 0.0, "charge_only trigger finger neutral at end")

func _bone_world(view, bone_name: String) -> Vector3:
    var sk: Skeleton3D = view.skeleton
    return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone_name))).origin

func _tip_world(view, mid: String, tip: String) -> Vector3:
    var a := _bone_world(view, mid)
    var b := _bone_world(view, tip)
    return b + (b - a) * 0.9

func _find_mesh(n: Node) -> MeshInstance3D:
    if n is MeshInstance3D: return n
    for c in n.get_children():
        var f := _find_mesh(c)
        if f != null: return f
    return null

func _signed_aabb(aabb: AABB, p: Vector3) -> float:
    var mn := aabb.position
    var mx := aabb.position + aabb.size
    var ox := maxf(mn.x - p.x, p.x - mx.x)
    var oy := maxf(mn.y - p.y, p.y - mx.y)
    var oz := maxf(mn.z - p.z, p.z - mx.z)
    if ox <= 0.0 and oy <= 0.0 and oz <= 0.0:
        return maxf(ox, maxf(oy, oz))
    return Vector3(maxf(ox, 0.0), maxf(oy, 0.0), maxf(oz, 0.0)).length()

## ⑥ 手指层（集成几何，抽样）：战术换弹握匣窗内左手指尖对弹匣网格局部 AABB
## 的有符号距离不深于 -20mm。口径说明：弯匣的盒松量本身约 18mm（2026-11-04
## 探针实测：指尖到网格真实表面距离 ≈ 0mm、OBB 口径最坏 -18.4mm，盒角松量
## 主导），阈值按实测标定——本检查钉的是"手指层不得把指尖再往匣体里推"，
## 不是绝对穿深；右食指另以指尖离扳机参照点的距离增量验"已离扳机"。
func t_finger_geometry() -> void:
    var r := make("ar15")
    step(r, 0.5)
    var prof := Profile.make()
    var markers: Dictionary = prof.reload_tac.markers
    var rel := float(markers.mag_release)
    var seat := float(markers.mag_seat)
    var idle_dist := _tip_world(r.view, "finger2-2.R", "finger2-3.R").distance_to(
        r.view.anchor("WPN_Grip_R").global_position + r.view.weapon.global_basis * Vector3(0, 0.012, -0.048))
    r.weapon.ammo_in_mag = 7
    r.d.sm.request(&"reload")
    var dt := 1.0 / 120.0
    var t := 0.0
    var tick := 0
    var worst := 1e9
    var mid_dist := -1.0
    while t <= 2.15:
        r.d.tick(dt)
        for w in r.wm.weapons: w._fire_cd = maxf(0.0, w._fire_cd - dt)
        t += dt
        tick += 1
        if tick % 6 == 0 and t >= rel + 0.02 and t <= seat - 0.02:
            var mi := _find_mesh(r.view.magazine)
            var inv: Transform3D = mi.global_transform.affine_inverse()
            var box: AABB = mi.get_aabb()
            for f in [2, 3, 4, 5]:
                var lp: Vector3 = inv * _tip_world(r.view, "finger%d-2.L" % f, "finger%d-3.L" % f)
                worst = minf(worst, _signed_aabb(box, lp))
        if t >= 0.95 and t <= 1.05:
            mid_dist = _tip_world(r.view, "finger2-2.R", "finger2-3.R").distance_to(
                r.view.anchor("WPN_Grip_R").global_position + r.view.weapon.global_basis * Vector3(0, 0.012, -0.048))
    check(worst >= -0.020, "fingertips not pushed into magazine box while gripping (worst %.4f m)" % worst)
    check(mid_dist >= idle_dist + 0.006, "trigger fingertip clears the trigger zone mid-reload (idle %.4f -> %.4f m)" % [idle_dist, mid_dist])

## ③ 共存：qbz 的弹药行为不变（2026-11-04 推广后 qbz 走自己的时间轴数据
## fps_qbz_reload_timeline.gd，本套件只钉行为口径；qbz 演出细节由
## verify_ar_rollout 套件覆盖）
func t_qbz_coexist() -> void:
    var r := make("qbz")
    step(r, 0.5)
    check(r.view.use_timeline, "qbz view uses its own timeline after rollout")
    r.weapon.ammo_in_mag = 7
    check(r.d.sm.request(&"reload"), "qbz reload accepted")
    step(r, 2.35)
    check(r.weapon.ammo_in_mag == 30 and r.weapon.finishes == 1, "qbz commits once at seat")
    check(r.view.magazine.transform.is_equal_approx(r.view.mag_rest) and r.view.magazine.visible, "qbz finishes seated+visible")
    dispose(r)
