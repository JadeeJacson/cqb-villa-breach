extends Node3D
## 视图侧枪口效果（P4）：枪口焰（星芒 + 两片沿枪管的火舌）、一盏只照视图层的短促暖光、一点枪口余烟。
## 旧的世界侧枪口焰是个 6×6×12cm 的方块，在第一人称里既不像火也不跟枪；这里的东西挂在视图枪的 WPN_Muzzle 上，
## 与枪、手同一层同一相机，所以后坐/ADS/晃动都自动跟随。
## 由导演驱动：fire() 在每次真实开火后调一次，tick(delta) 每帧调；本节点自己不跑 _process（测试可控）。
## ADS 时整体缩到 ~45%：红点瞄具前面不能糊一团火，这是 COD 的做法。
## suppressed（装消音器）：不出星芒/火舌、暖光不亮，只从消音器口冒一缕淡烟（每发都有，但更小更淡）。

const FlashShader := preload("res://scripts/fps/fx/fps_flash.gdshader")
const PuffShader := preload("res://scripts/fps/fx/fps_puff.gdshader")

const FLASH_T := 0.055            # 焰光总时长（约 3 帧@60fps）
const FLASH_SIZE := 0.32          # 星芒边长（米，腰射；第一人称里枪口离相机很远，要比真实尺寸夸张才读得出来）
const ADS_SCALE := 0.45
const LIGHT_ENERGY := 1.6
const LIGHT_RANGE := 1.3
const PUFF_N := 5
const PUFF_T := 0.45
const PUFF_EVERY := 2             # 连射时每 N 发出一团烟，别糊满屏
const SUPP_PUFF_SIZE := 0.045     # 消音器口余烟（米）
const SUPP_PUFF_A := Vector2(0.12, 0.05)   # 余烟不透明度：腰射 / ADS

var compact := false             # Short P17 flash, independent smoke after venting.
var shots := 0
var suppressed := false           # 由导演按 weapon.data.suppressed 设置
var _t := 1.0e9
var _scale := 1.0
var _star: MeshInstance3D
var _fans: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _puffs: Array = []            # 每项 {n: MeshInstance3D, t: float, drift: Vector3, size: float, a: float}
var _puff_i := 0
var _mask := 1
var _star_mat: ShaderMaterial
var _fan_mats: Array[ShaderMaterial] = []


## layer_mask = 视图枪网格所在的渲染层（与手/枪同层，才会被视图相机画出来）
func setup(layer_mask: int) -> void:
    _mask = layer_mask
    _star_mat = _flash_mat(0)
    _star = _quad(Vector2(FLASH_SIZE, FLASH_SIZE), _star_mat)
    _star.position = Vector3(0, 0, -0.045)
    for k in 2:
        var m := _flash_mat(1)
        _fan_mats.append(m)
        var q := QuadMesh.new()
        q.size = Vector2(0.11, 0.32)
        q.orientation = PlaneMesh.FACE_Y
        var mi := MeshInstance3D.new()
        mi.mesh = q
        mi.material_override = m
        _prep(mi)
        add_child(mi)
        mi.position = Vector3(0, 0, -0.16)
        mi.rotation.z = PI * 0.5 * float(k)
        _fans.append(mi)
    _light = OmniLight3D.new()
    _light.light_color = Color(1.0, 0.78, 0.5)
    _light.omni_range = LIGHT_RANGE
    _light.light_energy = 0.0
    _light.shadow_enabled = false
    _light.light_cull_mask = layer_mask
    _light.position = Vector3(0, 0, -0.10)
    _light.visible = false
    add_child(_light)
    for i in PUFF_N:
        var pm := ShaderMaterial.new()
        pm.shader = PuffShader
        var q2 := QuadMesh.new()
        q2.size = Vector2.ONE
        var pn := MeshInstance3D.new()
        pn.mesh = q2
        pn.material_override = pm
        _prep(pn)
        pn.visible = false
        pn.top_level = compact
        add_child(pn)
        _puffs.append({"n": pn, "t": 1.0e9, "drift": Vector3.ZERO, "size": 0.1, "a": 0.2})
    _hide_flash()


func _flash_mat(mode: int) -> ShaderMaterial:
    var m := ShaderMaterial.new()
    m.shader = FlashShader
    m.set_shader_parameter("mode", mode)
    return m


func _quad(size: Vector2, mat: Material) -> MeshInstance3D:
    var q := QuadMesh.new()
    q.size = size
    var mi := MeshInstance3D.new()
    mi.mesh = q
    mi.material_override = mat
    _prep(mi)
    add_child(mi)
    return mi


