shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Standalone art experiment; UV.y is the authored leaf root-to-tip coordinate.
uniform float amplitude_m : hint_range(0.0, 0.025) = 0.0;
uniform bool animate = false;
uniform float fixed_phase = 0.0;
const float MAX_SWAY = 0.025;

void vertex() {
    float t = clamp(UV.y, 0.0, 1.0);
    // A whole number of cycles per TIME rollover keeps continuity.
    float phase = (animate ? TIME * TAU / 4.0 : fixed_phase) + dot(VERTEX.xz, vec2(3.0, 2.0));
    float reach = clamp(amplitude_m, 0.0, MAX_SWAY) * t * t;
    VERTEX.xz += reach * vec2(sin(phase), cos(phase));
    // Original smooth normals are retained intentionally in this small-sway study.
}

vec3 linear_color(vec3 value) {
    return mix(value / 12.92, pow((value + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), value));
}

void fragment() {
    ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : linear_color(COLOR.rgb);
    ROUGHNESS = 0.88;
    METALLIC = 0.0;
}
