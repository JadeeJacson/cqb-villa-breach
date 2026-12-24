extends CanvasLayer
## 画质与性能面板：主菜单与暂停菜单共用同一份实现。
##
## 表驱动：设置项、选项文案、说明文字**全部**来自 graphics_settings.gd 的 SCHEMA ——
## 面板里没有第二份清单。加一项设置只需要改那张表，UI 自动多一行，不会两处口径。
##
## 版面规矩（沿用 ui_kit 的那把尺）：
##   * PanelContainer 只装一个 VBox；装饰层另算（不进 audit）。
##   * 字号与颜色只从 ui_kit 取；居中标题走 Ui.label_c（中心写进 meta，audit 才量得到）。
##   * 每个设置一行：名字靠左、控件靠右，控件那一列宽度固定 —— 名字长了不会把控件挤歪。
##   * 分六页（按分组），一页最多九行，不用滚动条：滚动容器会裁字，审计的口径要另算。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const Motion := preload("res://scripts/ui/ui_motion.gd")
const Keyboard := preload("res://scripts/ui/graphics_focus.gd")
const Gfx := preload("res://scripts/core/graphics_settings.gd")

const PANEL_X := 70.0
const PANEL_Y := 24.0
const PANEL_W := 1140.0
const PANEL_H := 672.0
const CX := 640.0
const CTRL_W := 240.0
const KEYBOARD_HINT := "Tab / Shift+Tab 切换，回车选择，Ctrl+PgUp / PgDn 切页，Esc 关闭。"

var _content: VBoxContainer
var _root: Control
var _preset_row: HBoxContainer
var _tab_row: HBoxContainer
var _footer: HBoxContainer
var _return_focus: Control
var _rows: VBoxContainer
var _hint: Label
var _status: Label
var _walk_bob: Button
var _menu_background: Button
var _preset_buttons: Array[Button] = []
var _tab_buttons: Array[Button] = []
var _custom_guard: ConfirmationDialog
var _guard_origin: Button
var _guard_target := ""
var _active_group := "display"


func _ready() -> void:
	layer = 50
	visible = false

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_root = root

	# 整屏压暗并吃掉点击：面板开着时，下面的菜单按钮不许还能点。
	var dim := ColorRect.new()
	dim.color = Color(Ui.SCRIM, 0.93)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "画质与性能面板"
	panel.add_theme_stylebox_override("panel",
		Ui.panel_style(Color(Ui.PANEL_BG, 1.0), Ui.PANEL_EDGE, 3, 26.0))
	panel.position = Vector2(PANEL_X, PANEL_Y)
	panel.size = Vector2(PANEL_W, PANEL_H)
	root.add_child(panel)
	# 档案卡抬头（2022-10-22）撤了：面板第一行本来就是「画 质 与 性 能」，
	# 外沿再画一层 GRAPHICS 等于同一件事说两遍。

	_content = VBoxContainer.new()
	_content.name = "画质与性能/内容"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override("separation", 6)
	panel.add_child(_content)

	_build_title()
	_build_presets()
	_build_tabs()
	_build_hint()
	_build_rows()
	_build_footer()
	GameState.ui_motion_changed.connect(_sync_motion)
	GameState.steady_fixture_lights_changed.connect(_sync_steady_lights)


func _build_title() -> void:
	var t := Ui.label_c(_content, "画 质 与 性 能", Ui.S_TITLE, Ui.INK, CX, 34.0, 1088.0, 36.0, true)
	t.name = "L:画质与性能标题"
	var sub := Ui.label(_content, "预设一键切换；每一项也能单独调。改动立刻生效并存档。",
		Ui.S_TINY, Ui.MUTED, Vector2(0.0, 72.0), Vector2(1088.0, 20.0))
	sub.name = "L:画质与性能说明"


