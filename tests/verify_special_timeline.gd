extends Node
## Special 家族换弹时间轴推广验证（未注册套件，手动跑）：
##   godot --headless --path . tests/verify_special_timeline.tscn
## m490（折转双管）与 ir40（五巢转轮）都不是盒式弹匣：各自一份数据文件、
## 动作原语不同（铰链+抽壳器+膛尾手 / 转轮整圈分步+逐巢压弹手），语义锚点
## 复用 SpecialProfile 的 open/load/close（落账提交在 load）。
## ① 纯数据；② 集成——真 Director + 真 Special 视图，落账恰一次且在 load
## 之后、机构件结束时严格归位；③ 存量呈示件（BreakPresent/DrumPresent）
## 的既有套件 m490_break / ir40_drum 不受影响（本套件不重复）。
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const View = preload("res://scripts/fps/special/fps_special_view.gd")
const Profile = preload("res://scripts/fps/special/fps_special_profile.gd")
const M490Timeline = preload("res://scripts/fps/special/fps_m490_reload_timeline.gd")
const Ir40Timeline = preload("res://scripts/fps/special/fps_ir40_reload_timeline.gd")
const BreakPresent = preload("res://scripts/fps/shotgun/m490_break_present.gd")
var checks := 0
var failures: Array[String] = []
func check(ok: bool, text: String) -> void:
    checks += 1
    if not ok: failures.append(text); print("FAIL ", text)

func prof_for(reload_time: float, mag_size: int) -> Dictionary:
    var d = Fixtures.FakeData.new()
    d.reload_time = reload_time; d.mag_size = mag_size
    return Profile.make(d)

func make(gun: String, reload_time: float, mag_size: int) -> Dictionary:
    var r := {"wm":Fixtures.FakeWm.new(),"player":Fixtures.FakePlayer.new(),"rig":Fixtures.FakeRig.new(),"input":{}}
    add_child(r.wm);add_child(r.player);add_child(r.rig)
    for i in 3:
        var w = Fixtures.FakeWeapon.new()
        w.data.id = gun if i == 0 else "p17"
        w.data.view_family = "special" if i == 0 else "pistol"
        w.data.model_kind = ("sawed" if gun == "m490" else "launcher") if i == 0 else "pistol"
        w.data.rpm = 150.0; w.data.reload_time = reload_time; w.data.mag_size = mag_size
        var full: Array[int] = [mag_size, mag_size, mag_size]
        w.mags = full
        r.wm.add_child(w); r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new(); r.wm.add_child(r.d)
    r.d.input_source = func(key:String)->bool:return bool(r.input.get(key,false))
    var factory := func():
        var v = View.new(); v.family = gun; return v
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
    t_data_m490()
    t_data_ir40()
    t_m490()
    t_ir40()
    print("[SPECIAL-TIMELINE] checks=", checks, " failed=", failures.size())
    get_tree().quit(1 if failures.size() > 0 else 0)

## ① 纯数据：m490 铰链/抽壳器/膛尾手对 open/load/close 的对齐
func t_data_m490() -> void:
    var prof := prof_for(1.42, 2)
    var def: Dictionary = prof.reload_tac
    var markers: Dictionary = def.markers
    var dur := float(def.dur)
    var open := float(markers.open)
    var load := float(markers.load)
    var s0: Dictionary = M490Timeline.sample_reload(0.0, dur, markers)
    check(float(s0.hinge) == 0.0 and float(s0.present) == 0.0, "m490 t=0 hinge/present zero")
    var so: Dictionary = M490Timeline.sample_reload(open, dur, markers)
    check(absf(float(so.hinge) - BreakPresent.OPEN_ANGLE) < 0.001, "m490 hinge fully open at open marker")
    check(float(so.extractor) == 0.0, "m490 extractor still seated at open marker")
    var se: Dictionary = M490Timeline.sample_reload(open + M490Timeline.EXT_UP + 0.01, dur, markers)
    check(float(se.extractor) > 0.010, "m490 extractor lifts shells after open (%.4f)" % float(se.extractor))
    var sl: Dictionary = M490Timeline.sample_reload(load - 0.04, dur, markers)
    check(float(sl.hand_breech) > 0.9, "m490 support hand at breech before load")
    check(float(sl.present) > 0.9, "m490 present held at load")
    var send: Dictionary = M490Timeline.sample_reload(dur, dur, markers)
    check(float(send.hinge) == 0.0 and float(send.extractor) == 0.0 and float(send.present) == 0.0 and float(send.hand_breech) == 0.0, "m490 all zero at end")

