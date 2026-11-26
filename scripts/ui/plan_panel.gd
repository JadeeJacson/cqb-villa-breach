class_name PlanPanel
extends Control
## P3「计划-突袭」行动计划面板：平面图规划界面（制作人 2026-10-13 简报口径）。
## 从暂停菜单打开，读关卡 definition（rooms/portals/anchors）渲染俯视平面图：
##   - 房间按楼层填色 + 房名；门洞画线；入口锚点画标记。
##   - 简报常驻 + 详情折叠（制作人裁决：永远先给简报，详细折叠手动展开）。
##   - 入口可选（entry + ingress 备选），选定后「按此入口重开」生效。
## 本面板只做规划呈现与选择，不改默认入口/存档格式；选择经信号交 main 处理。

signal entry_chosen(entry_id: String)
signal buddy_hold_chosen(pos: Vector3)
signal close_requested

const ROOM_FILL := Color(0.16, 0.19, 0.24, 0.9)
const ROOM_FILL_ALT := Color(0.20, 0.23, 0.28, 0.9)
const ROOM_EDGE := Color(0.42, 0.46, 0.52)
const DOOR_COL := Color(0.85, 0.68, 0.3)
const ENTRY_COL := Color(0.35, 0.85, 0.55)
const ENTRY_SEL_COL := Color(1.0, 0.85, 0.3)
const LABEL_COL := Color(0.75, 0.78, 0.82)

var _def: Object = null
var _spec: Dictionary = {}
var _floors: Array = []
var _floor_idx: int = 0
var _entries: Array = []          # [{id, pos, label}]
var _selected_entry: String = ""
var _map_rect: Rect2 = Rect2(40, 90, 760, 560)
var _world_bounds: Rect2 = Rect2()
var _detail_open: bool = false
var _brief_text: String = ""
var _detail_text: String = ""
var _entry_btns: Dictionary = {}
var _map_control: Control = null
var _detail_panel: Control = null
var _detail_toggle: Button = null
var _floor_lbl: Label = null
var _buddy_hold_pos: Vector3 = Vector3.ZERO
var _buddy_hold_set: bool = false
var _buddy_room_btns: Dictionary = {}
var _buddy_lbl: Label = null
var _softwall: Dictionary = {}


## def=关卡 definition（rooms/portals/anchors/floors）；spec=mission spec（entry/ingress）；
## brief=简报常驻文本；detail=折叠详情文本；softwall=别墅软墙标注（可炸隔断，
## {at:[x,y,z],a,b}，墙体破坏丰富化 H；无软墙时传空，平面图不画）。
func setup(def: Object, spec: Dictionary, brief: String, detail: String, softwall: Dictionary = {}) -> void:
	_def = def
	_spec = spec
	_softwall = softwall
	_brief_text = brief
	_detail_text = detail
	_selected_entry = String(spec.get("entry", ""))
	_floors = []
	if def != null and "floors" in def:
		for fid in def.floors:
			_floors.append({"id": String(fid), "label": String(def.floors[fid].get("label", fid)),
				"elev": float(def.floors[fid].get("elevation", 0.0))})
	# 默认选一层（有入口锚点的那层优先）。
	_floor_idx = 0
	_entries = _collect_entries()
	_compute_world_bounds()


func _collect_entries() -> Array:
	var out: Array = []
	if _def == null:
		return out
	var ids: Array = [String(_spec.get("entry", ""))]
	for ing in _spec.get("ingress", []):
		ids.append(String(ing))
	for aid in ids:
		if aid.is_empty() or not _def.anchors.has(aid):
			continue
		var a: Dictionary = _def.anchors[aid]
		out.append({"id": aid, "pos": a.get("position", [0, 0, 0]),
			"label": String(a.get("label", a.get("purpose", aid)))})
	return out