func _build_presets() -> void:
	_preset_row = HBoxContainer.new()
	_preset_row.name = "预设行"
	_preset_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_preset_row.add_theme_constant_override("separation", 8)
	_preset_row.custom_minimum_size = Vector2(0.0, 44.0)
	_content.add_child(_preset_row)
	for p in Gfx.PRESETS:
		var id := String(p["id"])
		var b := Ui.button(_preset_row, String(p["name"]), Ui.S_BODY)
		b.name = "B:预设-" + id
		b.custom_minimum_size = Vector2(150.0, 40.0)
		b.pressed.connect(func() -> void: _request_preset(id, b))
		_preset_buttons.append(b)
	# 「自定义」不是一档预设，是玩家自己调出来的状态：它只显示，不负责套值。
	var custom_btn := Ui.button(_preset_row, "自定义", Ui.S_BODY)
	custom_btn.name = "B:预设-custom"
	custom_btn.custom_minimum_size = Vector2(150.0, 40.0)
	custom_btn.disabled = true
	_preset_buttons.append(custom_btn)


func _build_tabs() -> void:
	_tab_row = HBoxContainer.new()
	_tab_row.name = "分组行"
	_tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_row.add_theme_constant_override("separation", 4)
	_tab_row.custom_minimum_size = Vector2(0.0, 40.0)
	_content.add_child(_tab_row)
	for g in Gfx.GROUPS:
		var gid := String(g["id"])
		var b := Ui.button(_tab_row, String(g["name"]), Ui.S_BODY)
		b.name = "B:分组-" + gid
		b.custom_minimum_size = Vector2(170.0, 36.0)
		# Use a persistent underline as well as colour, independent of focus.
		b.toggle_mode = true
		var mark := ColorRect.new()
		mark.name = "CurrentGroupMark"
		mark.color = Ui.AMBER
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.focus_mode = Control.FOCUS_NONE
		b.add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		mark.offset_left = -15
		mark.offset_right = 15
		mark.offset_top = -6
		mark.offset_bottom = -3
		b.pressed.connect(func() -> void: _pick_group(gid))
		_tab_buttons.append(b)


func _build_hint() -> void:
	_hint = Ui.label(_content, KEYBOARD_HINT,
		Ui.S_TINY, Ui.MUTED, Vector2(0.0, 0.0), Vector2(1088.0, 20.0))
	_hint.name = "L:设置说明"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_rows() -> void:
	_rows = VBoxContainer.new()
	_rows.name = "设置行组"
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.custom_minimum_size = Vector2(0.0, 360.0)
	_rows.add_theme_constant_override("separation", 4)
	_content.add_child(_rows)


func _build_footer() -> void:
	var foot := HBoxContainer.new()
	_footer = foot
	foot.name = "底栏"
	foot.add_theme_constant_override("separation", 8)
	foot.custom_minimum_size = Vector2(0.0, 40.0)
	_content.add_child(foot)

	_status = Ui.label(foot, "", Ui.S_TINY, Ui.INK, Vector2.ZERO, Vector2(0.0, 24.0))
	_status.name = "L:当前档"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# Personal comfort control, separate from quality presets and their reset button.
	_walk_bob = Ui.button(foot, "", Ui.S_BODY)
	_walk_bob.name = "WalkCameraBob"
	_walk_bob.focus_mode = Control.FOCUS_ALL
	_walk_bob.custom_minimum_size = Vector2(245.0, 36.0)
	_walk_bob.tooltip_text = "调整行走时镜头上下起伏的幅度。不会改变蹲下时的视点高度，也不随画质预设重置。"
	_walk_bob.pressed.connect(func() -> void:
		GameState.cycle_walk_camera_bob()
		_refresh_walk_bob())
	_refresh_walk_bob()
	_menu_background = Ui.button(foot, "", Ui.S_BODY)
	_menu_background.name = "MenuBackgroundMotion"
	_menu_background.focus_mode = Control.FOCUS_ALL
	_menu_background.custom_minimum_size = Vector2(210.0, 36.0)
	_menu_background.tooltip_text = "保留当前主菜单场景，停止慢推镜头和压黑转场。不影响游戏内画面。"
	_menu_background.pressed.connect(func() -> void:
		GameState.toggle_menu_background_motion()
		_refresh_menu_background())
	_refresh_menu_background()

	var reset := Ui.button(foot, "恢复默认", Ui.S_BODY)
	reset.tooltip_text = "只恢复画质预设；保留行走、菜单镜头与减少界面动效偏好。"
	reset.name = "B:恢复默认"
	reset.custom_minimum_size = Vector2(130.0, 36.0)
	reset.pressed.connect(func() -> void: _request_preset("", reset))
	var close := Ui.button(foot, "关 闭", Ui.S_BODY)
	close.name = "B:关闭设置"
	close.custom_minimum_size = Vector2(130.0, 36.0)
	close.pressed.connect(func() -> void: close_panel())


