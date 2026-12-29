shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Isolated calibration cards only. All comparison arms use identical
// micro-normal/roughness inputs and lighting; only albedo mode differs.
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D scan_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 scan_mean = vec3(.1223,.0886,.0710);
uniform float correction = 0.0; // -1: flat anchor; 0: raw multiply; 1: normalized
uniform float base_roughness = .76;
void fragment() {
    vec3 scan = texture(scan_albedo, UV).rgb;
    vec3 relative = clamp(scan / max(scan_mean, vec3(.01)), vec3(.45), vec3(1.75));
    vec3 normalized = mix(vec3(1.0), relative, .65);
    vec3 multiplier = correction < 0.0 ? vec3(1.0) : mix(scan, normalized, correction);
    ALBEDO = clamp(base_color.rgb * multiplier, vec3(0.0), vec3(1.0));
    vec3 orm = texture(scan_orm, UV).rgb;
    NORMAL_MAP = texture(scan_normal, UV).rgb;
    NORMAL_MAP_DEPTH = .42;
    ROUGHNESS = clamp(base_roughness + (orm.g - .5) * .18, .56, .98);
    AO = mix(1.0, orm.r, .35);
    METALLIC = 0.0;
    SPECULAR = .38;
}
