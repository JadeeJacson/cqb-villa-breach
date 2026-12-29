extends Control
## One player-facing content index, from both main menu and standalone launcher.
const Registry := preload("res://scripts/lab/lab_registry.gd")
const Launcher := preload("res://scripts/lab/lab_launcher.gd")
const Keyboard:=preload("res://scripts/ui/graphics_focus.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
const META_FROM_GAME := "lab_hub_from_game"

var _from_game := false
var _category := "featured"
var _search: LineEdit
var _list: VBoxContainer
var _scroll: ScrollContainer
var _status: Label
var _count: Label
var _tabs: Dictionary = {}

func _ready() -> void:
    _from_game = bool(Engine.get_meta(META_FROM_GAME, false))
    Engine.set_meta(META_FROM_GAME, false)
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _build()
    _refresh()
    (_tabs[_category] as Button).call_deferred("grab_focus")

func _build() -> void:
    var bg := ColorRect.new()
    bg.color = Color(0.03, 0.04, 0.06)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(bg)
    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for side in ["left", "right", "top", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 28)
    add_child(margin)
    var root := VBoxContainer.new()
    root.add_theme_constant_override("separation", 10)
    margin.add_child(root)
    root.add_child(_label("内容与实验室", Ui.S_TITLE, Ui.INK))
    root.add_child(_label("实验在独立窗口打开；关闭实验窗口后回到这里。WIP 不代表正式任务或平台验收。", Ui.S_TINY, Ui.MUTED))
    var tabs := HFlowContainer.new()
    tabs.add_theme_constant_override("h_separation", 8)
    root.add_child(tabs)
    for category in Registry.CATEGORIES:
        var button := Ui.button(tabs, String(Registry.CATEGORIES[category]), Ui.S_BODY)
        Keyboard.enable(button)
        button.toggle_mode = true
        button.custom_minimum_size = Vector2(106, 36)
        button.pressed.connect(_select.bind(String(category)))
        _tabs[category] = button
    _search = LineEdit.new()
    _search.name = "内容搜索"
    _search.placeholder_text = "搜索当前分类；推荐页可搜索全部非历史内容（如 AR、北仓、换弹）"
    _search.custom_minimum_size.y = 38
    Ui.ink(_search, Ui.S_BODY, Ui.INK)
    _search.text_changed.connect(func(_text: String) -> void: _refresh())
    root.add_child(_search)
    _count = _label("", Ui.S_TINY, Ui.GOLD)
    root.add_child(_count)
    _scroll = ScrollContainer.new()
    _scroll.follow_focus=true
    _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    root.add_child(_scroll)
    _list = VBoxContainer.new()
    _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _list.add_theme_constant_override("separation", 8)
    _scroll.add_child(_list)
    var foot := HBoxContainer.new()
    foot.add_theme_constant_override("separation", 16)
    root.add_child(foot)
    _status = _label("正式行动、训练、商场与已保存回放仍在主菜单。", Ui.S_TINY, Ui.MUTED)
    _status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    foot.add_child(_status)
    var back := Ui.button(foot, "返回主菜单" if _from_game else "关闭入口", Ui.S_BODY)
    Keyboard.enable(back)
    back.name = "返回按钮"
    back.custom_minimum_size = Vector2(164, 40)
    back.pressed.connect(_leave)

func _select(category: String) -> void:
    _category = category
    _refresh()

func _refresh() -> void:
    for child in _list.get_children():
        _list.remove_child(child)
        child.queue_free()
    for key in _tabs:
        (_tabs[key] as Button).set_pressed_no_signal(key == _category)
    var entries := Registry.browse(_category, _search.text)
    _count.text = "%s · %d 项" % [Registry.CATEGORIES[_category], entries.size()]
    if entries.is_empty():
        _list.add_child(_label("没有匹配内容。可清空搜索，或切换到推荐页搜索。", Ui.S_BODY, Ui.MUTED))
    for entry in entries:
        _list.add_child(_row(entry))
    _scroll.scroll_vertical = 0

func _row(entry: Dictionary) -> Control:
    var panel := PanelContainer.new()
    panel.name = String(entry["id"])
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.055, 0.07, 0.09)
    style.border_color = Color(Ui.AMBER, 0.4)
    style.border_width_left = 2
    style.content_margin_left = 14
    style.content_margin_right = 14
    style.content_margin_top = 10
    style.content_margin_bottom = 10
    panel.add_theme_stylebox_override("panel", style)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 4)
    panel.add_child(box)
    var button := Ui.button(box, String(entry["title"]), Ui.S_BODY)
    button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    button.custom_minimum_size.y = 36
    var reason := Launcher.unavailable_reason(entry)
    button.disabled = not reason.is_empty()
    Keyboard.enable(button)
    button.tooltip_text = reason if not reason.is_empty() else "在独立窗口打开；关闭该窗口即可回到入口。"
    if reason.is_empty():
        button.pressed.connect(_open.bind(entry))
    var note := "%s · %s" % [entry.get("status", "实验 / WIP"), entry["note"]]
    if not reason.is_empty():
        note += "\n不可用：" + reason
    box.add_child(_label(note, Ui.S_TINY, Ui.MUTED))
    return panel

func _label(text: String, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = text
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    Ui.ink(label, font_size, color, false, 0)
    return label

func _open(entry: Dictionary) -> void:
    var reason := Launcher.unavailable_reason(entry)
    if not reason.is_empty():
        _status.text = reason
        return
    var pid := _spawn_entry(entry)
    if pid > 0:
        _status.text = "已打开：%s。关闭实验窗口后继续浏览。" % entry["title"]
    else:
        _status.text = "启动失败，请检查工程资源与引擎；入口仍可继续使用。"
        push_error("content hub cannot start %s (pid=%d)" % [entry["scene"], pid])

# A single launch boundary. A headless integration test supplies its display
# arguments here; production always uses the untouched registry entry.
func _spawn_entry(entry:Dictionary)->int:
    return Launcher.spawn(entry)

func _leave() -> void:
    if _from_game:
        var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
        if error != OK:
            _status.text = "返回失败，请检查主场景；可关闭窗口后重新启动游戏。"
            push_error("content hub cannot return to main (error=%d)" % error)
    else:
        AudioManager.request_quit()

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
        get_viewport().set_input_as_handled()
        _leave()
