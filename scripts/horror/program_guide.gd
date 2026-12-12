extends RefCounted
## 节目单仅在进度变动时重算。剧情层负责解释完成条件，卡片只关心前两个未完成目标。
var _rows: Array
var _done: Callable
var _chapter_title: Callable
var _panel: PanelContainer
var _title: Label
var _main: Label
var _next: Label
var _dirty := true
var _chapter := ""
var _flash := 0.0


func setup(panel: PanelContainer, rows: Array, done: Callable, chapter_title: Callable,
		outline: Callable) -> void:
	_panel = panel
	_rows = rows
	_done = done
	_chapter_title = chapter_title
	panel.position = Vector2(18, 14)
	panel.size = Vector2(350, 116)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_title = _label(box, 11, Color(0.60, 0.68, 0.78), outline)
	_main = _label(box, 15, Color(0.93, 0.94, 0.96), outline)
	_next = _label(box, 12, Color(0.68, 0.74, 0.82), outline)
	invalidate()


func _label(parent: Container, size: int, color: Color, outline: Callable) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	outline.call(label, 3)
	parent.add_child(label)
	return label


func invalidate() -> void:
	_dirty = true


func _finished(row: Dictionary) -> bool:
	for key in row.get("done", []):
		if _done.call(String(key)):
			return true
	return false


## 即时查询独立于 UI 缓存。读档或同帧连锁事件后，无需等待下一个物理帧。
func state(ended: bool) -> Dictionary:
	var out := {"chapter": "", "main": "", "next": ""}
	if ended:
		return out
	var found := false
	for row in _rows:
		if not row is Dictionary or _finished(row):
			continue
		if found:
			out.next = String(row.get("text", ""))
			break
		out.chapter = String(row.get("chapter", ""))
		out.main = String(row.get("text", ""))
		found = true
	return out


func tick(delta: float, chapter: String) -> void:
	if _dirty or chapter != _chapter:
		_dirty = false
		_chapter = chapter
		var page := state(false)
		_title.text = ("今晚节目单 · " + String(_chapter_title.call(page.chapter))) if page.chapter != "" else "今晚节目单"
		_next.text = ("　" + page.next) if page.next != "" else ""
		var text: String = ("▶ " + page.main) if page.main != "" else "今晚的节目单，播完了。"
		if text != _main.text:
			_main.text = text
			_flash = 1.0
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 0.72)
		_panel.modulate.a = 0.88 + 0.12 * _flash
