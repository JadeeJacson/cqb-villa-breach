shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// FPS 袖子表面 + GPU 双四元数蒙皮：vertex 段逐字移植自 shotgun/m870_sleeve.gdshader
// （PR58 袖子为绕开 LBS 前臂扭转塌陷而建），fragment 段与 fps_arm_surface.gdshader 保持一致。
// CUSTOM0=紧凑绑定下标（float），CUSTOM1=原始权重（verbatim）；源网格/骨骼不变。
uniform sampler2D leather_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D leather_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool clothing = false;
uniform vec4 textile_color : source_color = vec4(0.29, 0.34, 0.30, 1.0);
uniform vec4 leather_color : source_color = vec4(0.12, 0.13, 0.125, 1.0);
uniform vec4 panel_color : source_color = vec4(0.22, 0.25, 0.23, 1.0);
uniform vec4 nail_color : source_color = vec4(0.36, 0.30, 0.27, 1.0);

// Original rest-space vertices and normals, detached from Godot linear skinning.
// CUSTOM0 is compact bind indices; CUSTOM1 preserves original weights verbatim.
uniform vec4 real_q[16];
uniform vec4 dual_q[16];
vec4 qmul(vec4 a, vec4 b) {
    return vec4(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz));
}
vec3 qrot(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
void vertex() {
    ivec4 ids = ivec4(CUSTOM0);
    vec4 weights = CUSTOM1;
    vec4 reference = real_q[ids.x];
    vec4 r = vec4(0.0); vec4 d = vec4(0.0);
    for (int k = 0; k < 4; k++) {
        vec4 qr = real_q[ids[k]]; vec4 qd = dual_q[ids[k]];
        float w = weights[k] * (dot(qr, reference) < 0.0 ? -1.0 : 1.0);
        r += qr * w; d += qd * w;
    }
    float len = max(length(r), 0.000001); r /= len; d /= len;
    d -= r * dot(r, d);
    vec3 t = 2.0 * qmul(d, vec4(-r.xyz, r.w)).xyz;
    VERTEX = qrot(r, VERTEX) + t;
    NORMAL = qrot(r, NORMAL);
    TANGENT = qrot(r, TANGENT); BINORMAL = qrot(r, BINORMAL);
}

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
        SSS_STRENGTH = 0.30 * (1.0 - nail);
    }
    METALLIC = 0.0;
}
