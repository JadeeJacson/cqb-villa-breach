shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Stable object-space grain follows the moving part. Mipmaps keep the weave
// and the brushed finish from sparkling as the view rolls through 90 degrees.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float metal = 0.0;
uniform float rough = 0.6;
uniform int surface = 0;
varying vec3 local_pos;
varying vec3 axis_weight;

void vertex() {
    local_pos = VERTEX;
    axis_weight = pow(abs(NORMAL), vec3(5.0));
    axis_weight /= max(dot(axis_weight,vec3(1.0)),0.001);
    if (!OUTPUT_IS_SRGB) {
        COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055)/1.055,vec3(2.4)),
            step(vec3(0.04045),COLOR.rgb));
    }
}

void fragment() {
    vec3 p = local_pos * (surface == 1 ? 12.0 : 14.0);
    vec3 sample_color = texture(grain,p.yz).rgb * axis_weight.x
        + texture(grain,p.xz).rgb * axis_weight.y
        + texture(grain,p.xy).rgb * axis_weight.z;
    float dots = sample_color.r - 0.5;
    float patina = sample_color.g - 0.5;
    float height = sample_color.b - 0.5;
    float tone = 0.81 + 0.095 * dots + 0.05 * patina;
    if (surface == 1) {
        // Exposed wrist
        tone = 0.73 + dots * 0.24 + patina * 0.10;
    } else if (surface == 2) {
        tone = 0.81 + height * 0.19 + dots * 0.2 + patina * 0.13;
    }
    ALBEDO = COLOR.rgb * tone;
    ROUGHNESS = clamp(rough + dots * 0.2 + patina * 0.08,0.24,0.98);
    METALLIC = metal;
    SPECULAR = surface == 0 ? 0.43 : 0.25;
}
