extends CanvasLayer
## 受击画面层：全屏 ColorRect + fps_hurt.gdshader（读屏幕纹理，做去色/暗角/血丝/红闪）+ 主总线短暂低通（耳鸣）。
## 数值全来自 fps_hurt_model.gd；本节点只负责把 out 写进着色器参数和音频总线。
## 默认 layer = 9：压在游戏画面与后期(7)上、低于 HUD(10)（HUD 的血量条/弹药/准星不被染色；也不盖住暂停菜单 40）。
## 不挂在 Player 上：导演（或任何人）create 之后 add_child 即可；退出树时一定把总线恢复原状。

const Model := preload("res://scripts/fps/fx/fps_hurt_model.gd")
const HurtShader := preload("res://scripts/fps/fx/fps_hurt.gdshader")

var model := Model.new()
var audio_enabled := true
var max_hp := 100.0

var _rect: ColorRect
var _mat: ShaderMaterial
var _bus := -1
var _lp_index := -1
var _lp: AudioEffectLowPassFilter
var _active := false


func _init() -> void:
    layer = 9
    name = "FpsHurtFx"


func _ready() -> void:
    _mat = ShaderMaterial.new()
    _mat.shader = HurtShader
    _rect = ColorRect.new()
    _rect.name = "HurtRect"
    _rect.material = _mat
    _rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    _rect.visible = false
    add_child(_rect)


func on_damage(amount: float, dir: Vector2) -> void:
    model.on_damage(amount, dir)
    # 每次挨打换一组血管形状（纯视觉随机，不影响任何逻辑）
    if _mat != null:
        _mat.set_shader_parameter("seed", randf() * 40.0)


func set_dead(v: bool) -> void:
    model.set_dead(v)


## 每帧：hp = 当前血量。无事可画时整层隐藏（零开销）
func tick(delta: float, hp: float) -> void:
    model.step(delta, clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0))
    var o: Dictionary = model.out
    var any := float(o["veins"]) > 0.002 or float(o["flash"]) > 0.002 or float(o["desat"]) > 0.002 or float(o["dark"]) > 0.002
    if _rect != null:
        if any != _rect.visible:
            _rect.visible = any
        if any:
            _mat.set_shader_parameter("veins", o["veins"])
            _mat.set_shader_parameter("flash", o["flash"])
            _mat.set_shader_parameter("desat", o["desat"])
            _mat.set_shader_parameter("dark", o["dark"])
            _mat.set_shader_parameter("beat", o["beat"])
            _mat.set_shader_parameter("dir", o["dir"])
            var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
            _mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
    _apply_audio(float(o["lowpass"]))


func _apply_audio(cutoff: float) -> void:
    if not audio_enabled:
        return
    var open := cutoff >= Model.LP_OPEN - 1.0
    if open and not _active:
        return
    if _lp == null:
        _bus = AudioServer.get_bus_index("Master")
        if _bus < 0:
            return
        _lp = AudioEffectLowPassFilter.new()
        AudioServer.add_bus_effect(_bus, _lp)
        _lp_index = AudioServer.get_bus_effect_count(_bus) - 1
    _lp.cutoff_hz = cutoff
    _active = not open
    AudioServer.set_bus_effect_enabled(_bus, _lp_index, _active)


func is_audio_filtering() -> bool:
    return _active


func _exit_tree() -> void:
    _release_audio()


func _release_audio() -> void:
    if _lp != null and _bus >= 0 and _bus < AudioServer.bus_count:
        for i in AudioServer.get_bus_effect_count(_bus):
            if AudioServer.get_bus_effect(_bus, i) == _lp:
                AudioServer.remove_bus_effect(_bus, i)
                break
    _lp = null
    _lp_index = -1
    _active = false
