extends Node
## P6 受击画面 headless 回归：数值模型（脉冲/低血量/心跳/耳鸣/死亡/强度开关/方向）、画面层节点（显隐/参数/音频低通进出）、导演接线。

const Model := preload("res://scripts/fps/fx/fps_hurt_model.gd")
const HurtFx := preload("res://scripts/fps/fx/fps_hurt_fx.gd")
const T := preload("res://tests/verify_fps_director.gd")

var _checks := 0
var _failed := 0


class HurtPlayer:
    extends T.FakePlayer
    var is_dead := false


func check(ok: bool, msg: String) -> void:
    _checks += 1
    if not ok:
        _failed += 1
        print("[FPS-HURT] FAIL: ", msg)


func _ready() -> void:
    for a in ["fire", "aim", "reload", "throw_flash", "throw_frag", "weapon_1", "weapon_2", "weapon_3"]:
        if not InputMap.has_action(a):
            InputMap.add_action(a)
    t_model_pulse()
    t_model_low()
    t_model_tinnitus()
    t_model_dead_intensity()
    t_model_dir()
    await t_layer()
    t_director()
    print("[FPS-HURT] checks=%d failed=%d" % [_checks, _failed])
    get_tree().quit(1 if _failed > 0 else 0)


func _run(m, seconds: float, hp := 1.0, dt := 1.0 / 60.0) -> void:
    for i in int(round(seconds / dt)):
        m.step(dt, hp)


func t_model_pulse() -> void:
    var m := Model.new()
    _run(m, 0.5)
    check(float(m.out["veins"]) == 0.0 and float(m.out["flash"]) == 0.0 and float(m.out["desat"]) == 0.0, "full hp, no hit: nothing drawn")
    m.on_damage(10.0, Vector2.ZERO)
    m.step(0.0, 1.0)
    var v10: float = m.out["veins"]
    var f10: float = m.out["flash"]
    check(v10 > 0.1 and f10 > 0.3, "10 damage: visible pulse + flash (%.2f/%.2f)" % [v10, f10])
    var m2 := Model.new()
    m2.on_damage(40.0, Vector2.ZERO)
    m2.step(0.0, 1.0)
    check(float(m2.out["veins"]) > v10 and float(m2.out["flash"]) > f10, "bigger hit -> stronger")
    var m3 := Model.new()
    m3.on_damage(500.0, Vector2.ZERO)
    m3.step(0.0, 1.0)
    check(float(m3.out["veins"]) <= 1.0 and float(m3.out["flash"]) <= 1.0, "clamped to 1")
    _run(m, 0.3)
    check(float(m.out["flash"]) == 0.0, "flash gone within 0.3s")
    _run(m, 1.5)
    check(float(m.out["veins"]) == 0.0, "pulse fully gone in ~1.8s at full hp (%.3f)" % float(m.out["veins"]))
    # 重复受击叠加但封顶
    var m4 := Model.new()
    for i in 5:
        m4.on_damage(15.0, Vector2.ZERO)
    m4.step(0.0, 1.0)
    check(float(m4.out["veins"]) > float(m.out["veins"]) and float(m4.out["veins"]) <= 1.0, "stacked hits add up, capped")
    # 帧率无关
    var a := Model.new()
    var b := Model.new()
    a.on_damage(30.0, Vector2.ZERO)
    b.on_damage(30.0, Vector2.ZERO)
    _run(a, 0.5, 1.0, 1.0 / 30.0)
    _run(b, 0.5, 1.0, 1.0 / 144.0)
    check(absf(float(a.out["veins"]) - float(b.out["veins"])) < 0.03, "frame-rate independent pulse (%.3f vs %.3f)" % [float(a.out["veins"]), float(b.out["veins"])])


func t_model_low() -> void:
    var m := Model.new()
    _run(m, 1.0, 0.6)
    check(float(m.out["veins"]) == 0.0 and float(m.out["desat"]) == 0.0, "60%% hp: clean")
    _run(m, 1.0, 0.5)
    check(float(m.out["desat"]) == 0.0, "exactly at threshold: still clean")
    _run(m, 1.0, 0.33)
    var v33: float = m.out["veins"]
    var d33: float = m.out["desat"]
    check(v33 > 0.15 and d33 > 0.1, "33%% hp: persistent veins + desat (%.2f/%.2f)" % [v33, d33])
    var m2 := Model.new()
    _run(m2, 1.0, 0.1)
    check(float(m2.out["desat"]) > d33 and float(m2.out["dark"]) > float(m.out["dark"]), "lower hp -> more desat/dark")
    # 心跳：低血量时 veins 在一个周期内有起伏，beat 有峰值
    var lo := 9.0
    var hi := -9.0
    var bmax := 0.0
    var mb := Model.new()
    for i in 240:
        mb.step(1.0 / 60.0, 0.2)
        lo = minf(lo, float(mb.out["veins"]))
        hi = maxf(hi, float(mb.out["veins"]))
        bmax = maxf(bmax, float(mb.out["beat"]))
    check(hi - lo > 0.1 and bmax > 0.8, "low hp heartbeat modulates veins (%.2f..%.2f, beat max %.2f)" % [lo, hi, bmax])
    check(lo > 0.3, "veins never vanish between beats at 20%% hp (%.2f)" % lo)
    # 回血后消退
    _run(mb, 0.1, 1.0)
    check(float(mb.out["veins"]) == 0.0 and float(mb.out["beat"]) == 0.0, "healed: all gone")