# ============================================================
#  开合
# ============================================================

func open_panel() -> void:
	if not visible:
		_return_focus = get_viewport().gui_get_focus_owner()
	visible = true
	refresh()
	# Receiving focus must not activate a different graphics preset.
	for i in Gfx.PRESETS.size():
		if String(Gfx.PRESETS[i]["id"]) == Gfx.preset_id:
			_preset_buttons[i].grab_focus()
			break
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or not _root.is_ancestor_of(owner):
		for i in Gfx.GROUPS.size():
			if String(Gfx.GROUPS[i]["id"]) == _active_group:
				_tab_buttons[i].grab_focus()
				break
	# 打开时整页淡入 0.14s（只动不透明度，控件几何一格不变）。
	_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Motion.track(self, tw)


func _sync_motion(reduced: bool) -> void:
	if reduced:
		Motion.settle(self)
	if visible:
		refresh()


func _sync_steady_lights(enabled: bool) -> void:
	# Do not rebuild controls while the player is operating this row.
	var control := _rows.find_child("SteadyFixtureLights", true, false) as Button
	if control != null:
		control.text = "稳定" if enabled else "标准"


func close_panel() -> void:
	if not visible:
		return
	visible = false
	if _custom_guard != null:
		_custom_guard.hide()
		_guard_origin = null
		_guard_target = ""
	if is_instance_valid(_return_focus) and _return_focus.is_inside_tree() and _return_focus.is_visible_in_tree() and _return_focus.focus_mode != Control.FOCUS_NONE:
		_return_focus.grab_focus()
	_return_focus = null


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


## 从设置层把当前真值读回面板。预设改了、手动改了一项、外部改了设置，都走这里。
func _refresh_walk_bob() -> void:
	_walk_bob.text = "行走镜头晃动：" + String(GameState.WALK_BOB_NAMES[GameState.walk_camera_bob])


func _refresh_menu_background() -> void:
	_menu_background.text = "菜单背景：" + ("动态" if GameState.menu_motion_enabled() else "静止")
	_menu_background.disabled = GameState.ui_reduced_motion
	_menu_background.tooltip_text = "减少界面动效已暂停背景镜头；关闭后恢复你原有的动态/静止偏好。" if GameState.ui_reduced_motion else "保留当前主菜单场景，停止慢推镜头和压黑转场。不影响游戏内画面。"


func refresh() -> void:
	var owner := get_viewport().gui_get_focus_owner()
	var keep: StringName = owner.name if owner != null and _rows.is_ancestor_of(owner) else &""
	_refresh_walk_bob()
	_refresh_menu_background()
	for i in Gfx.GROUPS.size():
		_paint_tab_button(_tab_buttons[i], String(Gfx.GROUPS[i]["id"]) == _active_group)
	_rebuild_rows()
	_refresh_status()
	Keyboard.rebuild(_preset_row, _tab_row, _rows, _footer)
	for control in _content.find_children("*", "BaseButton", true, false):
		var button := control as BaseButton
		var callback := _focus_hint.bind(button)
		if not button.disabled and not button.focus_entered.is_connected(callback):
			button.focus_entered.connect(callback)
	if visible and keep != &"":
		var replacement := _rows.find_child(String(keep), true, false) as Control
		if replacement != null:
			replacement.grab_focus()
		else:
			for i in Gfx.GROUPS.size():
				if String(Gfx.GROUPS[i]["id"]) == _active_group:
					_tab_buttons[i].grab_focus()
					break


func _paint_preset_button(b: Button, active: bool) -> void:
	if b == null:
		return
	b.add_theme_color_override("font_color", Ui.AMBER if active else Color(0.88, 0.90, 0.92))
	b.add_theme_color_override("font_hover_color", Ui.AMBER if active else Color(1.0, 0.90, 0.55))
	# 自定义只读标记使用 disabled 状态的字体颜色，不会读取 font_color。
	if b.disabled:
		if active:
			b.add_theme_color_override("font_disabled_color", Ui.AMBER)
		else:
			b.remove_theme_color_override("font_disabled_color")


