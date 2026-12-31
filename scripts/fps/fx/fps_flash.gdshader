shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;
// 枪口焰：mode 0 = 朝向相机的星芒（从枪后看到的主体），mode 1 = 沿枪管的扇形火舌（侧看/斜看时的形状）
uniform int mode = 0;
uniform vec3 tint : source_color = vec3(1.0, 0.68, 0.30);
uniform float intensity = 2.2;
uniform float rot = 0.0;
uniform float fan_flip = 0.0;

// Replacing the model basis for a billboard also discards the mesh scale.
uniform float billboard_scale = 1.0;

void vertex() {
	if (mode == 0) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * billboard_scale, INV_VIEW_MATRIX[1] * billboard_scale, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float s = 0.0;
	float core = 0.0;
	if (mode == 0) {
		float c = cos(rot);
		float sn = sin(rot);
		p = mat2(vec2(c, -sn), vec2(sn, c)) * p;
		float r = length(p);
		float a = atan(p.y, p.x);
		float spikes = pow(abs(cos(a * 3.0)), 8.0);
		core = exp(-r * r * 12.0);
		s = core * 1.2 + spikes * exp(-r * 3.4) * 0.85;
		s *= 1.0 - smoothstep(0.7, 1.0, r);
	} else {
		float u = mix(UV.y, 1.0 - UV.y, fan_flip);
		float v = abs(UV.x * 2.0 - 1.0);
		s = pow(1.0 - u, 1.4) * pow(1.0 - v, 2.0) * 1.1;
		core = s * s;
	}
	ALBEDO = mix(tint, vec3(1.0), clamp(core, 0.0, 1.0) * 0.8) * intensity;
	ALPHA = clamp(s, 0.0, 1.0);
}
