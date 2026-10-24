shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    float y = world_position.y;
    float base = y < -0.2 ? -3.6 : (y < 4.0 ? 0.0 : (y < 8.2 ? 4.2 : 8.4));
    float h = y - base;
    float grain = fract(sin(dot(floor(world_position * 100.0),vec3(12.9898,78.233,37.719))) * 43758.5453);
    vec3 paint = vec3(0.70,0.69,0.63) + (grain - 0.5) * 0.015;
    float baseboard = 1.0 - smoothstep(0.16,0.18,h);
    float dado = smoothstep(0.35,0.36,h) * (1.0-smoothstep(1.05,1.06,h));
    float seam = smoothstep(0.985,0.99,fract(world_position.x * 0.8 + world_position.z * 0.8));
    ALBEDO = mix(paint,vec3(0.48,0.46,0.40),dado * 0.35);
    ALBEDO = mix(ALBEDO,vec3(0.29,0.32,0.32),baseboard);
    ALBEDO -= vec3(seam * dado * 0.025);
    ROUGHNESS = 0.84;
}
