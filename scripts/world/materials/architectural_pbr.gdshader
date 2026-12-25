shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Axis-aligned architectural projection in metres: one color, one GL normal,
// and one packed ORM sample per fragment. No extra slab surfaces or triplanar
// 3-way sampling. MODEL_NORMAL_MATRIX handles non-uniform instance transforms.
uniform sampler2D floor_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D service_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D service_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D service_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_orm : filter_linear_mipmap_anisotropic, repeat_enable;
// 0 wall; 1 slab/stair; 2 roof. All exposed slab undersides use ceiling plaster.
uniform int surface_kind = 0;
// M4 candidate: less intense, broader stone highlights. The false branch
// preserves the exact measured M1/M2 surface response.
uniform bool finish_v2 = false;
// M6: face mask (+X,-X,+Z,-Z) and true exported floor datum. Zero mask is
// deliberately the exact historic material path; no duplicate wall geometry.
uniform vec4 commercial_wall_faces = vec4(0.0);
uniform float commercial_wall_base_y = 0.0;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float narrow_joint(vec2 coordinates, float width) {
	vec2 edge = min(fract(coordinates), vec2(1.0) - fract(coordinates));
	vec2 footprint = max(fwidth(coordinates), vec2(0.0001));
	vec2 seam = 1.0 - smoothstep(vec2(width), vec2(width) + footprint, edge);
	return max(seam.x, seam.y);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 tangent;
	vec3 bitangent;
	vec2 projected;
	// Right-handed projection in all six orientations. Unlike UVs on BoxMesh,
	// a 50m wall and 1m wall have identical texel-to-world scale.
	if (abs(n.y) > 0.7) {
		float s = sign(n.y);
		projected = vec2(world_position.x, -s * world_position.z);
		tangent = vec3(1.0, 0.0, 0.0);
		bitangent = vec3(0.0, 0.0, -s);
	} else if (abs(n.x) > abs(n.z)) {
		float s = sign(n.x);
		projected = vec2(-s * world_position.z, world_position.y);
		tangent = vec3(0.0, 0.0, -s);
		bitangent = vec3(0.0, 1.0, 0.0);
	} else {
		float s = sign(n.z);
		projected = vec2(s * world_position.x, world_position.y);
		tangent = vec3(s, 0.0, 0.0);
		bitangent = vec3(0.0, 1.0, 0.0);
	}
	vec2 uv = projected;
	vec3 base;
	vec3 normal_map;
	vec3 orm;
	float detail_strength = 0.55;
	float y = world_position.y;
	float wall_height = y - commercial_wall_base_y;
	bool commercial_face = surface_kind == 0 && (
		(n.x > 0.7 && commercial_wall_faces.x > 0.5) ||
		(n.x < -0.7 && commercial_wall_faces.y > 0.5) ||
		(n.z > 0.7 && commercial_wall_faces.z > 0.5) ||
		(n.z < -0.7 && commercial_wall_faces.w > 0.5));
	if (commercial_face && wall_height >= 0.0 && wall_height < 1.08) {
		// Honed stone in a low, physically plausible wall skirt. Use the
		// existing CC0 stone set and one projection, not an extra mesh/decal.
		uv = vec2(projected.x, wall_height) / 0.8;
		base = texture(floor_albedo, uv).rgb;
		normal_map = texture(floor_normal, uv).rgb;
		orm = texture(floor_orm, uv).rgb;
		float neutral = dot(base, vec3(0.2126,0.7152,0.0722));
		base = mix(base, vec3(neutral), 0.64) * vec3(0.91,0.94,0.96);
		// Restrained low skirting and subtle vertical panel joints.
		float foot = 1.0 - smoothstep(0.12,0.13,wall_height);
		float joint = narrow_joint(vec2(projected.x / 0.9,0.5),0.0025);
		float cap = smoothstep(1.056,1.063,wall_height);
		base *= mix(1.0,0.58,foot);
		base *= mix(1.0,0.83,joint);
		base *= mix(1.0,0.8,cap);
		ROUGHNESS = clamp(orm.g * 0.75 + 0.18,0.58,0.88);
		detail_strength = 0.42;
	} else if (surface_kind == 1 && n.y > 0.7) {
		if (y < -0.2) {
			uv *= 0.5;
			base = texture(service_albedo, uv).rgb;
			normal_map = texture(service_normal, uv).rgb;
			orm = texture(service_orm, uv).rgb;
			ROUGHNESS = clamp(orm.g * 0.88, 0.38, 0.85);
			base *= vec3(0.88, 0.92, 0.96);
		} else {
			uv *= 1.0 / 1.2;
			base = texture(floor_albedo, uv).rgb;
			normal_map = texture(floor_normal, uv).rgb;
			orm = texture(floor_orm, uv).rgb;
			// A polished but not wet commercial floor; regular millimetre joints.
			float grout = narrow_joint(projected / 0.9, 0.003);
			base = mix(base, base * 0.45, grout * 0.6);
			base *= y > 8.1 ? vec3(1.02, 0.96, 0.90) : vec3(1.0);
			ROUGHNESS = finish_v2 ? clamp(orm.g * 0.68 + 0.16, 0.36, 0.75) : clamp(orm.g * 0.57 + 0.08, 0.22, 0.62);
		}
	} else if (surface_kind == 2 && n.y > 0.7) {
		uv *= 0.5;
		base = texture(concrete_albedo, uv).rgb;
		normal_map = texture(concrete_normal, uv).rgb;
		orm = texture(concrete_orm, uv).rgb;
		base = mix(vec3(dot(base, vec3(0.2126, 0.7152, 0.0722))), base, 0.2);
		ROUGHNESS = max(orm.g, 0.72);
	} else {
		// Actual plaster maps rather than solid-color walls/white-model ceilings.
		uv *= 0.9;
		base = texture(plaster_albedo, uv).rgb;
		normal_map = texture(plaster_normal, uv).rgb;
		orm = texture(plaster_orm, uv).rgb;
		ROUGHNESS = clamp(orm.g, 0.66, 0.96);
		if (commercial_face) {
			// Avoid a second skirting strip at the top of tall walls: use the
			// actual floor datum only for the material below, paint above.
			base *= vec3(0.94,0.92,0.89);
		} else if (n.y < -0.7 && surface_kind != 0) {
			float tile_line = narrow_joint(projected / 0.6, 0.003);
			base *= mix(vec3(0.78, 0.79, 0.80), vec3(0.35, 0.37, 0.38), tile_line * 0.68);
			detail_strength = 0.45;
		} else {
			float base_y = y < -0.2 ? -3.6 : (y < 4.0 ? 0.0 : (y < 8.2 ? 4.2 : 8.4));
			float h = y - base_y;
			float skirting = (1.0 - smoothstep(0.16, 0.18, h)) * step(abs(n.y), 0.5);
			float dado = smoothstep(0.34, 0.36, h) * (1.0 - smoothstep(1.04, 1.06, h));
			base *= mix(vec3(0.92, 0.90, 0.86), vec3(0.70, 0.67, 0.61), dado * 0.38);
			base *= mix(vec3(1.0), vec3(0.33, 0.36, 0.38), skirting);
		}
	}
	vec2 sampled_xy = normal_map.rg * 2.0 - 1.0;
	sampled_xy *= detail_strength;
	float sampled_z = sqrt(max(0.001, 1.0 - dot(sampled_xy, sampled_xy)));
	vec3 resolved_normal = normalize(tangent * sampled_xy.x + bitangent * sampled_xy.y + n * sampled_z);
	NORMAL = normalize((VIEW_MATRIX * vec4(resolved_normal, 0.0)).xyz);
	ALBEDO = base;
	AO = orm.r;
	METALLIC = 0.0;
	SPECULAR = commercial_face && wall_height >= 0.0 && wall_height < 1.08 ? 0.38 : (finish_v2 && surface_kind == 1 && n.y > 0.7 && y >= -0.2 ? 0.37 : 0.48);
}