func _prep(mi: MeshInstance3D) -> void:
    mi.layers = _mask
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 开一次火。seed_v 取 -1..1（状态机 jitter 即可），决定星芒旋转/大小；ads 0..1
func fire(seed_v: Vector2, ads: float) -> void:
    shots += 1
    if suppressed:
        _hide_flash()
        _t = 1.0e9
        _spawn_puff(seed_v, ads)
        return
    _t = 0.0
    var k := lerpf(1.0, ADS_SCALE, clampf(ads, 0.0, 1.0))
    _scale = k * (1.0 + 0.18 * seed_v.y)
    if compact:
        _scale *= 0.57
        _star_mat.set_shader_parameter("billboard_scale", _scale)
        _light.position.z = -0.055
    _star_mat.set_shader_parameter("rot", seed_v.x * PI)
    _star.scale = Vector3(_scale, _scale, 1.0)
    for i in _fans.size():
        if compact:
            # FACE_Y has its length on local Z. Keep the base at the muzzle.
            var depth := (0.36 + 0.08 * absf(seed_v.x)) * k
            _fans[i].scale = Vector3(_scale, 1.0, depth)
            _fans[i].position.z = -0.16 * depth
        else:
            _fans[i].scale = Vector3(_scale, 0.85 + 0.3 * absf(seed_v.x), 1.0)
        _fan_mats[i].set_shader_parameter("fan_flip", 0.0)
    _light.visible = true
    if compact or shots % PUFF_EVERY == 1:
        _spawn_puff(seed_v, ads)
    _apply(0.0)


func _spawn_puff(seed_v: Vector2, ads: float) -> void:
    var p: Dictionary = _puffs[_puff_i]
    _puff_i = (_puff_i + 1) % _puffs.size()
    p["t"] = 0.0
    var drift := Vector3(seed_v.x * 0.03, 0.05 + 0.02 * seed_v.y, -0.03)
    var origin := Vector3(0, 0, -0.02 if suppressed else -0.06)
    var opacity := SUPP_PUFF_A if suppressed else Vector2(0.20, 0.06)
    p["size"] = (SUPP_PUFF_SIZE if suppressed else 0.07) * (1.0 + 0.2 * seed_v.y)
    p["a"] = lerpf(opacity.x, opacity.y, clampf(ads, 0.0, 1.0))
    var n := p["n"] as MeshInstance3D
    if compact:
        # Each puff leaves the weapon. A turn, recoil or a reload cannot drag it back.
        origin = to_global(Vector3(0, 0, -0.014 if suppressed else -0.026))
        drift = global_basis.x * (seed_v.x * 0.022) - global_basis.z * 0.052 + Vector3.UP * (0.075 + seed_v.y * 0.018)
        p["size"] *= 0.72
        p["a"] *= 0.77
    p["origin"] = origin
    p["drift"] = drift
    n.visible = true
    _sample_puff(p, 0.0)


func _sample_puff(p: Dictionary, f: float) -> void:
    var n := p["n"] as MeshInstance3D
    var mat := n.material_override as ShaderMaterial
    var size: float = float(p["size"]) * (1.0 + 2.2 * f)
    n.scale = Vector3.ONE * size
    n.position = (p["origin"] as Vector3) + (p["drift"] as Vector3) * f
    if compact:
        mat.set_shader_parameter("billboard_scale", size)
        mat.set_shader_parameter("phase", 1.0 + 2.8 * f + 22.0 * p.drift.x)
    mat.set_shader_parameter("alpha", float(p["a"]) * (1.0 - f) * (1.0 - f))


func tick(delta: float) -> void:
    if _t < FLASH_T:
        _t += delta
        _apply(_t)
    elif _star.visible:
        _hide_flash()
    for p in _puffs:
        var t: float = p["t"]
        if t >= PUFF_T:
            continue
        t += delta
        p["t"] = t
        var n := p["n"] as MeshInstance3D
        if t >= PUFF_T:
            n.visible = false
            continue
        _sample_puff(p, t / PUFF_T)


func is_flashing() -> bool:
    return _t < FLASH_T


func active_puffs() -> int:
    var c := 0
    for p in _puffs:
        if float(p["t"]) < PUFF_T:
            c += 1
    return c


## 焰光强度随时间衰减：头两帧最亮，之后快速收掉
func _apply(t: float) -> void:
    if t >= FLASH_T:
        _hide_flash()
        return
    var f := 1.0 - t / FLASH_T
    var inten := 2.6 * f * f * (0.55 + 0.45 * _scale)
    _star.visible = true
    _star_mat.set_shader_parameter("intensity", inten)
    for i in _fans.size():
        _fans[i].visible = true
        _fan_mats[i].set_shader_parameter("intensity", inten * 0.8)
    _light.light_energy = LIGHT_ENERGY * f * _scale


func _hide_flash() -> void:
    _star.visible = false
    for m in _fans:
        m.visible = false
    _light.light_energy = 0.0
    _light.visible = false


## 复位（切枪/死亡/重新接管时调用）
func reset() -> void:
    _t = 1.0e9
    for p in _puffs:
        p["t"] = 1.0e9
        (p["n"] as MeshInstance3D).visible = false
    _hide_flash()
