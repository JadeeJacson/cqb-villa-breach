extends Node
## P4 开火表现 headless 回归：固定后坐图案（纯函数 + 导演换算）、拉机柄往复、视图侧枪口焰/暖光/余烟（节点行为）、导演接线。

const Recoil := preload("res://scripts/fps/core/fps_recoil.gd")
const Bolt := preload("res://scripts/fps/motion/fps_bolt_cycle.gd")
const MuzzleFx := preload("res://scripts/fps/fx/fps_muzzle_fx.gd")
const Director := preload("res://scripts/fps/fps_director.gd")
const T := preload("res://tests/verify_fps_director.gd")
const FakeView := preload("res://tests/fps_fake_view.gd")

var _checks := 0
var _failed := 0


class FxData:
    extends T.FakeData
    var recoil_vert := 1.0
    var recoil_horiz := 0.5


class FxPlayer:
    extends T.FakePlayer
    var _recoil_pitch := 0.0
    var _recoil_yaw := 0.0

    func add_recoil(v: float, h: float) -> void:
        _recoil_pitch += deg_to_rad(v)
        _recoil_yaw += deg_to_rad(h)


class FxWeapon:
    extends T.FakeWeapon
    var player
    var rng := RandomNumberGenerator.new()

    func _init() -> void:
        super._init()
        data = FxData.new()
        rng.seed = 77

    func try_fire(spread: float) -> bool:
        var ok := super.try_fire(spread)
        if ok and player != null:
            # 与真实 Weapon 同形：竖直 ×0.85~1.15，水平 ±×0.5~1.3
            player.add_recoil(data.recoil_vert * rng.randf_range(0.85, 1.15),
                data.recoil_horiz * (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.5, 1.3))
        return ok


class FxSuppData:
    extends FxData
    var suppressed := true


class FxView:
    extends FakeView

    func _init() -> void:
        super._init()
        var h := Node3D.new()
        h.name = "WPN_ChargeHandle"
        h.position = Vector3(0.02, 0.03, -0.05)
        weapon.add_child(h)


func check(ok: bool, msg: String) -> void:
    _checks += 1
    if not ok:
        _failed += 1
        print("[FPS-FX] FAIL: ", msg)


func _ready() -> void:
    for a in ["fire", "aim", "reload", "throw_flash", "throw_frag"]:
        if not InputMap.has_action(a):
            InputMap.add_action(a)
    t_recoil_pure()
    t_bolt()
    t_muzzle_fx()
    t_director()
    t_suppressed()
    t_hit_marker()
    print("[FPS-FX] checks=%d failed=%d" % [_checks, _failed])
    get_tree().quit(1 if _failed > 0 else 0)


func t_recoil_pure() -> void:
    var s := 0.0
    for v in Recoil.PATTERN_H:
        s += v
    check(absf(s) < 1e-6, "horizontal pattern sums to 0 over a period (%f)" % s)
    check(Recoil.PATTERN_H.size() == Recoil.PERIOD, "pattern length = period")
    var mx := 0.0
    for v in Recoil.PATTERN_H:
        mx = maxf(mx, absf(v))
    check(mx <= 1.0, "pattern within -1..1")
    var a := Recoil.kick(5, Vector2(0.3, -0.2), 1.2, 0.5)
    var b := Recoil.kick(5, Vector2(0.3, -0.2), 1.2, 0.5)
    check(a == b, "deterministic for same inputs")
    check(Recoil.kick(3, Vector2.ZERO, 1.2, 0.5) != Recoil.kick(4, Vector2.ZERO, 1.2, 0.5), "different shots differ")
    var k0 := Recoil.kick(0, Vector2.ZERO, 1.0, 0.5)
    check(is_equal_approx(k0.x, 1.0) and absf(k0.y) < 0.5 * 0.2, "first shot: vertical = base, small horizontal")
    check(Recoil.kick(Recoil.PERIOD + 3, Vector2.ZERO, 1.0, 0.5).y == Recoil.kick(3, Vector2.ZERO, 1.0, 0.5).y, "horizontal repeats every period")
    var lo := 99.0
    var hi := -99.0
    for i in 60:
        for j in 4:
            var jv := Vector2([-1.0, 1.0, 0.0, 0.7][j], [1.0, -1.0, 0.5, 0.0][j])
            var kk := Recoil.kick(i, jv, 1.0, 0.5)
            lo = minf(lo, kk.x)
            hi = maxf(hi, kk.x)
    check(lo > 0.85 and hi < 1.2, "vertical stays within ~0.9..1.2 of base (%f..%f)" % [lo, hi])
    var z := Recoil.kick(2, Vector2.ZERO, 1.0, 0.0)
    check(absf(z.y) > 0.1, "zero horizontal data -> fallback amplitude still visible")
    var fix := Recoil.correction(Vector2(1.0, 0.2), Vector2(0.9, -0.3))
    check(is_equal_approx(fix.x, 0.1) and is_equal_approx(fix.y, 0.5), "correction = desired - applied")
    # 长连发累计水平漂移：一个周期后回到 0（无抖动时）
    var acc := 0.0
    for i in Recoil.PERIOD:
        acc += Recoil.kick(i, Vector2.ZERO, 1.0, 0.5).y
    check(absf(acc) < 1e-5, "no net horizontal drift over a full period")


