class_name HorrorPaperTex
extends RefCounted
## 《零号频道》纸面渲染到纹理（M5 表现力轮）：SubViewport 里摆一版式化纸样，
## 抓一帧成 ImageTexture 后立刻释放视口——一次性成本（每份文档一张），
## 运行时零开销。桌面/地面散纸与全屏阅读面板共用同一张纹理。
## 跑法口径同捕获探针：两帧 + frame_post_draw 再抓（首帧材质未编译会抓空）。

const SIZE := Vector2i(512, 704)
const PAPER := Color(0.93, 0.90, 0.81)
const INK := Color(0.16, 0.14, 0.12)
const INK_FAINT := Color(0.36, 0.33, 0.29)


## 生成一张纸面纹理；parent 需在树上（await 需要 SceneTree）。
## headless 渲染是 dummy、frame_post_draw 不发（2026-11-15 实证：死等卡建图）——
## 结构照建但给纯色占位纸面，真纹理只在图形模式生成。
func make(parent: Node, title: String, body: String) -> Texture2D:
	var tree := parent.get_tree()
	if tree == null:
		return null
	if DisplayServer.get_name() == "headless":
		var ph := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		ph.fill(PAPER)
		return ImageTexture.create_from_image(ph)
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(vp)
	var bg := ColorRect.new()
	bg.color = PAPER
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(bg)
	# 纸边暗框（旧纸的边）：比纸面大一圈的深色垫底，边缘露出一线
	var border := ColorRect.new()
	border.color = Color(0.72, 0.66, 0.54)
	border.offset_left = 8.0
	border.offset_top = 8.0
	border.offset_right = -8.0
	border.offset_bottom = -8.0
	border.set_anchors_preset(Control.PRESET_FULL_RECT)
	border.offset_left = 8.0
	border.offset_top = 8.0
	border.offset_right = -8.0
	border.offset_bottom = -8.0
	vp.add_child(border)
	var inner := ColorRect.new()
	inner.color = PAPER
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 13.0
	inner.offset_top = 13.0
	inner.offset_right = -13.0
	inner.offset_bottom = -13.0
	vp.add_child(inner)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", INK)
	title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title_label.offset_left = 30.0
	title_label.offset_top = 30.0
	title_label.offset_right = -30.0
	title_label.offset_bottom = 30.0 + 36.0
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vp.add_child(title_label)
	var rule := ColorRect.new()
	rule.color = Color(0.55, 0.5, 0.42)
	rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rule.offset_left = 30.0
	rule.offset_top = 78.0
	rule.offset_right = -30.0
	rule.offset_bottom = 80.0
	vp.add_child(rule)
	var body_label := Label.new()
	body_label.text = body
	body_label.add_theme_font_size_override("font_size", 19)
	body_label.add_theme_color_override("font_color", INK_FAINT)
	body_label.add_theme_constant_override("line_spacing", 6)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	body_label.offset_left = 32.0
	body_label.offset_top = 98.0
	body_label.offset_right = -32.0
	body_label.offset_bottom = -32.0
	vp.add_child(body_label)
	# 两帧 + post_draw（上限 8 帧：渲染不推进不再死等，抓到什么算什么）
	var got := [false]
	var on_draw := func() -> void: got[0] = true
	RenderingServer.frame_post_draw.connect(on_draw, CONNECT_ONE_SHOT)
	for i in 8:
		await tree.process_frame
		if got[0] and i >= 1:
			break
	if not got[0] and RenderingServer.frame_post_draw.is_connected(on_draw):
		RenderingServer.frame_post_draw.disconnect(on_draw)
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null:
		return null
	return ImageTexture.create_from_image(img)
