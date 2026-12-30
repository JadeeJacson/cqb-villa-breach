extends Node
## 灯的行为件：真实白炽灯的三件事 —— 通电预热、50Hz 微闪、偶尔电压掉一下。
##
## 为什么要有这一层而不是把灯调成常亮：
## 白膜期的房间灯是一个能量不变的 OmniLight，一眼就能看出"这是渲染器在打光"。
## 白炽灯丝有热惯性（开灯那 0.4 秒是从暗红爬到白亮），50Hz 市电让它每周期两次微暗，
## 电压波动偶尔抖一下 —— 这三条叠起来，灯才像"屋里有个电器在烧"，而不是一个光源标记。
##
## 三条纪律：
## 1) **不许抽全局 randf()**：整局的布点/巡逻/物证共用一条随机流，道具多抽一次等于重洗关卡
##    （README 里那条老教训）。闪的时机用 `hash(get_instance_id())` + 时间正弦，确定性且各灯不同步。
## 2) **只写 energy/emission，不改 visible**：灯预算（light_budget.gd）用 `visible=false` 关灯，
##    我们要是也去写 visible 就会跟限流打架。
## 3) 灯必须进组 `villa_lights`，让限流那套账能看见它（默认不裁，但账本要能数到）。

const Tex = preload("res://scripts/props/props_tex.gd")

enum Mode { INCANDESCENT, FLUORESCENT, LED, FAULTY }

## 由 builder 填好
var light: Light3D = null
var filament: MeshInstance3D = null          # 灯丝/灯管本体（自发光网格）
var envelope: MeshInstance3D = null          # 玻璃壳（点灯时透出辉光）
var shade: MeshInstance3D = null             # 灯罩（织物透光）
var base_energy := 1.0                        # 标定后的灯能量
var base_filament := 6.0                      # 灯丝自发光能量
var kelvin := 2700.0
var mode := Mode.INCANDESCENT
var on := true
## 额外联动的自发光面（停电模式绑定进来的透光罩/扩散板等）：
## [{"mat": StandardMaterial3D, "base": 原 emission_energy_multiplier}]
## _write 按 lit 同步开关与倍率——灯灭罩也灭，合闸预热时罩跟着一起爬亮。
var extras: Array = []

## 运行时
# This fixture-only comfort path starts from the values actually last written,
# even when selected during an irregular tube strike or in a paused menu.
var _steady := false
var _last_lit := 0.0
var _last_glow := 0.0
const STEADY_RISE := .45
var _warm := 1.0          # 预热进度 0..1（白炽灯丝的热惯性）
var _t := 0.0
var _seed_i := 0
var _strike := 0.0        # 荧光灯启动：还没点着的累计时间


func _ready() -> void:
    # An initially unpowered lamp is cold; do not spend the first frames cooling a filament that never lit.
    _warm = 1.0 if on else 0.0
    _seed_i = absi(hash(get_instance_id())) % 9973
    # The prop toolkit can also run standalone without a game autoload.
    var prefs := get_node_or_null("/root/GameState")
    if prefs != null and prefs.has_signal("steady_fixture_lights_changed"):
        _steady = bool(prefs.get("steady_fixture_lights"))
        prefs.connect("steady_fixture_lights_changed", _set_steady)
    if light != null and not light.is_in_group("villa_lights"):
        light.add_to_group("villa_lights")
    _write(1.0 if on else 0.0, 1.0 if on else 0.0)


func _set_steady(enabled: bool) -> void:
    if enabled == _steady:
        return
    _steady = enabled
    if not enabled:
        # Do not replay a cold-start sequence when a powered fixture was steady.
        _warm = _last_glow if on else 0.0
        _strike = 1.6 if on else 0.0


func set_on(v: bool) -> void:
    if v == on:
        return
    on = v
    if not on:
        _warm = 0.0 if mode == Mode.INCANDESCENT else 1.0
        _strike = 0.0
        if _steady:
            _write(0.0, 0.0)


func toggle() -> void:
    set_on(not on)


func is_on() -> bool:
    return on