func _compute_world_bounds() -> void:
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	if _def != null:
		for rid in _def.rooms:
			var b: Array = _def.rooms[rid].get("bounds", [])
			if b.size() == 4:
				min_x = minf(min_x, float(b[0]))
				max_x = maxf(max_x, float(b[1]))
				min_z = minf(min_z, float(b[2]))
				max_z = maxf(max_z, float(b[3]))
	for e in _entries:
		var p: Array = e.pos
		min_x = minf(min_x, float(p[0]) - 2)
		max_x = maxf(max_x, float(p[0]) + 2)
		min_z = minf(min_z, float(p[2]) - 2)
		max_z = maxf(max_z, float(p[2]) + 2)
	if min_x == INF:
		_world_bounds = Rect2(-10, -10, 20, 20)
	else:
		_world_bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 暗底
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_build_ui()
	queue_redraw()


func _build_ui() -> void:
	# 标题
	var title := Label.new()
	title.text = "行动计划 · 平面图"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	title.position = Vector2(40, 24)
	add_child(title)
	# 楼层切换
	var floor_prev := _mk_button("◀ 楼层", Vector2(40, 60), func() -> void: _step_floor(-1))
	var floor_next := _mk_button("楼层 ▶", Vector2(150, 60), func() -> void: _step_floor(1))
	_floor_lbl = Label.new()
	_floor_lbl.position = Vector2(270, 64)
	_floor_lbl.add_theme_font_size_override("font_size", 18)
	_floor_lbl.add_theme_color_override("font_color", LABEL_COL)
	add_child(_floor_lbl)
	_update_floor_label()
	# 平面图绘制区
	_map_control = Control.new()
	_map_control.position = _map_rect.position
	_map_control.size = _map_rect.size
	_map_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_control.draw.connect(_draw_map)
	add_child(_map_control)
	# 右侧：简报常驻 + 折叠详情 + 入口选择
	_build_side_panel()
	# 底部按钮：统一应用入口 + 搭档站位，重开本局生效。
	_mk_button("按此计划重开", Vector2(40, 680), func() -> void:
		if _buddy_hold_set:
			buddy_hold_chosen.emit(_buddy_hold_pos)
		if not _selected_entry.is_empty():
			entry_chosen.emit(_selected_entry))
	_mk_button("关 闭", Vector2(220, 680), func() -> void: close_requested.emit())


func _build_side_panel() -> void:
	var sx := 840.0
	# 简报常驻
	var brief_lbl := Label.new()
	brief_lbl.text = "简报"
	brief_lbl.add_theme_font_size_override("font_size", 20)
	brief_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	brief_lbl.position = Vector2(sx, 90)
	add_child(brief_lbl)
	var brief := RichTextLabel.new()
	brief.bbcode_enabled = true
	brief.fit_content = true
	brief.scroll_active = false
	brief.position = Vector2(sx, 120)
	brief.size = Vector2(400, 80)
	brief.add_theme_color_override("default_color", LABEL_COL)
	brief.text = _brief_text
	add_child(brief)
	# 折叠详情
	_detail_toggle = _mk_button("详情 ▸" if not _detail_open else "详情 ▾", Vector2(sx, 210), func() -> void:
		_detail_open = not _detail_open
		_detail_panel.visible = _detail_open
		_detail_toggle.text = "详情 ▸" if not _detail_open else "详情 ▾")
	_detail_panel = Control.new()
	_detail_panel.position = Vector2(sx, 250)
	_detail_panel.size = Vector2(400, 160)
	_detail_panel.visible = _detail_open
	var detail := RichTextLabel.new()
	detail.bbcode_enabled = true
	detail.fit_content = true
	detail.scroll_active = true
	detail.size = Vector2(400, 160)
	detail.add_theme_color_override("default_color", Color(0.6, 0.63, 0.68))
	detail.text = _detail_text
	_detail_panel.add_child(detail)
	add_child(_detail_panel)
	# 入口选择
	var entry_lbl := Label.new()
	entry_lbl.text = "入口方案"
	entry_lbl.add_theme_font_size_override("font_size", 20)
	entry_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	entry_lbl.position = Vector2(sx, 430)
	add_child(entry_lbl)
	var ey := 465.0
	for e in _entries:
		var eid: String = e.id
		var btn := _mk_button(_entry_label(e), Vector2(sx, ey), func() -> void: _select_entry(eid))
		_entry_btns[eid] = btn
		ey += 44.0
	_refresh_entry_buttons()
	# P3 搭档站位：选当前楼层一个房间作搭档占区点（规划预置）。
	var buddy_lbl := Label.new()
	buddy_lbl.text = "搭档站位（选房间）"
	buddy_lbl.add_theme_font_size_override("font_size", 18)
	buddy_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	buddy_lbl.position = Vector2(sx + 220, 430)
	add_child(buddy_lbl)
	_buddy_lbl = Label.new()
	_buddy_lbl.position = Vector2(sx + 220, 458)
	_buddy_lbl.add_theme_font_size_override("font_size", 14)
	_buddy_lbl.add_theme_color_override("font_color", ENTRY_COL)
	_buddy_lbl.text = "未指定（默认跟随）"
	add_child(_buddy_lbl)
	var by := 485.0
	var count := 0
	if _def != null:
		var cur_floor: String = String(_floors[_floor_idx].id) if not _floors.is_empty() else ""
		for rid in _def.rooms:
			var r: Dictionary = _def.rooms[rid]
			if String(r.get("floor", "")) != cur_floor:
				continue
			if count >= 5:
				break
			var room_id: String = String(rid)
			var btn := _mk_button(String(r.get("label", rid)).substr(0, 12), Vector2(sx + 220, by), func() -> void: _select_buddy_room(room_id))
			btn.size = Vector2(180, 32)
			_buddy_room_btns[room_id] = btn
			by += 36.0
			count += 1


