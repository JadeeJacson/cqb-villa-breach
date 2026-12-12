class_name PostFX
extends CanvasLayer
## 屏幕后处理：一张全屏 shader 覆盖层做暗角 + 轻微胶片颗粒 + 致盲时的过曝与径向拖影。
## 挂在 CanvasLayer 层 7 —— 视图模型(5)之上、HUD(10) 之下：
## 枪和 3D 世界一起被压暗糊 grain，但准星、弹药数这些 UI 永远清晰可读。

## 暗角强度（0=关）。夜里这个值太大会把屋内压成一团黑，制作人可在这三个常量上调
const VIGNETTE := 0.34
## 胶片颗粒幅度：0.03 是"盯着墙才看得到"的量级，再大就抢了敌人剪影的注意力
const GRAIN := 0.03
## 运行时真值：画质与性能设置层可改（static，所以新建的 PostFX 也读得到）。
## 作者值仍留在上面的常量里 —— verify.gd 的暗角/颗粒契约量的是作者值，
## 玩家把画面调成什么样都不该把那条契约弄红。
static var vignette_amount := VIGNETTE
static var grain_amount := GRAIN
## 阵亡演出：0 = 正常，1 = 世界抽干成灰并压暗。GameManager 在玩家倒地时把它推上去。
## 这一层在 HUD 之下 —— 3D 世界与枪一起变灰，弹药数、准星这些界面字仍然清晰。
static var desat_amount := 0.0

var hud: HUD = null
var _mat: ShaderMaterial
const NightState = preload("res://scripts/tactics/night_vision_state.gd")
var _night := NightState.new()
var _sensor: SubViewport
var _sensor_camera: Camera3D
var _sensor_time := 0.0
var _sensor_pending := false
var _luminance := 0.24
var _was_nvg := false
var _deband_owned := false
var _deband_previous := false


func _ready() -> void:
    layer = 7
    desat_amount = 0.0      # 每次新场景自带一份后处理：上一局死在灰里，这一局不许接着灰
    _mat = ShaderMaterial.new()
    _mat.shader = _shader()
    var rect := ColorRect.new()
    rect.material = _mat
    rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(rect)


func _process(delta: float) -> void:
    # 致盲强度只有 HUD 那一份衰减，这里跟着它走，不再算第二套时间轴
    var blind := 0.0
    if hud != null and is_instance_valid(hud):
        blind = clampf(hud.flash_amount(), 0.0, 1.0)
    var player: Player = hud.player if is_instance_valid(hud) else null
    var enabled := is_instance_valid(player) and not player.is_dead and player.night_vision_on
    if enabled != _was_nvg:
        _set_night_deband(enabled)
        _night.reset()
        _luminance = 0.24
        _sensor_time = 0.0
        _sensor_pending = false
        _was_nvg = enabled
    if enabled:
        _update_sensor(player, delta)
        _night.update(_luminance, blind, delta, GameState.nvg_strength)
    elif is_instance_valid(_sensor):
        _sensor.render_target_update_mode = SubViewport.UPDATE_DISABLED
    _mat.set_shader_parameter("nvg", 1.0 if enabled else 0.0)
    _mat.set_shader_parameter("nvg_gain", _night.gain)
    _mat.set_shader_parameter("nvg_noise", clampf(GameState.nvg_noise, 0.0, 1.0))
    _mat.set_shader_parameter("blind", blind)
    _mat.set_shader_parameter("vignette", vignette_amount)
    _mat.set_shader_parameter("grain", grain_amount)
    _mat.set_shader_parameter("desat", desat_amount)
    _mat.set_shader_parameter("time", float(Time.get_ticks_msec()) * 0.001)