func t_model_tinnitus() -> void:
    var m := Model.new()
    m.on_damage(10.0, Vector2.ZERO)
    m.step(0.0, 1.0)
    check(float(m.out["lowpass"]) == Model.LP_OPEN, "small hit: no tinnitus")
    m.on_damage(30.0, Vector2.ZERO)
    m.step(0.0, 1.0)
    check(float(m.out["lowpass"]) == Model.LP_CLOSED, "big hit: low-pass closes immediately")
    _run(m, 0.25)
    check(float(m.out["lowpass"]) == Model.LP_CLOSED, "held ~0.35s")
    _run(m, 0.2)
    var mid: float = m.out["lowpass"]
    check(mid > Model.LP_CLOSED and mid < Model.LP_OPEN, "then recovering (%.0f)" % mid)
    _run(m, 1.3)
    check(float(m.out["lowpass"]) == Model.LP_OPEN, "back to open")
    var prev := 0.0
    var mono := true
    m.on_damage(40.0, Vector2.ZERO)
    _run(m, 0.36)
    for i in 80:
        m.step(1.0 / 60.0, 1.0)
        var cur: float = m.out["lowpass"]
        if cur < prev - 0.01:
            mono = false
        prev = cur
    check(mono, "recovery is monotonic")


func t_model_dead_intensity() -> void:
    var m := Model.new()
    m.set_dead(true)
    _run(m, 0.2, 0.0)
    check(float(m.out["veins"]) == 1.0 and float(m.out["desat"]) > 0.6, "dead: full veins + desat")
    m.on_damage(50.0, Vector2.ZERO)
    m.step(0.0, 0.0)
    check(float(m.out["flash"]) == 0.0, "dead: further hits ignored")
    m.set_dead(false)
    _run(m, 0.2, 1.0)
    check(float(m.out["veins"]) == 0.0, "revived at full hp: clean")
    var z := Model.new()
    z.intensity = 0.0
    z.on_damage(60.0, Vector2.RIGHT)
    z.step(0.0, 0.1)
    var all0 := float(z.out["veins"]) == 0.0 and float(z.out["flash"]) == 0.0 and float(z.out["desat"]) == 0.0 and float(z.out["dark"]) == 0.0 and float(z.out["lowpass"]) == Model.LP_OPEN
    check(all0, "intensity 0: everything off (incl. audio)")
    var h := Model.new()
    h.intensity = 0.5
    h.on_damage(30.0, Vector2.ZERO)
    h.step(0.0, 1.0)
    var f := Model.new()
    f.on_damage(30.0, Vector2.ZERO)
    f.step(0.0, 1.0)
    check(is_equal_approx(float(h.out["veins"]) * 2.0, float(f.out["veins"])), "intensity scales linearly")


func t_model_dir() -> void:
    var m := Model.new()
    m.on_damage(10.0, Vector2(1, 0))
    check((m.out["dir"] as Vector2) == Vector2.ZERO, "dir only published after step")
    m.step(0.0, 1.0)
    check((m.out["dir"] as Vector2).x > 0.99, "from the right -> screen right")
    m.on_damage(10.0, Vector2(0, 1))
    m.step(0.0, 1.0)
    check((m.out["dir"] as Vector2).y < -0.99, "from the front -> screen top")
    m.on_damage(10.0, Vector2(0, -1))
    m.step(0.0, 1.0)
    check((m.out["dir"] as Vector2).y > 0.99, "from behind -> screen bottom")
    m.on_damage(10.0, Vector2.ZERO)
    m.step(0.0, 1.0)
    check((m.out["dir"] as Vector2).y > 0.99, "unknown direction keeps last")