func _select_buddy_room(rid: String) -> void:
	if _def == null or not _def.rooms.has(rid):
		return
	var b: Array = _def.rooms[rid].get("bounds", [])
	if b.size() != 4:
		return
	var fe := 0.0
	var floor_id: String = String(_def.rooms[rid].get("floor", ""))
	if _def.floors.has(floor_id):
		fe = float(_def.floors[floor_id].get("elevation", 0.0))
	_buddy_hold_pos = Vector3((float(b[0]) + float(b[1])) * 0.5, fe, (float(b[2]) + float(b[3])) * 0.5)
	_buddy_hold_set = true
	_buddy_lbl.text = "占区：" + String(_def.rooms[rid].get("label", rid))
	_map_control.queue_redraw()


func _entry_label(e: Dictionary) -> String:
	var mark := "● " if e.id == _selected_entry else "○ "
	return mark + String(e.label).substr(0, 22)


func _select_entry(eid: String) -> void:
	_selected_entry = eid
	_refresh_entry_buttons()
	_map_control.queue_redraw()


func _refresh_entry_buttons() -> void:
	for eid in _entry_btns:
		var btn: Button = _entry_btns[eid]
		var e := {}
		for it in _entries:
			if it.id == eid:
				e = it
		btn.text = _entry_label(e)
		btn.modulate = ENTRY_SEL_COL if eid == _selected_entry else Color.WHITE


func _step_floor(d: int) -> void:
	if _floors.is_empty():
		return
	_floor_idx = posmod(_floor_idx + d, _floors.size())
	_update_floor_label()
	_map_control.queue_redraw()


func _update_floor_label() -> void:
	if _floor_lbl == null:
		return
	if _floors.is_empty():
		_floor_lbl.text = "（无楼层数据）"
	else:
		_floor_lbl.text = String(_floors[_floor_idx].label)


