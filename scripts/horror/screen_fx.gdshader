shader_type spatial;
render_mode unshaded, cull_disabled;
// 《零号频道》屏幕面（M5 表现力轮）：雪花/扫描线/滚条 + 可选监控馈源。
// 纯 ALU 动画（TIME 驱动，零纹理零逐帧上传），只画屏面小面积——设计第 6 节
// 「静电/扫描线只出现在屏幕内」的落地。uniform 全部走 HorrorScreenFx.apply_state。

uniform float has_feed : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D feed_tex : source_color, filter_linear;
uniform float grayscale_amount : hint_range(0.0, 1.0) = 0.0;
uniform float static_amount : hint_range(0.0, 1.0) = 1.0;
uniform float scanline_amount : hint_range(0.0, 1.0) = 0.35;
uniform vec4 base_color : source_color = vec4(0.02, 0.03, 0.05, 1.0);
uniform vec4 snow_tint : source_color = vec4(0.72, 0.82, 1.0, 1.0);
uniform float time_offset = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float t = floor(TIME * 22.0 + time_offset);
	// 雪花：逐帧块噪 + 一条缓慢上滚的亮条（模拟场不同步）
	vec2 cell = floor(UV * vec2(240.0, 140.0));
	float n = hash(cell + vec2(t * 17.0, t * 3.0));
	float roll = step(0.982, fract(UV.y + TIME * 0.09)) * 0.4;
	// 扫描线：细密暗纹，屏幕内的唯一"滤镜"（设计红线：不做全屏滤镜）
	float scan = 1.0 - scanline_amount * (0.5 + 0.5 * sin(UV.y * 480.0));
	vec3 base = base_color.rgb;
	if (has_feed > 0.5) {
		vec3 f = texture(feed_tex, UV).rgb;
		float g = dot(f, vec3(0.299, 0.587, 0.114));
		base = mix(f, vec3(g), grayscale_amount);
	}
	vec3 snow = snow_tint.rgb * (n * 0.85 + 0.15 + roll);
	vec3 col = mix(base, snow, static_amount) * scan;
	ALBEDO = col;
	EMISSION = col * 1.2;
}