func _paint_tab_button(b: Button, active: bool) -> void:
	if b == null:
		return
	b.set_pressed_no_signal(active)
	b.get_node("CurrentGroupMark").visible = active
	b.add_theme_color_override("font_color", Ui.AMBER if active else Color(0.72, 0.76, 0.82))


# A named preset can be selected again; unsaved combinations cannot.
# Leave one-click switching between named presets intact.
func _request_preset(id: String, origin: Button) -> void:
	if Gfx.preset_id != "custom":
		_pick_preset(id)
		return
	if _custom_guard == null:
		_custom_guard = ConfirmationDialog.new()
		_custom_guard.name = "ConfirmReplaceCustom"
		_custom_guard.title = "替换自定义画质"
		_custom_guard.exclusive = true
		_custom_guard.transient = true
		_custom_guard.cancel_button_text = "保留自定义"
		_custom_guard.ok_button_text = "确认替换"
		_root.add_child(_custom_guard)
		Ui.ink(_custom_guard.get_label(), Ui.S_BODY, Ui.INK)
		for b: Button in [_custom_guard.get_cancel_button(), _custom_guard.get_ok_button()]:
			Ui.ink(b, Ui.S_BODY, Ui.INK)
			Keyboard.enable(b)
		_custom_guard.confirmed.connect(_finish_preset_request.bind(true))
		_custom_guard.canceled.connect(_finish_preset_request.bind(false))
	_guard_origin = origin
	_guard_target = id
	var target := "默认画质" if id.is_empty() else "预设「%s」" % Gfx.preset_name(id)
	_custom_guard.dialog_text = "切换到%s将替换当前自定义画质。\n不会更改个人舒适度选项。" % target
	_custom_guard.popup_centered()
	_custom_guard.get_cancel_button().grab_focus()

func _finish_preset_request(accepted: bool) -> void:
	var origin := _guard_origin
	var target := _guard_target
	_guard_origin = null
	_guard_target = ""
	if not visible or not is_instance_valid(origin):
		return
	if accepted:
		_pick_preset(target)
	origin.grab_focus.call_deferred()

func _pick_preset(id: String) -> void:
	if id.is_empty():
		Gfx.reset_to_defaults()
	else:
		Gfx.apply_preset(id)
	refresh()


func _pick_group(gid: String) -> void:
	_active_group = gid
	refresh()


# ============================================================
#  行
# ============================================================

func _rebuild_rows() -> void:
	for c in _rows.get_children():
		# 先摘出树再排队释放：只 queue_free 的话，这一帧里旧行还在树上，
		# 审计会把新旧两套行当成互相压叠。
		_rows.remove_child(c)
		c.queue_free()
	for entry in Gfx.group_entries(_active_group):
		var row := HBoxContainer.new()
		row.name = "行-" + String(entry["key"])
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.custom_minimum_size = Vector2(0.0, 32.0)
		row.add_theme_constant_override("separation", 12)
		_rows.add_child(row)

		var name_l := Label.new()
		name_l.name = "L:" + String(entry["name"])
		name_l.text = String(entry["name"])
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.ink(name_l, Ui.S_BODY, Ui.INK)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.custom_minimum_size = Vector2(320.0, 26.0)
		name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_l)

		var key := String(entry["key"])
		var kind := String(entry.get("type", "enum"))
		var hint := String(entry.get("hint", ""))
		if kind == "bool":
			var cb := CheckButton.new()
			cb.name = "C:" + key
			cb.button_pressed = bool(Gfx.value_of(key, false))
			cb.text = "开" if cb.button_pressed else "关"
			cb.custom_minimum_size = Vector2(CTRL_W, 28.0)
			cb.tooltip_text = hint
			_describe_row(cb, name_l.text, hint)
			cb.toggled.connect(func(on: bool) -> void:
				Gfx.set_value(key, on)
				cb.text = "开" if on else "关"
				_refresh_status()
			)
			cb.mouse_entered.connect(func() -> void: _show_hint(hint))
			row.add_child(cb)
		else:
			var ob := OptionButton.new()
			ob.name = "C:" + key
			var options: Array = entry.get("options", [])
			for i in options.size():
				ob.add_item(String(options[i]), i)
			ob.selected = clampi(int(Gfx.value_of(key, 0)), 0, maxi(0, options.size() - 1))
			ob.custom_minimum_size = Vector2(CTRL_W, 28.0)
			ob.tooltip_text = hint
			_describe_row(ob, name_l.text, hint)
			ob.item_selected.connect(func(idx: int) -> void:
				Gfx.set_value(key, idx)
				_refresh_status()
			)
			ob.mouse_entered.connect(func() -> void: _show_hint(hint))
			row.add_child(ob)
	if _active_group == "display":
		_add_comfort_row("ui_reduced_motion", "减少界面动效", "UiReducedMotion",
			"减少" if GameState.ui_reduced_motion else "标准",
			"暂停菜单镜头、提示切换与加载装饰动画；界面立即呈现。不改变游戏内视点或画质。",
			GameState.toggle_ui_motion)
		_add_comfort_row("steady_fixture_lights", "室内装饰灯闪烁", "SteadyFixtureLights",
			"稳定" if GameState.steady_fixture_lights else "标准",
			"稳定台灯、荧光灯和故障灯的装饰闪烁，保留电源开关；其他灯光与画面效果不变。",
			GameState.toggle_steady_fixture_lights)