func t_bolt() -> void:
    check(Bolt.offset(0.0) == 0.0, "bolt starts at rest")
    check(is_equal_approx(Bolt.offset(Bolt.T_BACK), Bolt.BACK), "bolt peak = BACK at T_BACK")
    check(Bolt.offset(Bolt.TOTAL) == 0.0 and Bolt.offset(1.0) == 0.0 and Bolt.offset(-0.1) == 0.0, "bolt zero outside the cycle")
    check(Bolt.offset(Bolt.TOTAL - 1e-4) < 0.002, "bolt returns smoothly")
    var prev := 0.0
    var ok := true
    var t := 0.0
    while t < Bolt.TOTAL:
        var o := Bolt.offset(t)
        if t < Bolt.T_BACK - 0.0011:
            ok = ok and o >= prev - 1e-9
        elif t > Bolt.T_BACK + 0.0011:
            ok = ok and o <= prev + 1e-9
        prev = o
        t += 0.001
    check(ok, "bolt rises then falls monotonically")
    check(Bolt.TOTAL < 60.0 / 600.0, "cycle shorter than the 600rpm interval")


func t_muzzle_fx() -> void:
    var parent := Node3D.new()
    add_child(parent)
    var fx := MuzzleFx.new()
    parent.add_child(fx)
    fx.setup(512)
    check(not fx.is_flashing() and fx.active_puffs() == 0, "idle: no flash, no puffs")
    var star := fx._star as MeshInstance3D
    check(star.layers == 512 and fx._light.light_cull_mask == 512, "flash on view layer; light only lights view layer")
    check(not star.visible and not fx._light.visible, "hidden at start")
    fx.fire(Vector2(0.4, 0.2), 0.0)
    check(fx.is_flashing() and star.visible and fx._light.visible and fx._light.light_energy > 0.5, "fire: flash + light on")
    check(fx.active_puffs() == 1, "first shot makes a puff")
    var hip_scale: float = star.scale.x
    fx.tick(0.02)
    check(star.visible, "still visible at 20ms")
    fx.tick(0.05)
    check(not star.visible and not fx._light.visible and not fx.is_flashing(), "flash gone after FLASH_T")
    check(fx.active_puffs() == 1, "puff outlives flash")
    for i in 30:
        fx.tick(0.02)
    check(fx.active_puffs() == 0, "puff gone after PUFF_T")
    fx.fire(Vector2(0.4, 0.2), 1.0)
    check(star.scale.x < hip_scale * 0.6, "ADS flash much smaller (%f vs %f)" % [star.scale.x, hip_scale])
    fx.reset()
    check(not star.visible and fx.active_puffs() == 0, "reset clears everything")
    var fx2 := MuzzleFx.new()
    parent.add_child(fx2)
    fx2.setup(1)
    for i in 6:
        fx2.fire(Vector2.ZERO, 0.0)
    check(fx2.active_puffs() == 3, "puff every 2nd shot: 6 shots -> 3 puffs (%d)" % fx2.active_puffs())
    var cnt := 0
    for ch in fx2.get_children():
        if ch is MeshInstance3D:
            cnt += 1
    check(cnt == 1 + 2 + MuzzleFx.PUFF_N, "node count fixed (pooled): %d" % cnt)
    parent.queue_free()