static func _shader() -> Shader:
    var s := Shader.new()
    s.code = """
shader_type canvas_item;
render_mode blend_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.34;
uniform float grain = 0.03;
uniform float desat = 0.0;
uniform float blind = 0.0;
uniform float time = 0.0;
uniform float nvg = 0.0;
uniform float nvg_gain = 1.0;
uniform float nvg_noise = 0.35;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec3 col = texture(screen, uv).rgb;

    if (nvg > 0.5) {
        float lum = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 0.0);
        // Highlight compression protects detail, not immunity to flash or bright light.
        float sensor = 1.0 - exp(-lum * nvg_gain * 1.6);
        float sparkle = (hash(FRAGCOORD.xy + vec2(mod(time * 71.0, 991.0))) - 0.5);
        sensor = clamp(sensor + sparkle * nvg_noise * 0.12, 0.0, 1.0);
        // Full-screen pale green, not a circular tube or saturated green wash.
        // Keep luminance response/gain unchanged; reduce chroma, not visibility.
        col = vec3(0.74, 1.0, 0.82) * sensor;
    }

    if (blind > 0.001) {
        // 径向多采样往屏幕中心收：越靠边拖得越远，就是闪光弹之后那种糊成一片的拖影
        vec3 smear = vec3(0.0);
        for (int i = 0; i < 5; i++) {
            float t = float(i) * 0.25 * blind * 0.06;
            smear += texture(screen, mix(uv, vec2(0.5, 0.5), t)).rgb;
        }
        col = mix(col, smear / 5.0, clamp(blind * 1.6, 0.0, 1.0));
        col += vec3(1.0, 0.97, 0.9) * blind * blind * 0.9;
    }

    if (desat > 0.001) {
        // 阵亡：先抽色再压暗，压暗只到 0.72 —— 全黑会把「倒在哪儿」这个信息一起吃掉
        float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
        col = mix(col, vec3(lum) * 0.72, desat);
    }

    float d = distance(uv, vec2(0.5, 0.5)) * 1.42;
    // NVG covers the entire viewport. Ordinary vision keeps its original vignette.
    col *= 1.0 - vignette * (1.0 - step(0.5, nvg)) * smoothstep(0.42, 1.08, d);
    col += (hash(FRAGCOORD.xy + vec2(mod(time * 53.0, 997.0))) - 0.5) * grain;
    COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
"""
    return s


func _update_sensor(player: Player, delta: float) -> void:
    # A separate 16x16 world-only meter, 4Hz while enabled. Never reads the amplified
    # screen/HUD or recursively measures its own gain. No continuous full-frame readback.
    if DisplayServer.get_name() == "headless":
        return # Headless is not a visual/sensor acceptance run.
    if not is_instance_valid(_sensor):
        _sensor = SubViewport.new()
        _sensor.name = "NightVisionMeter"
        _sensor.size = Vector2i(16, 16)
        _sensor.world_3d = player.get_world_3d()
        _sensor.render_target_update_mode = SubViewport.UPDATE_DISABLED
        _sensor.msaa_3d = Viewport.MSAA_DISABLED
        _sensor.gui_disable_input = true
        add_child(_sensor)
        _sensor_camera = Camera3D.new()
        _sensor.add_child(_sensor_camera)
        _sensor_camera.current = true
    _sensor_time -= delta
    if _sensor_time > 0.0:
        return
    if _sensor_pending:
        var image := _sensor.get_texture().get_image()
        if image != null and not image.is_empty():
            var sum := 0.0
            for y in image.get_height():
                for x in image.get_width():
                    var pixel := image.get_pixel(x, y)
                    sum += pixel.r * 0.2126 + pixel.g * 0.7152 + pixel.b * 0.0722
            _luminance = sum / float(image.get_width() * image.get_height())
    _sensor_camera.transform = player.cam.global_transform
    _sensor_camera.fov = player.cam.fov
    _sensor_camera.near = player.cam.near
    _sensor_camera.far = player.cam.far
    _sensor_camera.cull_mask = player.cam.cull_mask
    _sensor_camera.environment = player.cam.environment
    _sensor_camera.attributes = player.cam.attributes
    _sensor.render_target_update_mode = SubViewport.UPDATE_ONCE
    _sensor_pending = true
    _sensor_time = 0.25


func _set_night_deband(enabled: bool) -> void:
    # Dither before the amplified LDR read: post-gain noise alone cannot hide
    # quantized dark-world contour rings. Compatibility has no such viewport pass.
    if RenderingServer.get_current_rendering_method() == "gl_compatibility":
        return
    var viewport := get_viewport()
    if not is_instance_valid(viewport):
        return
    if enabled and not _deband_owned:
        _deband_previous = viewport.use_debanding
        viewport.use_debanding = true
        _deband_owned = true
    elif not enabled and _deband_owned:
        viewport.use_debanding = _deband_previous
        _deband_owned = false


func _exit_tree() -> void:
    _set_night_deband(false)