## Personal comfort does not belong to the graphics preset schema. Keep its
## control in the display section and in the existing keyboard focus grid.
func _add_comfort_row(id: String, caption: String, control_id: String, value: String, hint: String, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.name = "行-" + id
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0.0, 32.0)
	row.add_theme_constant_override("separation", 12)
	_rows.add_child(row)
	var label := Label.new()
	label.name = "L:" + caption
	label.text = caption + "（辅助选项）"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.ink(label, Ui.S_BODY, Ui.INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size = Vector2(320.0, 26.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var control := Ui.button(row, value, Ui.S_BODY)
	control.name = control_id
	control.custom_minimum_size = Vector2(CTRL_W, 28.0)
	control.tooltip_text = hint
	_describe_row(control, caption, hint)
	control.pressed.connect(action)
	control.mouse_entered.connect(func() -> void: _show_hint(control.tooltip_text))


## Godot Button appends its visible (translated) text to an explicit
## accessibility name. Keep only the stable label here: when the choice
## changes it is neither repeated nor stranded in an obsolete announcement.
func _describe_row(control: Button, caption: String, hint: String) -> void:
	control.accessibility_name = caption
	control.accessibility_description = hint


func _focus_hint(button: BaseButton) -> void:
	_show_hint(button.tooltip_text if not button.tooltip_text.is_empty() else KEYBOARD_HINT)


func _show_hint(text: String) -> void:
	if _hint != null:
		_hint.text = text


func _refresh_status() -> void:
	# 只更新档位信息，别销毁当前行里正接收操作的控件。
	var current := Gfx.preset_id
	for i in Gfx.PRESETS.size():
		var p: Dictionary = Gfx.PRESETS[i]
		_paint_preset_button(_preset_buttons[i], String(p["id"]) == current)
	_paint_preset_button(_preset_buttons[_preset_buttons.size() - 1], current == "custom")
	_status.text = "当前档：" + Gfx.preset_name(current)
	if current == "high":
		_status.text += "　·　出厂默认"
	elif current != "custom":
		_status.text += "　·　预设"


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_panel()

# Focus the selected group without applying a preset or changing any setting.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if not event.ctrl_pressed or event.shift_pressed or event.alt_pressed or event.meta_pressed:
		return
	var step := 0
	match event.keycode:
		KEY_PAGEUP: step = -1
		KEY_PAGEDOWN: step = 1
		_: return
	for i in Gfx.GROUPS.size():
		if Gfx.GROUPS[i].id == _active_group:
			var next_index := posmod(i + step, Gfx.GROUPS.size())
			_pick_group(str(Gfx.GROUPS[next_index].id))
			_tab_buttons[next_index].grab_focus()
			get_viewport().set_input_as_handled()
			return