class Rg:
    var wm
    var player
    var rig
    var d
    var view
    var weapon
    var input := {}


func make() -> Rg:
    var r := Rg.new()
    r.wm = T.FakeWm.new()
    r.player = FxPlayer.new()
    r.rig = T.FakeRig.new()
    add_child(r.wm)
    add_child(r.player)
    add_child(r.rig)
    for i in 3:
        var w := FxWeapon.new()
        w.data.model_kind = ["rifle", "pistol", "shotgun"][i]
        w.player = r.player
        r.wm.add_child(w)
        r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new()
    r.wm.add_child(r.d)
    r.d.input_source = func(a: String) -> bool: return bool(r.input.get(a, false))
    var ok: bool = r.d.setup(r.wm, r.player, r.rig, func(): return FxView.new())
    check(ok, "director setup with fx view")
    r.d.set_gdq(false)   # 本测试验证特效；手感增强层另见 verify_fps_gdq.gd
    r.view = r.rig.holder.get_child(0)
    r.wm.director = r.d
    r.d.on_weapon_changed()
    return r


func run(r: Rg, seconds: float, dt: float = 1.0 / 60.0) -> void:
    for i in int(round(seconds / dt)):
        r.d.tick(dt)
        for w in r.wm.weapons:
            if w._fire_cd > 0.0:
                w._fire_cd -= dt


func t_director() -> void:
    var r := make()
    check(r.d.fx != null and r.d.fx.get_parent() == r.view.weapon.get_node("WPN_Muzzle"), "fx mounted on the view muzzle anchor")
    check(r.d._bolt != null and r.d._bolt == r.view.weapon.get_node("WPN_ChargeHandle"), "charge handle found")
    var rest: Vector3 = r.d._bolt_rest
    run(r, 1.2)                                  # 拔枪
    var jitters: Array = []
    var idxs: Array = []
    r.d.sm.event_emitted.connect(func(name: StringName, data: Dictionary) -> void:
        if name == &"shot":
            jitters.append(data["jitter"])
            idxs.append(int(data["index"])))
    r.input["fire"] = true
    run(r, 0.02)
    check(r.d.fx.shots == 1 and r.weapon.shots == 1, "first shot -> one fx, one real shot")
    check(r.d.fx.is_flashing(), "flash on right after the shot")
    run(r, 0.03)
    check(r.view.weapon.get_node("WPN_ChargeHandle").position.z > rest.z + 0.01, "charge handle moves back during the cycle")
    run(r, 0.1)
    r.input["fire"] = false
    run(r, 0.3)
    check(r.d._bolt.position == rest, "charge handle back at rest")
    check(not r.d.fx.is_flashing(), "flash ended")
    # 连射一串，累计后坐必须等于图案之和（Weapon 的随机量已被换掉）
    r.player._recoil_pitch = 0.0
    r.player._recoil_yaw = 0.0
    jitters.clear()
    idxs.clear()
    var shots0: int = r.weapon.shots
    run(r, 0.5)                                   # 停火 > BURST_RESET，序号归零
    r.input["fire"] = true
    run(r, 1.0)
    r.input["fire"] = false
    run(r, 0.1)
    var n: int = r.weapon.shots - shots0
    check(n >= 8 and idxs.size() == n, "burst fired (%d shots, %d events)" % [n, idxs.size()])
    check(idxs.size() > 0 and idxs[0] == 0, "burst index restarts at 0 after a pause")
    var want := Vector2.ZERO
    for i in idxs.size():
        want += Recoil.kick(int(idxs[i]), jitters[i], 1.0, 0.5)
    check(absf(rad_to_deg(r.player._recoil_pitch) - want.x) < 1e-3, "total vertical recoil = pattern sum (%f vs %f)" % [rad_to_deg(r.player._recoil_pitch), want.x])
    check(absf(rad_to_deg(r.player._recoil_yaw) - want.y) < 1e-3, "total horizontal recoil = pattern sum (%f vs %f)" % [rad_to_deg(r.player._recoil_yaw), want.y])
    # 两条独立的连发（同种子重来）弹道一致：跑第二个导演
    var r2 := make()
    run(r2, 1.2)
    var j2: Array = []
    var i2: Array = []
    r2.d.sm.event_emitted.connect(func(name: StringName, data: Dictionary) -> void:
        if name == &"shot":
            j2.append(data["jitter"])
            i2.append(int(data["index"])))
    r2.input["fire"] = true
    run(r2, 1.0)
    r2.input["fire"] = false
    run(r2, 0.1)
    check(i2.size() >= 8, "second director also fired a burst")
    check(absf(rad_to_deg(r2.player._recoil_yaw) - _sum_h(i2, j2)) < 1e-3, "second director: same pattern rule")
    # 没真正打出子弹（换弹中）→ 不闪、不改后坐
    var fx_before: int = r.d.fx.shots
    var yaw_before: float = r.player._recoil_yaw
    r.weapon.is_reloading = true
    r.d._on_shot({"index": 3, "jitter": Vector2(0.5, 0.5)})
    check(r.d.fx.shots == fx_before and r.player._recoil_yaw == yaw_before, "no round fired -> no flash, no recoil change")
    r.weapon.is_reloading = false
    # 释放接管：焰光与拉机柄复位
    r.d.fx.fire(Vector2.ZERO, 0.0)
    r.d._bolt_t = 0.02
    r.d._bolt.position = rest + Vector3(0, 0, 0.02)
    r.d._leave()
    check(not r.d.fx.is_flashing() and r.d._bolt.position == rest, "leave: fx reset, bolt at rest")
    r.wm.queue_free()
    r.player.queue_free()
    r.rig.queue_free()
    r2.wm.queue_free()
    r2.player.queue_free()
    r2.rig.queue_free()


