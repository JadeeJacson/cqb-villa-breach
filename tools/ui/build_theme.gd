extends Node
## 生成 res://ui/theme.tres —— 全项目唯一的 UI 样式出处。
##
## 为什么是"生成"而不是手写 .tres：类型变体（set_type_variation）与 StyleBox 手写容易写错，
## 而这里每一条都能在 GDScript 里用强类型检查过。产物入库，改样式就改这个脚本再跑一次。
##
## 跑法（headless 即可，不需要渲染）：
##   godot --path . --headless res://tools/ui/build_theme.tscn
##
## 配色与字号必须与 scripts/ui/ui_kit.gd 的常量一致 —— tests/verify_ui.gd 里有断言钉这条。

const OUT := "res://ui/theme.tres"
const Ui := preload("res://scripts/ui/ui_kit.gd")

const SANS_REG := preload("res://fonts/NotoSansSC-Regular.ttf")
const SANS_BOLD := preload("res://fonts/NotoSansSC-Bold.ttf")

# ---- 与 ui_kit.gd 同名的常量：改一处两边一起动 ----
const INK := Ui.INK
const MUTED := Ui.MUTED
const DIM := Ui.DIM
const ACCENT := Ui.AMBER
const SCRIM := Ui.SCRIM
const OK_COL := Ui.OK
const WARN := Ui.WARN
const DANGER := Ui.DANGER
const GOLD := Ui.GOLD

const S_TINY := Ui.S_TINY
const S_BODY := Ui.S_BODY
const S_LEAD := Ui.S_LEAD
const S_TITLE := Ui.S_TITLE
const S_NUM := Ui.S_NUM
const S_HERO := Ui.S_HERO
const S_DISPLAY := Ui.S_DISPLAY

const BTN_STATES := ["normal", "hover", "pressed", "disabled", "focus"]


func _ready() -> void:
	var t := Theme.new()
	t.default_font = SANS_REG
	t.default_font_size = S_BODY

	_base(t)
	_labels(t)
	_buttons(t)
	_containers(t)
	_inputs(t)

	var err := ResourceSaver.save(t, OUT)
	print("[THEME] %s %s" % [OUT, "ok" if err == OK else "失败 " + str(err)])
	get_tree().quit(0 if err == OK else 1)


# ============================================================
#  工具
# ============================================================

func _flat(bg: Color, border := Color(0, 0, 0, 0), bw_left := 0, bw_all := 0,
		pad := Vector2.ZERO) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw_all)
	if bw_left > 0:
		s.border_width_left = bw_left
	s.set_corner_radius_all(0)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


func _empty(pad := Vector2.ZERO) -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


func _spaced(f: Font, spacing: int) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = spacing
	return v


## 文字压在 3D 场景上的命：外圈黑边 + 一层软阴影。HUD 与菜单共用同一套。
func _readable(t: Theme, type: StringName, shadow_a := 0.55) -> void:
	t.set_color("font_shadow_color", type, Color(0, 0, 0, shadow_a))
	t.set_constant("shadow_offset_x", type, 0)
	t.set_constant("shadow_offset_y", type, 2)
	t.set_constant("shadow_outline_size", type, 6)


# ============================================================
#  基类
# ============================================================

func _base(t: Theme) -> void:
	t.set_color("font_color", "Label", INK)
	_readable(t, &"Label")

	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("normal_font", "RichTextLabel", SANS_REG)
	t.set_font("bold_font", "RichTextLabel", SANS_BOLD)
	t.set_font_size("normal_font_size", "RichTextLabel", S_BODY)
	t.set_font_size("bold_font_size", "RichTextLabel", S_BODY)

	# 面板：整块深色底 + 一条极淡的边。直角、无圆角 —— 电影感来自留白不是圆角。
	t.set_stylebox("panel", "PanelContainer",
		_flat(Color(SCRIM, 0.94), Color(1, 1, 1, 0.14), 0, 1, Vector2(30, 26)))
	t.set_stylebox("panel", "Panel",
		_flat(Color(SCRIM, 0.94), Color(1, 1, 1, 0.14), 0, 1, Vector2(30, 26)))


# ============================================================
#  文本变体：靠字号与颜色分层，不靠框
# ============================================================