func _mk_button(text: String, pos: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = Vector2(160, 36)
	b.pressed.connect(cb)
	add_child(b)
	return b


## 世界坐标 → 平面图屏幕坐标（保持纵横比，居中）。
func _world_to_map(x: float, z: float) -> Vector2:
	var wb := _world_bounds
	var scale := minf(_map_rect.size.x / wb.size.x, _map_rect.size.y / wb.size.y)
	var ox := _map_rect.position.x + (_map_rect.size.x - wb.size.x * scale) * 0.5
	var oy := _map_rect.position.y + (_map_rect.size.y - wb.size.y * scale) * 0.5
	return Vector2(ox + (x - wb.position.x) * scale, oy + (z - wb.position.y) * scale)


## 按标高取所在楼层 id（取 elevation ≤ y+0.5 的最高层）。软墙标注判定楼层用。
func _floor_id_at_y(y: float) -> String:
	var best := ""
	var best_e := -1.0e9
	for f in _floors:
		var e := float(f.get("elev", 0.0))
		if e <= y + 0.5 and e > best_e:
			best_e = e
			best = String(f.get("id", ""))
	return best


func _draw_map() -> void:
	if _def == null or _map_control == null:
		return
	var c := _map_control
	var cur_floor: String = String(_floors[_floor_idx].id) if not _floors.is_empty() else ""
	# 房间
	var idx := 0
	for rid in _def.rooms:
		var r: Dictionary = _def.rooms[rid]
		if String(r.get("floor", "")) != cur_floor:
			continue
		var b: Array = r.get("bounds", [])
		if b.size() != 4:
			continue
		var tl := _world_to_map(float(b[0]), float(b[2])) - _map_rect.position
		var br := _world_to_map(float(b[1]), float(b[3])) - _map_rect.position
		var rect := Rect2(tl, br - tl)
		c.draw_rect(rect, ROOM_FILL if idx % 2 == 0 else ROOM_FILL_ALT, true)
		c.draw_rect(rect, ROOM_EDGE, false, 1.5)
		var lbl := String(r.get("label", rid))
		c.draw_string(ThemeDB.fallback_font, rect.position + Vector2(4, 14), lbl,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, LABEL_COL)
		idx += 1
	# 门洞
	for pid in _def.portals:
		var p: Dictionary = _def.portals[pid]
		var s: Array = p.get("start", [])
		var e: Array = p.get("end", [])
		if s.size() < 3 or e.size() < 3:
			continue
		var a := _world_to_map(float(s[0]), float(s[2])) - _map_rect.position
		var b2 := _world_to_map(float(e[0]), float(e[2])) - _map_rect.position
		c.draw_line(a, b2, DOOR_COL, 3.0)
	# 入口标记
	for e in _entries:
		var p: Array = e.pos
		var mp := _world_to_map(float(p[0]), float(p[2])) - _map_rect.position
		var col := ENTRY_SEL_COL if e.id == _selected_entry else ENTRY_COL
		c.draw_circle(mp, 8.0, col)
		c.draw_string(ThemeDB.fallback_font, mp + Vector2(10, 4), String(e.id),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	# P3 搭档预置站位标记（蓝色方块）
	if _buddy_hold_set:
		var bp := _world_to_map(_buddy_hold_pos.x, _buddy_hold_pos.z) - _map_rect.position
		c.draw_rect(Rect2(bp - Vector2(7, 7), Vector2(14, 14)), Color(0.35, 0.6, 1.0), true)
		c.draw_string(ThemeDB.fallback_font, bp + Vector2(10, 4), "搭档",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.35, 0.6, 1.0))
	# 墙体破坏丰富化 H：别墅软墙（可炸石膏隔断）标注——仅当该软墙在本楼层。
	if not _softwall.is_empty():
		var sw_at: Array = _softwall.get("at", [])
		if sw_at.size() == 3:
			var sw_y := float(sw_at[1])
			var sw_floor := _floor_id_at_y(sw_y)
			if sw_floor == cur_floor:
				var sp := _world_to_map(float(sw_at[0]), float(sw_at[2])) - _map_rect.position
				# 橙色虚线感：画成一段斜纹短线 + 「可炸」标签。
				c.draw_line(sp + Vector2(-14, 0), sp + Vector2(14, 0), Color(1.0, 0.55, 0.2), 3.0)
				c.draw_line(sp + Vector2(-14, -4), sp + Vector2(14, -4), Color(1.0, 0.55, 0.2, 0.6), 1.5)
				c.draw_string(ThemeDB.fallback_font, sp + Vector2(-8, 8), "可炸隔断",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.62, 0.25))


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			close_requested.emit()
			get_viewport().set_input_as_handled()