shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// FPS 手臂表面（材质精修推广，源自 AR 家族样板 fps_ar_surface）：在 ak/fps_v4_surface 口径上升级——
// 1024 程序化贴图（tools/fps/gen_ar_arm_tiles.py）、布料粗糙度基线 ≥0.85、
// 袖口罗纹补法线扰动、手套指甲区（COLOR.b）独立粗糙度/高光、手部 SSS（仅 Forward+ 生效）。
uniform sampler2D leather_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D leather_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool clothing = false;
uniform vec4 textile_color : source_color = vec4(0.29, 0.34, 0.30, 1.0);
uniform vec4 leather_color : source_color = vec4(0.12, 0.13, 0.125, 1.0);
uniform vec4 panel_color : source_color = vec4(0.22, 0.25, 0.23, 1.0);
uniform vec4 nail_color : source_color = vec4(0.36, 0.30, 0.27, 1.0);
void fragment() {
    vec2 uv = UV * (clothing ? vec2(10.0, 2.0) : vec2(1.7));
    vec4 f = texture(fabric_detail, uv);
    vec4 l = texture(leather_detail, uv);
    vec3 fn = texture(fabric_normal, uv).rgb;
    vec3 ln = texture(leather_normal, uv).rgb;
    if (clothing) {
        float cuff = COLOR.r;
        float seam = exp(-pow(sin(UV.x * 6.2831853 - 0.6) / 0.024, 2.0));
        float stitch = seam * smoothstep(0.18, 0.29, fract(UV.y * 12.0));
        float rib = sin(UV.y * 160.0) * 0.028 * cuff;
        vec3 base = mix(textile_color.rgb, textile_color.rgb * 0.62, cuff);
        ALBEDO = base * (0.80 + 0.40 * f.r) * (0.94 + 0.12 * f.b) + rib + stitch * vec3(0.026, 0.029, 0.024);
        ROUGHNESS = clamp(f.g, 0.85, 0.99);
        // 袖口罗纹：沿 V 向正弦扰动切线空间法线，与 albedo 的 rib 同频同掩码。
        vec3 n = fn * 2.0 - 1.0;
        n.y += cos(UV.y * 160.0) * 0.55 * cuff;
        NORMAL_MAP = normalize(n) * 0.5 + 0.5;
        NORMAL_MAP_DEPTH = 0.55;
        SPECULAR = 0.25;
    } else {
        float panel = smoothstep(0.12, 0.82, COLOR.r);
        float knuckle = smoothstep(0.25, 0.9, COLOR.g);
        float nail = clamp(COLOR.b, 0.0, 1.0);
        vec3 base = mix(leather_color.rgb, panel_color.rgb, panel);
        base = mix(base, leather_color.rgb * 0.66, knuckle);
        base = mix(base, nail_color.rgb, nail * 0.85);
        float grain = mix(l.r, f.r, panel);
        ALBEDO = base * (0.82 + 0.36 * grain) * (1.0 - 0.16 * l.b);
        ROUGHNESS = clamp(mix(l.g, f.g, panel) + knuckle * 0.06, 0.48, 0.92);
        ROUGHNESS = mix(ROUGHNESS, 0.34, nail);
        NORMAL_MAP = mix(ln, fn, panel);
        NORMAL_MAP_DEPTH = 0.65;
        SPECULAR = mix(0.32, 0.55, nail);
        // 手部次表面散射（保守）：仅 Forward+/Vulkan 落地，Compatibility 下无效果。
        SSS_STRENGTH = 0.30 * (1.0 - nail);
    }
    METALLIC = 0.0;
}