func _labels(t: Theme) -> void:
	# 抬头：小字 + 琥珀 + 字距，用来给一个分区起名
	t.set_type_variation("HeaderLabel", "Label")
	t.set_font("font", "HeaderLabel", _spaced(SANS_REG, 2))
	t.set_font_size("font_size", "HeaderLabel", S_TINY)
	t.set_color("font_color", "HeaderLabel", ACCENT)
	_readable(t, &"HeaderLabel")

	# 面板标题
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", SANS_BOLD)
	t.set_font_size("font_size", "TitleLabel", S_TITLE)
	t.set_color("font_color", "TitleLabel", INK)

	# 副标题：主标题下面那一行，宽字距把它和主标题拉开一个层级
	t.set_type_variation("SubtitleLabel", "Label")
	t.set_font("font", "SubtitleLabel", _spaced(SANS_REG, 8))
	t.set_font_size("font_size", "SubtitleLabel", S_TITLE)
	t.set_color("font_color", "SubtitleLabel", MUTED)
	_readable(t, &"SubtitleLabel")

	# 配置行里那个当前值：比抬头重、比正文轻，一眼能认出"这是选中的那项"
	t.set_type_variation("ValueLabel", "Label")
	t.set_font("font", "ValueLabel", SANS_BOLD)
	t.set_font_size("font_size", "ValueLabel", S_LEAD)
	t.set_color("font_color", "ValueLabel", INK)
	_readable(t, &"ValueLabel")

	# 主标题（主菜单那一行）
	t.set_type_variation("HeroLabel", "Label")
	t.set_font("font", "HeroLabel", _spaced(SANS_BOLD, 5))
	t.set_font_size("font_size", "HeroLabel", S_HERO)
	t.set_color("font_color", "HeroLabel", INK)

	# 结算那个评级大字母
	t.set_type_variation("DisplayLabel", "Label")
	t.set_font("font", "DisplayLabel", SANS_BOLD)
	t.set_font_size("font_size", "DisplayLabel", S_DISPLAY)
	t.set_color("font_color", "DisplayLabel", ACCENT)

	t.set_type_variation("MutedLabel", "Label")
	t.set_font_size("font_size", "MutedLabel", S_TINY)
	t.set_color("font_color", "MutedLabel", MUTED)
	_readable(t, &"MutedLabel")

	t.set_type_variation("DimLabel", "Label")
	t.set_font_size("font_size", "DimLabel", S_TINY)
	t.set_color("font_color", "DimLabel", DIM)
	_readable(t, &"DimLabel")

	t.set_type_variation("OkLabel", "Label")
	t.set_color("font_color", "OkLabel", OK_COL)
	t.set_type_variation("WarnLabel", "Label")
	t.set_color("font_color", "WarnLabel", WARN)
	t.set_type_variation("DangerLabel", "Label")
	t.set_color("font_color", "DangerLabel", DANGER)
	t.set_type_variation("GoldLabel", "Label")
	t.set_color("font_color", "GoldLabel", GOLD)


# ============================================================
#  按钮：全场只有一颗实心琥珀，其余全是"左竖条 + 淡底"
# ============================================================

