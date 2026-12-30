shader_type canvas_item;
// 受击画面：边缘血丝（血管状）+ 红闪 + 低血量去色/暗角。中心区域不画，不挡准星。
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float veins = 0.0;      // 0..1
uniform float flash = 0.0;      // 0..1
uniform float desat = 0.0;      // 0..1
uniform float dark = 0.0;       // 0..1
uniform float beat = 0.0;       // 0..1
uniform vec2 dir = vec2(0.0);   // 屏幕空间来袭方向（x 右、y 下）
uniform float aspect = 1.7778;
uniform float seed = 0.0;
uniform vec3 blood : source_color = vec3(0.55, 0.02, 0.02);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 细脊线：噪声在 0.5 附近的“山脊”→ 血管；两层不同尺度叠出分叉
// 返回 vec2(血管芯, 周围的淡红晕)；sharp 越小血管越粗
vec2 ridge(vec2 p, float sharp) {
	float n = vnoise(p) * 0.65 + vnoise(p * 2.1 + 7.3) * 0.35;
	float rd = 1.0 - abs(n * 2.0 - 1.0);
	return vec2(pow(rd, sharp), pow(rd, 4.0));
}

void fragment() {
	vec4 scene = texture(screen_tex, SCREEN_UV, 0.0);
	vec2 c = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(c) / (0.5 * length(vec2(aspect, 1.0)));   // 0 中心 .. 1 角
	vec2 nd = c / max(length(c), 1e-4);
	// 来袭方向那一侧更重（无方向时均匀）
	float side = 1.0;
	if (dot(dir, dir) > 0.01) {
		side = 0.65 + 0.35 * dot(nd, normalize(dir)) + 0.2;
	}
	float lvl = veins * clamp(side, 0.3, 1.2);
	// 血丝从边缘往里“爬”：强度越大伸得越深；中心 0.42 以内永远不画
	float reach = mix(0.80, 0.52, clamp(lvl, 0.0, 1.0));
	float edge = smoothstep(reach, 1.0, r);
	// 径向拉伸的坐标，让血管大体沿半径方向生长
	float ang = atan(c.y, c.x);
	vec2 q = vec2(ang * 5.0, r * 7.0 + seed);
	q += vec2(vnoise(q * 0.7) * 1.6, vnoise(q * 0.7 + 3.1) * 1.2);
	vec2 rg = ridge(q, mix(15.0, 6.0, clamp(lvl, 0.0, 1.0)));
	float amp = edge * smoothstep(0.0, 0.3, lvl) * (0.85 + 0.5 * beat);
	float v = rg.x * amp;
	float glow = rg.y * amp * 0.22;
	float vig = pow(edge, 1.6) * lvl * 0.75 + dark * pow(smoothstep(0.35, 1.05, r), 1.6) * 0.6;
	float centerMask = smoothstep(0.40, 0.58, r);
	vec3 col = scene.rgb;
	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g), desat);
	col = mix(col, blood * 0.55, clamp(vig, 0.0, 0.8) * centerMask);
	col = mix(col, blood * 0.9, clamp(glow, 0.0, 0.5) * centerMask);
	col = mix(col, blood * 1.15, clamp(v, 0.0, 0.95) * centerMask);
	col = mix(col, vec3(0.8, 0.05, 0.03), flash * 0.28 * smoothstep(0.25, 0.9, r));
	COLOR = vec4(col, 1.0);
}
