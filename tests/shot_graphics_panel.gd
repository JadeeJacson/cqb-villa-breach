extends Node
## 画质与性能面板的出图工具（人工目视用，不进门禁）。
##
## 用法（有窗口才能出图；headless 是 dummy 渲染器，截出来是空的）：
##   godot --path . res://tests/shot_graphics_panel.tscn
## 出图：F:/Dev/Projects/game-lab/_scratch/graphics_panel_*.png
##
## 它同时是**排版自检**：每张图落盘前先问 ui_kit.audit()，有违规就把句子打进日志，
## 免得「图看着还行、回归其实红了」两处各说各话。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const Gfx := preload("res://scripts/core/graphics_settings.gd")
const GraphicsPanel := preload("res://scripts/ui/graphics_panel.gd")

const OUT := "F:/Dev/Projects/game-lab/_scratch/"

var _panel: CanvasLayer
var _dirty := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_panel = GraphicsPanel.new()
	_panel.name = "画质与性能"
	add_child(_panel)
	_panel.open_panel()
	await _settle()
	await _snap("graphics_panel_01_display.png", "显示与分辨率")
	for gid in ["render", "shadow", "env", "perf", "actor"]:
		_panel._pick_group(gid)
		await _settle()
		await _snap("graphics_panel_%s.png" % gid, gid)
	print("[SHOT-GRAPHICS] 排版违规 %d 组" % _dirty)
	get_tree().quit(mini(_dirty, 1))


func _settle() -> void:
	for i in 6:
		await get_tree().process_frame


func _snap(name: String, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var bad := Ui.audit(_panel)
	for line in bad:
		print("       · ", line)
	if not bad.is_empty():
		_dirty += 1
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		print("[SHOT-GRAPHICS] 没有拿到画面（headless？）跳过 %s" % name)
		return
	var path := OUT + name
	var err := img.save_png(path)
	print("[SHOT-GRAPHICS] %s（%s）→ %s 尺寸 %dx%d 违规 %d" % [
		tag, name, path, img.get_width(), img.get_height(), bad.size()])
	if err != OK:
		push_error("截图保存失败：" + path)
