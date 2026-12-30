class_name HorrorScreenFx
extends RefCounted
## 《零号频道》屏幕面状态预设（M5 表现力轮）：screen_fx.gdshader 的 uniform 出口。
## 每块屏面一份 ShaderMaterial 实例（雪花相位 time_offset 逐面错开），
## 状态表（HorrorScreens 的 off/static/programme/rec + 卡片 herald）→ uniform 只在
## 换态时写一次；动画由 shader 的 TIME 自走，逐帧零开销。
## static_strength 无障碍档（static_fx_scale）统一缩雪花量。

const SHADER := preload("res://scripts/horror/screen_fx.gdshader")

const STATE_PRESETS := {
	#           base_color                snow_tint              static  scan
	"off":      [Color(0.015, 0.02, 0.03), Color(0.4, 0.5, 0.65), 0.10, 0.22],
	"static":   [Color(0.03, 0.035, 0.05), Color(0.78, 0.86, 1.0), 1.00, 0.35],
	"programme":[Color(0.05, 0.06, 0.10), Color(0.65, 0.75, 0.95), 0.22, 0.35],
	"rec":      [Color(0.06, 0.025, 0.03), Color(1.0, 0.55, 0.5), 0.30, 0.35],
	"herald":   [Color(0.10, 0.035, 0.045), Color(1.0, 0.6, 0.5), 0.16, 0.30],
}


## 一份新屏面材质（每块屏独立实例：雪花相位/馈源各走各的）。
static func material(static_scale: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("time_offset", randf() * 37.0)
	mat.set_shader_parameter("has_feed", 0.0)
	apply_state(mat, "off", static_scale)
	return mat


## 换态写 uniform（幂等由调用方按 last_state 挡；这里只管对表落值）。
static func apply_state(mat: ShaderMaterial, state: String, static_scale: float = 1.0) -> void:
	var preset: Array = STATE_PRESETS.get(state, STATE_PRESETS["off"])
	var feed := 0.0
	if float(mat.get_shader_parameter("has_feed") if mat.get_shader_parameter("has_feed") != null else 0.0) > 0.5:
		feed = 1.0
	mat.set_shader_parameter("base_color", preset[0])
	mat.set_shader_parameter("snow_tint", preset[1])
	mat.set_shader_parameter("static_amount", float(preset[2]) * static_scale)
	mat.set_shader_parameter("scanline_amount", preset[3])
	mat.set_shader_parameter("has_feed", feed)


## 监控馈源面：吃馈源纹理、全灰阶（低清灰白监控口径）。
static func apply_feed(mat: ShaderMaterial, feed: Texture2D, static_scale: float = 1.0) -> void:
	mat.set_shader_parameter("has_feed", 1.0)
	mat.set_shader_parameter("feed_tex", feed)
	mat.set_shader_parameter("grayscale_amount", 1.0)
	mat.set_shader_parameter("base_color", Color(0.02, 0.02, 0.02))
	mat.set_shader_parameter("snow_tint", Color(0.8, 0.82, 0.85))
	mat.set_shader_parameter("static_amount", 0.16 * static_scale)
	mat.set_shader_parameter("scanline_amount", 0.30)