func t_layer() -> void:
    var fx := HurtFx.new()
    fx.audio_enabled = false
    add_child(fx)
    await get_tree().process_frame
    var rect: ColorRect = fx.get_node("HurtRect")
    check(fx.layer == 9 and not rect.visible, "layer 9 (below HUD 10), hidden at start")
    check(rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "never eats mouse")
    fx.tick(0.016, 100.0)
    check(not rect.visible, "full hp: stays hidden (zero cost)")
    fx.on_damage(20.0, Vector2(1, 0))
    fx.tick(0.016, 80.0)
    check(rect.visible, "hit: visible")
    var mat: ShaderMaterial = rect.material
    check(float(mat.get_shader_parameter("veins")) > 0.1 and (mat.get_shader_parameter("dir") as Vector2).x > 0.9, "shader params fed")
    for i in 150:
        fx.tick(0.016, 80.0)
    check(not rect.visible, "pulse over: hidden again")
    fx.tick(0.016, 20.0)
    check(rect.visible, "low hp: visible")
    fx.tick(0.016, 100.0)
    check(not rect.visible, "healed: hidden")
    fx.queue_free()
    await get_tree().process_frame
    # 音频：开启时 -> 低通加到 Master，退出树时恢复
    var bus := AudioServer.get_bus_index("Master")
    var before := AudioServer.get_bus_effect_count(bus)
    var fa := HurtFx.new()
    add_child(fa)
    await get_tree().process_frame
    fa.tick(0.016, 100.0)
    check(AudioServer.get_bus_effect_count(bus) == before and not fa.is_audio_filtering(), "no big hit: bus untouched")
    fa.on_damage(40.0, Vector2.ZERO)
    fa.tick(0.016, 60.0)
    check(AudioServer.get_bus_effect_count(bus) == before + 1 and fa.is_audio_filtering(), "big hit: one low-pass added and active")
    fa.tick(0.016, 60.0)
    check(AudioServer.get_bus_effect_count(bus) == before + 1, "not added twice")
    for i in 200:
        fa.tick(0.016, 60.0)
    check(not fa.is_audio_filtering(), "recovered: filter disabled")
    fa.on_damage(40.0, Vector2.ZERO)
    fa.tick(0.016, 60.0)
    check(fa.is_audio_filtering() and AudioServer.get_bus_effect_count(bus) == before + 1, "second big hit reuses the same effect")
    fa.queue_free()
    await get_tree().process_frame
    check(AudioServer.get_bus_effect_count(bus) == before, "exit tree: bus restored")


func t_director() -> void:
    var r := _make()
    r.d.hurt.audio_enabled = false
    var rect: ColorRect = r.d.hurt.get_node("HurtRect")
    r.d._last_hp = 100.0
    r.player.global_position = Vector3.ZERO
    r.d._tick_hurt(0.016)
    check(not rect.visible, "director: idle -> hidden")
    r.player.hp = 70.0
    r.d._on_player_damaged(70.0, Vector3(5, 0, 0))
    r.d._tick_hurt(0.016)
    check(rect.visible and (r.d.hurt.model.out["dir"] as Vector2).x > 0.9, "director: hit from right shows veins on the right")
    # 不接管时（换成别的武器）照样红
    r.d._leave()
    check(not r.d.is_managed(), "now unmanaged")
    r.d._on_player_damaged(60.0, Vector3(0, 0, 5))
    r.d._tick_hurt(0.016)
    check((r.d.hurt.model.out["dir"] as Vector2).y > 0.9, "unmanaged: still reacts (hit from behind -> bottom)")
    # 低血量 + 死亡
    r.player.hp = 20.0
    r.d._tick_hurt(0.016)
    check(float(r.d.hurt.model.out["desat"]) > 0.5, "director: low hp desaturates")
    r.player.is_dead = true
    r.d._tick_hurt(0.016)
    check(float(r.d.hurt.model.out["veins"]) == 1.0, "director: dead -> full veins")
    r.player.is_dead = false
    r.player.hp = 100.0
    for i in 5:
        r.d._tick_hurt(0.016)
    check(float(r.d.hurt.model.out["veins"]) == 0.0 and not rect.visible, "director: revive at full hp clears")
    r.d.hurt_intensity = 0.0
    r.d._on_player_damaged(40.0, Vector3(5, 0, 0))
    r.d._tick_hurt(0.016)
    check(not rect.visible, "director: hurt_intensity 0 -> nothing shown")
    # 不会重复创建
    r.d._build_hurt()
    var n := 0
    for c in r.d.get_children():
        if c is CanvasLayer and c.get_script() == HurtFx:
            n += 1
    check(n == 1, "single hurt layer")
    r.wm.queue_free()
    r.player.queue_free()
    r.rig.queue_free()


func _make() -> T.Rig:
    var r := T.Rig.new()
    r.wm = T.FakeWm.new()
    r.player = HurtPlayer.new()
    r.rig = T.FakeRig.new()
    add_child(r.wm)
    add_child(r.player)
    add_child(r.rig)
    for i in 3:
        var w := T.FakeWeapon.new()
        w.data.model_kind = ["rifle", "pistol", "shotgun"][i]
        r.wm.add_child(w)
        r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = preload("res://scripts/fps/fps_director.gd").new()
    r.wm.add_child(r.d)
    r.d.input_source = func(a: String) -> bool: return false
    var ok: bool = r.d.setup(r.wm, r.player, r.rig, func(): return preload("res://tests/fps_fake_view.gd").new())
    if ok:
        r.wm.director = r.d
        r.d.on_weapon_changed()
    return r