## ① 纯数据：ir40 转轮整圈分步/压弹手对 open/load/close 的对齐
func t_data_ir40() -> void:
    var prof := prof_for(2.2, 5)
    var def: Dictionary = prof.reload_tac
    var markers: Dictionary = def.markers
    var dur := float(def.dur)
    var open := float(markers.open)
    var close := float(markers.close)
    var s0: Dictionary = Ir40Timeline.sample_reload(open, dur, markers)
    check(float(s0.drum_angle) == 0.0, "ir40 drum still at open marker")
    var prev := 0.0
    var mono := true
    for i in 41:
        var tt := open + (close - open) * float(i) / 40.0
        var s: Dictionary = Ir40Timeline.sample_reload(tt, dur, markers)
        if float(s.drum_angle) > prev + 0.000001:
            mono = false
        prev = float(s.drum_angle)
    check(mono, "ir40 drum angle monotonic over load window")
    var s75: Dictionary = Ir40Timeline.sample_reload(open + (close - open) * 0.75, dur, markers)
    check(float(s75.drum_angle) < -PI, "ir40 drum past half turn at 75% of load window (%.3f)" % float(s75.drum_angle))
    var sp: Dictionary = Ir40Timeline.sample_reload(open + (close - open) * 0.06, dur, markers)
    check(float(sp.hand_press) > 0.3, "ir40 support hand presses during first chamber dwell (%.3f)" % float(sp.hand_press))
    var sc: Dictionary = Ir40Timeline.sample_reload(close, dur, markers)
    check(absf(float(sc.drum_angle) + TAU) < 0.000001, "ir40 drum completes exactly one full turn at close")
    var send: Dictionary = Ir40Timeline.sample_reload(dur, dur, markers)
    check(float(send.present) == 0.0 and float(send.hand_drum) == 0.0, "ir40 present/hand zero at end")

## ② 集成：m490 换弹（导演驱动，落账在 load）
func t_m490() -> void:
    var r := make("m490", 1.42, 2)
    step(r, 0.5)
    check(r.view.failure.is_empty(), "m490 view builds " + r.view.failure)
    var markers: Dictionary = prof_for(1.42, 2).reload_tac.markers
    var open := float(markers.open)
    var load := float(markers.load)
    r.weapon.ammo_in_mag = 1
    check(r.d.sm.request(&"reload"), "m490 reload accepted")
    step(r, open + 0.03)
    check(absf(r.view.moving.rotation.x - BreakPresent.OPEN_ANGLE) < 0.05, "m490 barrels open in view (%.3f)" % r.view.moving.rotation.x)
    step(r, load - open - 0.09)
    check(r.weapon.ammo_in_mag == 1 and r.weapon.finishes == 0, "m490 no commit before load marker")
    step(r, 0.30)
    check(r.weapon.ammo_in_mag == 2 and r.weapon.finishes == 1, "m490 commits exactly once at load")
    step(r, 0.60)
    check(r.view.moving.transform.is_equal_approx(r.view.moving_rest), "m490 hinge returned to rest at end")
    check(r.view.extractor != null and r.view.extractor.position.is_equal_approx(r.view.extractor_rest), "m490 extractor returned at end")
    check(r.view.solver_failures.is_empty(), "m490 IK targets reachable " + str(r.view.solver_failures.slice(0, 1)))
    dispose(r)

## ② 集成：ir40 换弹（导演驱动，落账在 load，转轮整圈归位）
func t_ir40() -> void:
    var r := make("ir40", 2.2, 5)
    step(r, 0.5)
    check(r.view.failure.is_empty(), "ir40 view builds " + r.view.failure)
    var markers: Dictionary = prof_for(2.2, 5).reload_tac.markers
    var open := float(markers.open)
    var load := float(markers.load)
    var close := float(markers.close)
    r.weapon.ammo_in_mag = 3
    check(r.d.sm.request(&"reload"), "ir40 reload accepted")
    step(r, load - 0.06)
    check(r.weapon.ammo_in_mag == 3 and r.weapon.finishes == 0, "ir40 no commit before load marker")
    step(r, open + (close - open) * 0.75 - (load - 0.06))
    check(r.view.moving.rotation.z < -4.0, "ir40 drum spun past half turn in view (%.3f)" % r.view.moving.rotation.z)
    check(r.weapon.ammo_in_mag == 5 and r.weapon.finishes == 1, "ir40 commits exactly once at load")
    step(r, 0.90)
    check(r.view.moving.transform.is_equal_approx(r.view.moving_rest), "ir40 drum back at rest orientation after full turn")
    check(r.view.solver_failures.is_empty(), "ir40 IK targets reachable " + str(r.view.solver_failures.slice(0, 1)))
    dispose(r)
