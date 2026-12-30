shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;
// 枪口余烟：朝向相机的柔边灰团
uniform vec3 tint : source_color = vec3(0.62, 0.62, 0.64);
uniform float alpha = 0.2;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	ALBEDO = tint;
	ALPHA = alpha * smoothstep(1.0, 0.15, r);
}