func _sum_h(idxs: Array, js: Array) -> float:
    var s := 0.0
    for i in idxs.size():
        s += Recoil.kick(int(idxs[i]), js[i], 1.0, 0.5).y
    return s


## 消音器：模型套在视图枪口上、焰光/暖光不出、每发一缕淡烟；火光与曳光起点前移到消音器口
func t_suppressed() -> void:
    var parent := Node3D.new()
    add_child(parent)
    var fx := MuzzleFx.new()
    parent.add_child(fx)
    fx.setup(1)
    fx.suppressed = true
    for i in 3:
        fx.fire(Vector2(0.2 * i, 0.1), 0.0)
        check(not fx.is_flashing() and not fx._star.visible and not fx._light.visible, "suppressed shot %d: no flash, no light" % i)
    check(fx.active_puffs() == 3, "suppressed: a faint puff every shot (%d)" % fx.active_puffs())
    var a0 := 0.0
    for p in fx._puffs:
        if float(p["t"]) < MuzzleFx.PUFF_T:
            a0 = maxf(a0, float(p["a"]))
    check(a0 <= MuzzleFx.SUPP_PUFF_A.x + 1e-6, "suppressed puff stays faint (%.3f)" % a0)
    fx.suppressed = false
    fx.fire(Vector2.ZERO, 0.0)
    check(fx.is_flashing() and fx._light.visible, "unsuppressed again -> flash back")
    parent.queue_free()
    # 导演：没装 → 不建模型；装上 → 模型可见、fx/枪口锚点前移
    var r := make()
    check(r.d.suppressor == null and not r.d.fx.suppressed and r.d.fx.position == Vector3.ZERO, "no suppressor by default")
    r.weapon.data = FxSuppData.new()
    r.d._apply_suppressor()
    var muzzle: Node3D = r.view.weapon.get_node("WPN_Muzzle")
    check(r.d.suppressor != null and r.d.suppressor.visible and r.d.suppressor.get_parent() == muzzle, "suppressor mounted on the view muzzle")
    check(r.d.suppressor.get_child_count() >= 2 and (r.d.suppressor.get_child(0) as MeshInstance3D).mesh is CylinderMesh, "suppressor is round (cylinders)")
    check(r.d.fx.suppressed and is_equal_approx(r.d.fx.position.z, -Director.SUPPRESSOR_LEN), "fx moved to the suppressor tip")
    check(r.weapon._muzzle.get_parent() == muzzle and is_equal_approx(r.weapon._muzzle.position.z, -Director.SUPPRESSOR_LEN), "tracer origin moved to the tip")
    run(r, 1.2)
    r.input["fire"] = true
    run(r, 0.02)
    r.input["fire"] = false
    check(r.weapon.shots == 1 and r.d.fx.shots == 1, "suppressed shot still fires")
    check(not r.d.fx.is_flashing() and r.d.fx.active_puffs() == 1, "suppressed shot: no flash, one puff")
    r.weapon.data = FxData.new()
    r.d._apply_suppressor()
    check(not r.d.suppressor.visible and not r.d.fx.suppressed and r.d.fx.position == Vector3.ZERO, "suppressor removed -> hidden, fx back")
    r.wm.queue_free()
    r.player.queue_free()
    r.rig.queue_free()


