shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_position;
varying vec3 world_normal;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
    vec2 uv = world_position.xz / 1.2;
    vec2 edge = min(fract(uv), 1.0 - fract(uv));
    vec2 aa = max(fwidth(uv), vec2(0.0001));
    float seam = 1.0 - min(smoothstep(0.002, 0.002 + aa.x, edge.x), smoothstep(0.002, 0.002 + aa.y, edge.y));
    float stone = fract(sin(dot(floor(world_position.xz * 85.0),vec2(12.9898,78.233))) * 43758.5453);
    vec3 base = vec3(0.38,0.40,0.39) + (stone - 0.5) * 0.022;
    // Per-floor tint: cooler service basement, warmer dining level.
    float y = world_position.y;
    vec3 tint = vec3(1.0);
    if (y < -0.2) { tint = vec3(0.82,0.90,1.0); }
    else if (y >= 4.0 && y < 8.2) { tint = vec3(0.97,1.0,0.96); }
    else if (y >= 8.2) { tint = vec3(1.04,0.98,0.92); }
    base *= tint;
    ALBEDO = mix(vec3(0.49,0.51,0.50)*tint,mix(base,vec3(0.23,0.25,0.25)*tint,seam * 0.45),step(0.7,world_normal.y));
    ROUGHNESS = 0.76;
}
