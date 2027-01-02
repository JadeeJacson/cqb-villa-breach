shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;
// 枪口余烟：朝向相机的柔边灰团
uniform vec3 tint : source_color = vec3(0.62, 0.62, 0.64);
uniform float alpha = 0.2;
uniform float phase = 0.0;

// Replacing the model basis for a billboard also discards the mesh scale.
uniform float billboard_scale = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * billboard_scale, INV_VIEW_MATRIX[1] * billboard_scale, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (phase != 0.0) {
		p.x += 0.105 * sin(p.y * 5.0 + phase) + 0.045 * cos(p.y * 9.0 - phase);
		p.y += 0.082 * sin(p.x * 6.0 - phase);
		p.x *= 1.3;
	}
	float r = length(p);
	ALBEDO = tint;
	ALPHA = alpha * (1.0 - smoothstep(0.15, 1.0, r));
}
