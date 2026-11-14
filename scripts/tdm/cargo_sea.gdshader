shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Opaque distant water; stays at least 2.8 m below the playable deck.
varying vec3 sea_position;

void vertex() {
	sea_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = sea_position.xz;
	float swell = sin(p.x * 0.15 + p.y * 0.11 + TIME * 0.48);
	float chop = sin(p.x * 0.73 - p.y * 0.58 + TIME * 0.85);
	float ripples = sin(p.x * 2.4 + p.y * 1.7 + TIME * 1.05);
	float value = 0.5 + 0.22 * swell + 0.18 * chop + 0.08 * ripples;
	ALBEDO = mix(vec3(0.035, 0.13, 0.17), vec3(0.15, 0.30, 0.33), value);
	float foam = smoothstep(0.92, 0.98, value);
	ALBEDO = mix(ALBEDO, vec3(0.57, 0.66, 0.65), foam * 0.35);
	NORMAL_MAP = vec3(0.5 + 0.035 * chop, 0.5 + 0.025 * ripples, 1.0);
	NORMAL_MAP_DEPTH = 0.65;
	METALLIC = 0.12;
	ROUGHNESS = 0.32 + 0.12 * (1.0 - value);
	SPECULAR = 0.5;
}
