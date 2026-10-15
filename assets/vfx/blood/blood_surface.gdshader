shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform sampler2D blood_tex : source_color, filter_linear_mipmap;
uniform float growth : hint_range(0.0, 1.0) = 1.0;
uniform float dry : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform bool airborne = false;
uniform float age = 0.0;
void vertex() {
    if (airborne) {
        VERTEX += (COLOR.rgb * 5.0 - vec3(2.5)) * age + vec3(0.0, -2.0, 0.0) * age * age;
    }
}
void fragment() {
    vec4 tex = texture(blood_tex, UV);
    float reveal = 1.0 - smoothstep(max(0.0, growth * 0.74 - 0.045), growth * 0.74, length(UV - vec2(0.5)));
    ALBEDO = tex.rgb * mix(1.0, 0.66, dry);
    ALPHA = tex.a * opacity * reveal * (airborne ? 1.0 - smoothstep(0.08, 0.22, age) : smoothstep(0.0, 0.15, COLOR.a));
    ROUGHNESS = mix(0.34, 0.88, dry);
    METALLIC = 0.0;
}
