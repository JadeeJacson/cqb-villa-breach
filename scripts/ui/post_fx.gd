class_name PostFX
extends CanvasLayer
## 屏幕后处理：一张全屏 shader 覆盖层做暗角 + 轻微胶片颗粒 + 致盲时的过曝与径向拖影。
## 挂在 CanvasLayer 层 7 —— 视图模型(5)之上、HUD(10) 之下：
## 枪和 3D 世界一起被压暗糊 grain，但准星、弹药数这些 UI 永远清晰可读。

## 暗角强度（0=关）。夜里这个值太大会把屋内压成一团黑，制作人可在这三个常量上调
const VIGNETTE := 0.34
## 胶片颗粒幅度：0.03 是"盯着墙才看得到"的量级，再大就抢了敌人剪影的注意力
const GRAIN := 0.03

var hud: HUD = null
var _mat: ShaderMaterial


func _ready() -> void:
    layer = 7
    _mat = ShaderMaterial.new()
    _mat.shader = _shader()
    var rect := ColorRect.new()
    rect.material = _mat
    rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(rect)


func _process(_delta: float) -> void:
    # 致盲强度只有 HUD 那一份衰减，这里跟着它走，不再算第二套时间轴
    var blind := 0.0
    if hud != null and is_instance_valid(hud):
        blind = clampf(hud.flash_amount(), 0.0, 1.0)
    _mat.set_shader_parameter("blind", blind)
    _mat.set_shader_parameter("vignette", VIGNETTE)
    _mat.set_shader_parameter("grain", GRAIN)
    _mat.set_shader_parameter("time", float(Time.get_ticks_msec()) * 0.001)


static func _shader() -> Shader:
    var s := Shader.new()
    s.code = """
shader_type canvas_item;
render_mode blend_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.34;
uniform float grain = 0.03;
uniform float blind = 0.0;
uniform float time = 0.0;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec3 col = texture(screen, uv).rgb;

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

    float d = distance(uv, vec2(0.5, 0.5)) * 1.42;
    col *= 1.0 - vignette * smoothstep(0.42, 1.08, d);
    col += (hash(FRAGCOORD.xy + vec2(mod(time * 53.0, 997.0))) - 0.5) * grain;
    COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
"""
    return s