func _process(delta: float) -> void:
    _t += delta
    if _steady:
        if not on:
            _write(0.0, 0.0)
        else:
            var step := maxf(delta, 0.0) / STEADY_RISE
            _write(move_toward(_last_lit, 1.0, step), move_toward(_last_glow, 1.0, step))
        return
    if mode == Mode.INCANDESCENT:
        # 热惯性：灯丝 ~0.45s 升到全亮，光比灯丝再慢半拍（玻璃壳和房间亮起来要更久一点）
        var goal := 1.0 if on else 0.0
        _warm = move_toward(_warm, goal, delta / 0.45)
        var flick := _incandescent_flicker()
        var lit := _warm * _warm * (1.0 - flick)
        var glow := _warm * (1.0 - flick * 1.6)
        _write(lit, glow)
    elif mode == Mode.FLUORESCENT:
        _strike += delta if on else -delta * 2.0
        _strike = clampf(_strike, -0.1, 1.6)
        var s := _fluorescent_strike()
        _write(s, s)
    elif mode == Mode.FAULTY:
        _write(_faulty(), _faulty())
    else:
        var v := 1.0 if on else 0.0
        _write(v, v)


## 白炽：100Hz 的两次/周期微暗（人眼几乎读不出，但贴在墙上/桌上的高光会呼吸）
## + 每 ~7 秒一次很短的电压抖。
func _incandescent_flicker() -> float:
    var hum := 0.011 + 0.006 * sin(_t * 314.159 + float(_seed_i))
    var phase := fposmod(_t * 0.137 + float(_seed_i) * 0.011, 1.0)
    var dip := 0.0
    if phase < 0.018:
        dip = sin(phase / 0.018 * PI) * 0.16
    return hum + dip


## 荧光灯启动：闪两下 → 灭一下 → 稳定。冷机（没点着）时是暗红 electrode。
func _fluorescent_strike() -> float:
    if not on:
        return 0.0
    var k := _strike
    if k < 0.10:
        return 0.0
    if k < 0.16:
        return 0.75
    if k < 0.22:
        return 0.05
    if k < 0.30:
        return 0.90
    if k < 0.36:
        return 0.12
    if k < 0.52:
        return 1.0
    return 0.97 + 0.03 * sin(_t * 289.0 + float(_seed_i))


## 坏灯（接触不良的旧灯具）：亮一段 → 猛灭一段 → 复燃抽搐两下才稳住。
## 周期与相位都由 _seed_i 派生，各灯不同步、整局确定性，不碰全局随机流。
func _faulty() -> float:
    if not on:
        return 0.0
    var period := 3.1 + float(_seed_i % 7) * 0.42          # 3.1..5.6s，各灯错开
    var k := fposmod(_t / period + float(_seed_i % 13) * 0.077, 1.0)
    if k < 0.62:
        return 1.0
    if k < 0.78:
        return 0.0                                          # 主熄灭窗
    # 复燃抽搐：两下闪 + 一次半亮，然后进下一周期
    var twitch := (k - 0.78) / 0.22
    if twitch < 0.18:
        return 0.9
    if twitch < 0.30:
        return 0.0
    if twitch < 0.46:
        return 0.55
    if twitch < 0.60:
        return 0.0
    return 0.25


func _write(lit: float, glow: float) -> void:
    _last_lit = lit
    _last_glow = glow
    if light != null:
        light.light_energy = base_energy * lit
    if filament != null and filament.material_override is StandardMaterial3D:
        var fm := filament.material_override as StandardMaterial3D
        fm.emission_energy_multiplier = maxf(base_filament * glow, 0.0)
        # A warming filament changes hue up to its own rating. Tubes/LEDs keep their authored tint.
        if mode == Mode.INCANDESCENT:
            fm.emission = Tex.kelvin_to_rgb(lerpf(600.0, kelvin, clampf(glow, 0.0, 1.0)))
    if envelope != null and envelope.material_override is StandardMaterial3D:
        var em := envelope.material_override as StandardMaterial3D
        if em.emission_enabled:
            em.emission_energy_multiplier = maxf(3.2 * glow, 0.0)
    if shade != null and shade.material_override is StandardMaterial3D:
        var sm := shade.material_override as StandardMaterial3D
        if sm.emission_enabled:
            sm.emission_energy_multiplier = maxf(0.85 * lit, 0.0)
    for e in extras:
        var m: StandardMaterial3D = e["mat"]
        if not is_instance_valid(m):
            continue
        m.emission_enabled = lit > 0.02
        m.emission_energy_multiplier = float(e["base"]) * maxf(lit, 0.0)


## 供实验场/回归读：这一盏此刻有多亮（0..1，不含颜色）
func brightness() -> float:
    if light == null:
        return 0.0
    return light.light_energy / maxf(base_energy, 0.0001)