func _buttons(t: Theme) -> void:
	# ---- 通用按钮（= ui_kit.button() 现在的样子）----
	t.set_font("font", "Button", SANS_REG)
	t.set_font_size("font_size", "Button", S_LEAD)
	t.set_color("font_color", "Button", Color(INK, 0.86))
	t.set_color("font_hover_color", "Button", ACCENT)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_focus_color", "Button", Color(INK, 0.86))
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_constant("h_separation", "Button", 8)
	t.set_stylebox("normal", "Button",
		_flat(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.16), 3, 0, Vector2(22, 8)))
	t.set_stylebox("hover", "Button",
		_flat(Color(1, 1, 1, 0.09), ACCENT, 5, 0, Vector2(22, 8)))
	t.set_stylebox("pressed", "Button",
		_flat(Color(ACCENT, 0.16), ACCENT, 7, 0, Vector2(22, 8)))
	t.set_stylebox("disabled", "Button",
		_flat(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.08), 3, 0, Vector2(22, 8)))
	t.set_stylebox("focus", "Button",
		_flat(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.16), 3, 0, Vector2(22, 8)))

	# ---- 主行动：实心琥珀 + 深字。一屏最多一颗 ----
	t.set_type_variation("PrimaryButton", "Button")
	t.set_font("font", "PrimaryButton", SANS_BOLD)
	t.set_font_size("font_size", "PrimaryButton", S_TITLE)
	t.set_color("font_color", "PrimaryButton", Color(0.07, 0.06, 0.03))
	t.set_color("font_hover_color", "PrimaryButton", Color(0.07, 0.06, 0.03))
	t.set_color("font_pressed_color", "PrimaryButton", Color(0.07, 0.06, 0.03))
	t.set_color("font_focus_color", "PrimaryButton", Color(0.07, 0.06, 0.03))
	t.set_color("font_disabled_color", "PrimaryButton", Color(0.30, 0.28, 0.22))
	t.set_stylebox("normal", "PrimaryButton",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(26, 10)))
	t.set_stylebox("hover", "PrimaryButton",
		_flat(Color(1.0, 0.86, 0.50), Color(0, 0, 0, 0), 0, 0, Vector2(26, 10)))
	t.set_stylebox("pressed", "PrimaryButton",
		_flat(Color(0.84, 0.66, 0.28), Color(0, 0, 0, 0), 0, 0, Vector2(26, 10)))
	t.set_stylebox("disabled", "PrimaryButton",
		_flat(Color(0.30, 0.27, 0.18), Color(0, 0, 0, 0), 0, 0, Vector2(26, 10)))
	t.set_stylebox("focus", "PrimaryButton",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(26, 10)))

	# ---- 主菜单条目：大字号、平时无框 ----
	t.set_type_variation("MenuItem", "Button")
	t.set_font("font", "MenuItem", SANS_REG)
	t.set_font_size("font_size", "MenuItem", S_TITLE)
	t.set_color("font_color", "MenuItem", Color(INK, 0.82))
	t.set_color("font_hover_color", "MenuItem", ACCENT)
	t.set_color("font_pressed_color", "MenuItem", ACCENT)
	t.set_color("font_focus_color", "MenuItem", Color(INK, 0.82))
	t.set_color("font_disabled_color", "MenuItem", DIM)
	t.set_stylebox("normal", "MenuItem", _empty(Vector2(18, 5)))
	t.set_stylebox("hover", "MenuItem",
		_flat(Color(1, 1, 1, 0.07), ACCENT, 4, 0, Vector2(18, 5)))
	t.set_stylebox("pressed", "MenuItem",
		_flat(Color(ACCENT, 0.16), ACCENT, 6, 0, Vector2(18, 5)))
	t.set_stylebox("disabled", "MenuItem", _empty(Vector2(18, 5)))
	t.set_stylebox("focus", "MenuItem", _empty(Vector2(18, 5)))

	# ---- 次级入口：纯文字 ----
	t.set_type_variation("LinkItem", "Button")
	t.set_font("font", "LinkItem", SANS_REG)
	t.set_font_size("font_size", "LinkItem", S_LEAD)
	t.set_color("font_color", "LinkItem", MUTED)
	t.set_color("font_hover_color", "LinkItem", ACCENT)
	t.set_color("font_pressed_color", "LinkItem", ACCENT)
	t.set_color("font_focus_color", "LinkItem", MUTED)
	t.set_color("font_disabled_color", "LinkItem", DIM)
	for st in BTN_STATES:
		t.set_stylebox(st, "LinkItem", _empty(Vector2(0, 4)))
	t.set_constant("h_separation", "LinkItem", 22)

	# ---- 配置行箭头 ----
	t.set_type_variation("ConfigArrow", "Button")
	t.set_font("font", "ConfigArrow", SANS_REG)
	t.set_font_size("font_size", "ConfigArrow", S_LEAD)
	t.set_color("font_color", "ConfigArrow", DIM)
	t.set_color("font_hover_color", "ConfigArrow", ACCENT)
	t.set_color("font_pressed_color", "ConfigArrow", ACCENT)
	t.set_color("font_focus_color", "ConfigArrow", DIM)
	for st in BTN_STATES:
		t.set_stylebox(st, "ConfigArrow", _empty(Vector2(8, 2)))

	# ---- 面板里的行按钮（装备抽屉、键位表、实验室列表都用它）----
	t.set_type_variation("PanelButton", "Button")
	t.set_font("font", "PanelButton", SANS_REG)
	t.set_font_size("font_size", "PanelButton", S_LEAD)
	t.set_color("font_color", "PanelButton", INK)
	t.set_color("font_hover_color", "PanelButton", ACCENT)
	t.set_color("font_pressed_color", "PanelButton", ACCENT)
	t.set_color("font_focus_color", "PanelButton", INK)
	t.set_color("font_disabled_color", "PanelButton", DIM)
	t.set_stylebox("normal", "PanelButton",
		_flat(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.20), 0, 1, Vector2(16, 9)))
	t.set_stylebox("hover", "PanelButton",
		_flat(Color(ACCENT, 0.12), ACCENT, 4, 1, Vector2(16, 9)))
	t.set_stylebox("pressed", "PanelButton",
		_flat(Color(ACCENT, 0.20), ACCENT, 5, 1, Vector2(16, 9)))
	t.set_stylebox("disabled", "PanelButton",
		_flat(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.10), 0, 1, Vector2(16, 9)))
	t.set_stylebox("focus", "PanelButton",
		_flat(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.20), 0, 1, Vector2(16, 9)))


