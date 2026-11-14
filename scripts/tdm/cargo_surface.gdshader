shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Map-local painted steel / timber. No screen textures, lights or external assets.
uniform vec4 base_color : source_color = vec4(0.22, 0.31, 0.33, 1.0);
uniform float surface_roughness : hint_range(0.0, 1.0) = 0.76;
uniform float surface_metallic : hint_range(0.0, 1.0) = 0.35;
uniform float weathering : hint_range(0.0, 1.0) = 0.24;
uniform bool timber = false;
varying vec3 world_position;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(cell), hash31(cell + vec3(1, 0, 0)), f.x),
		mix(hash31(cell + vec3(0, 1, 0)), hash31(cell + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(cell + vec3(0, 0, 1)), hash31(cell + vec3(1, 0, 1)), f.x),
		mix(hash31(cell + vec3(0, 1, 1)), hash31(cell + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world_position;
	float broad = noise3(p * 1.7);
	float grain = noise3(p * 34.0);
	float streak = noise3(p * vec3(7.0, 0.36, 7.0));
	float rust = smoothstep(0.66, 0.9, streak * 0.65 + broad * 0.35) * weathering;
	vec3 paint = base_color.rgb * (0.91 + 0.13 * broad + 0.04 * grain);
	if (timber) {
		float growth = noise3(p * vec3(2.0, 31.0, 2.0));
		paint *= 0.80 + 0.30 * growth;
		rust = 0.0;
	}
	ALBEDO = mix(paint, vec3(0.25, 0.105, 0.045), rust);
	ROUGHNESS = clamp(surface_roughness + (grain - 0.5) * 0.12 + rust * 0.2, 0.0, 1.0);
	METALLIC = surface_metallic * (1.0 - rust);
}
