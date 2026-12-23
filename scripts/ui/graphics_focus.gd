extends RefCounted
## The grid belongs to the graphics modal; its focus outline is also reusable
## by explicitly keyboard-enabled menu controls such as the output switch.
## Leave gameplay and the shared UI button factory untouched.

const Ui := preload("res://scripts/ui/ui_kit.gd")
static var _outline: StyleBoxFlat

static func enable(control: BaseButton) -> void:
	if control.disabled:
		control.focus_mode = Control.FOCUS_NONE
		return
	control.focus_mode = Control.FOCUS_ALL
	if _outline == null:
		_outline = StyleBoxFlat.new()
		_outline.draw_center = false
		_outline.border_color = Ui.AMBER
		_outline.set_border_width_all(2)
		_outline.set_corner_radius_all(3)
		# Focus must not change layout or cover a selected tab/check state.
		for side in [SIDE_TOP, SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
			_outline.set_content_margin(side, 0.0)
	control.add_theme_stylebox_override("focus", _outline)

static func _buttons(container: Node) -> Array[BaseButton]:
	var result: Array[BaseButton] = []
	for node in container.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		enable(button)
		if not button.disabled and button.visible:
			result.append(button)
	return result

static func rebuild(presets: Control, tabs: Control, values: Control, footer: Control) -> void:
	# Retain visual reading order. An individual setting occupies one row;
	# a preset/tab/footer row may have several horizontal controls.
	var grid: Array = []
	for row in [_buttons(presets), _buttons(tabs)]:
		if not row.is_empty(): grid.append(row)
	for setting in _buttons(values):
		grid.append([setting])
	var bottom := _buttons(footer)
	if not bottom.is_empty(): grid.append(bottom)
	var all: Array[BaseButton] = []
	for row in grid: all.append_array(row)
	for i in all.size():
		var item := all[i]
		item.focus_previous = item.get_path_to(all[posmod(i - 1, all.size())])
		item.focus_next = item.get_path_to(all[(i + 1) % all.size()])
	for y in grid.size():
		var row: Array = grid[y]
		var above: Array = grid[posmod(y - 1, grid.size())]
		var below: Array = grid[(y + 1) % grid.size()]
		for x in row.size():
			var item := row[x] as BaseButton
			item.focus_neighbor_left = item.get_path_to(row[posmod(x - 1, row.size())])
			item.focus_neighbor_right = item.get_path_to(row[(x + 1) % row.size()])
			item.focus_neighbor_top = item.get_path_to(above[mini(x, above.size() - 1)])
			item.focus_neighbor_bottom = item.get_path_to(below[mini(x, below.size() - 1)])

static func is_navigation_tab(event: InputEvent) -> bool:
	return event is InputEventKey and (event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"))

static func start_from_tab(button: BaseButton) -> void:
	# Godot searches for the next Control relative to a focus owner. A menu
	# opened by the mouse may not have one, so handle *only* that first Tab.
	if button == null or button.disabled or not button.is_visible_in_tree():
		return
	var viewport := button.get_viewport()
	if viewport.gui_get_focus_owner() != null:
		return
	# Menu _input can run before the autoload's input filter. Do not claim
	# the first Tab for a covered menu (or for a different native window).
	var gate := button.get_node_or_null("/root/LoadingGate") as CanvasLayer
	if gate != null and gate.visible and gate.get_viewport() == viewport:
		return
	button.grab_focus()
	viewport.set_input_as_handled()