# ============================================================
#  容器
# ============================================================

func _containers(t: Theme) -> void:
	# 滚动条：细、无箭头 —— 默认那根灰条会把整套风格拉回"工具软件"
	t.set_stylebox("scroll", "VScrollBar",
		_flat(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 0, Vector2(3, 0)))
	t.set_stylebox("scroll_focus", "VScrollBar",
		_flat(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 0, Vector2(3, 0)))
	t.set_stylebox("grabber", "VScrollBar",
		_flat(Color(1, 1, 1, 0.28), Color(0, 0, 0, 0), 0, 0, Vector2(3, 0)))
	t.set_stylebox("grabber_highlight", "VScrollBar",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(3, 0)))
	t.set_stylebox("grabber_pressed", "VScrollBar",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(3, 0)))
	t.set_stylebox("scroll", "HScrollBar",
		_flat(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 0, Vector2(0, 3)))
	t.set_stylebox("scroll_focus", "HScrollBar",
		_flat(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 0, Vector2(0, 3)))
	t.set_stylebox("grabber", "HScrollBar",
		_flat(Color(1, 1, 1, 0.28), Color(0, 0, 0, 0), 0, 0, Vector2(0, 3)))
	t.set_stylebox("grabber_highlight", "HScrollBar",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(0, 3)))
	t.set_stylebox("grabber_pressed", "HScrollBar",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(0, 3)))

	# 弹窗：菜单里那些二级面板（帮助/键位/夜视）用
	t.set_stylebox("panel", "PopupPanel",
		_flat(Color(SCRIM, 0.97), Color(1, 1, 1, 0.18), 0, 1, Vector2(24, 20)))
	t.set_stylebox("panel", "TooltipPanel",
		_flat(Color(SCRIM, 0.97), Color(1, 1, 1, 0.18), 0, 1, Vector2(10, 6)))


# ============================================================
#  输入件
# ============================================================

func _inputs(t: Theme) -> void:
	# 开关：默认那套圆形胶囊跟直角风格对不上
	t.set_font_size("font_size", "CheckButton", S_TINY)
	t.set_color("font_color", "CheckButton", MUTED)
	t.set_color("font_hover_color", "CheckButton", INK)
	t.set_color("font_pressed_color", "CheckButton", ACCENT)
	t.set_color("font_hover_pressed_color", "CheckButton", ACCENT)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(st, "CheckButton", _empty(Vector2(0, 4)))

	# 滑条：细槽 + 琥珀已填段
	var groove := _flat(Color(1, 1, 1, 0.14), Color(0, 0, 0, 0), 0, 0, Vector2(0, 2))
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("slider_focus", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider",
		_flat(Color(ACCENT, 0.80), Color(0, 0, 0, 0), 0, 0, Vector2(0, 2)))
	t.set_stylebox("grabber_area_highlight", "HSlider",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(0, 2)))

	# 进度条（加载页）
	var track := _flat(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 0, Vector2(0, 2))
	t.set_stylebox("background", "ProgressBar", track)
	t.set_stylebox("fill", "ProgressBar",
		_flat(ACCENT, Color(0, 0, 0, 0), 0, 0, Vector2(0, 2)))
	t.set_font_size("font_size", "ProgressBar", S_TINY)
	t.set_color("font_color", "ProgressBar", MUTED)