## 命中标记：弹出→回落、连续命中叠加、击杀更红更大更久、接管时才由导演画
func t_hit_marker() -> void:
    var HM = Director.HitMarker
    var st: Dictionary = HM.hit({"t": 1.0e9, "life": HM.HIT_T, "stack": 0, "kill": false, "head": false}, false, false)
    var s0: Dictionary = HM.sample(st)
    st["t"] = HM.POP_T
    var s1: Dictionary = HM.sample(st)
    check(bool(s0["visible"]) and float(s0["scale"]) > 1.3 and is_equal_approx(float(s1["scale"]), 1.0), "hit pops big then settles (%.2f -> %.2f)" % [s0["scale"], s1["scale"]])
    st["t"] = HM.HIT_T + 0.001
    check(not bool(HM.sample(st)["visible"]), "hit marker gone after HIT_T")
    # 连续命中：叠加变粗；间隔太久重新计数
    var c: Dictionary = {"t": 1.0e9, "life": HM.HIT_T, "stack": 0, "kill": false, "head": false}
    for i in 6:
        c = HM.hit(c, false, false)
        c["t"] = 0.08
    check(int(c["stack"]) == HM.STACK_MAX, "rapid hits stack up to STACK_MAX")
    var w1 := float(HM.sample({"t": 0.08, "life": HM.HIT_T, "stack": 1, "kill": false, "head": false})["width"])
    check(float(HM.sample(c)["width"]) > w1, "stacked marker is thicker")
    c["t"] = HM.HIT_T + 0.1
    c = HM.hit(c, false, false)
    check(int(c["stack"]) == 1, "stack resets after a pause")
    # 击杀
    var k: Dictionary = HM.hit(c, true, false)
    var ks: Dictionary = HM.sample(k)
    var col: Color = ks["color"]
    check(col.r > 0.9 and col.g < 0.3 and float(k["life"]) > HM.HIT_T and float(ks["scale"]) > float(s0["scale"]), "kill: red, bigger, longer")
    k["t"] = 0.1
    k = HM.hit(k, false, false)
    check(bool(k["kill"]), "kill colour holds while the marker is alive")
    var h: Dictionary = HM.sample(HM.hit({"t": 1.0e9, "life": HM.HIT_T, "stack": 0, "kill": false, "head": false}, false, true))
    check(float(h["scale"]) > float(s0["scale"]), "headshot pops bigger")
    # 导演接线
    var r := make()
    var sounds: Array = []
    r.d.sfx = func(key: String, db: float, pitch: float) -> void: sounds.append(key)
    check(r.d.hitmark != null and r.d.hitmark is CanvasLayer and r.d.hitmark.layer > 10, "director builds a hit marker above the HUD")
    r.d._on_hit_confirmed(false)
    check(r.d.hitmark.is_showing() and r.d.hitmark.hits == 1 and sounds.has("hit_marker"), "managed: hit shows marker + tick sound")
    r.d._on_hit_confirmed(true)
    check(bool(r.d.hitmark.state["kill"]), "managed: kill turns the marker red")
    for i in 40:
        r.d._process(1.0 / 60.0)
    check(not r.d.hitmark.is_showing(), "marker fades out")
    r.d._leave()
    r.d._on_hit_confirmed(false)
    check(r.d.hitmark.hits == 2, "not managed: HUD's own marker handles it")
    r.wm.queue_free()
    r.player.queue_free()
    r.rig.queue_free()
