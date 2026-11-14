extends CanvasLayer
## 团队死斗 · 5v5 出击设置面板：地图 / 杀数上限 / 局时 / 三槽自由选配。
## 表驱动：地图清单来自 TdmMaps.catalog()、杀数/局时/装备槽来自 TdmSettings/WeaponData
## 的唯一真值，面板里不养第二份清单。按「开始死斗」写 TdmSettings（独立存档，
## 不碰 GameState/主游戏存档）并放行 start_requested；「返回」只关面板不落盘。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")

signal start_requested

const PANEL_X := 180.0
const PANEL_Y := 60.0
const PANEL_W := 920.0
const PANEL_H := 600.0

var _cfg: Dictionary = {}
var _map_buttons: Array[Button] = []
var _kill_buttons: Array[Button] = []
var _time_buttons: Array[Button] = []
var _gun_buttons: Array[Button] = []
var _blurb: Label
var _career_line: Label
var _content: VBoxContainer


func _ready() -> void:
    layer = 52
    visible = false
    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(root)
    var panel := PanelContainer.new()
    panel.position = Vector2(PANEL_X, PANEL_Y)
    panel.size = Vector2(PANEL_W, PANEL_H)
    panel.add_theme_stylebox_override("panel", Ui.panel_style(Color("121c26"), Ui.PANEL_EDGE, 2, 24))
    root.add_child(panel)
    _content = VBoxContainer.new()
    _content.add_theme_constant_override("separation", 14)
    panel.add_child(_content)
    var title := Ui.label(_content, "团队死斗 · 5v5 · 出击设置", Ui.S_LEAD, Ui.INK,
        Vector2.ZERO, Vector2(PANEL_W, 36), HORIZONTAL_ALIGNMENT_CENTER, true)
    title.name = "L:死斗设置"
    Ui.label(_content, "独立模式 · 本人 + 4 AI 对 5 AI · 独立生涯，不计主游戏档案",
        Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2(PANEL_W, 18), HORIZONTAL_ALIGNMENT_CENTER)
    _build_map_row()
    _build_choice_row("杀数上限", TdmSettings.KILL_LIMITS, func(v: int) -> String: return "%d 杀" % v,
        func(v: int) -> void: _cfg.kill_limit = v, _kill_buttons)
    _build_choice_row("局时", TdmSettings.TIME_LIMITS, func(v: int) -> String: return "%d 分钟" % (v / 60),
        func(v: int) -> void: _cfg.time_limit = v, _time_buttons)
    _build_loadout_rows()
    _career_line = Ui.label(_content, "", Ui.S_TINY, Ui.GOLD, Vector2.ZERO, Vector2(PANEL_W, 18))
    _career_line.name = "L:死斗生涯"
    var buttons := HBoxContainer.new()
    buttons.add_theme_constant_override("separation", 24)
    _content.add_child(buttons)
    var spacer := Control.new()
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    buttons.add_child(spacer)
    var back := Ui.button(buttons, "返 回", Ui.S_BODY)
    back.custom_minimum_size = Vector2(180, 46)
    back.pressed.connect(close_panel)
    var start := Ui.button(buttons, "开 始 死 斗", Ui.S_LEAD)
    start.custom_minimum_size = Vector2(220, 46)
    start.pressed.connect(_on_start)


func open_panel() -> void:
    _cfg = TdmSettings.read()
    _sync()
    visible = true


func close_panel() -> void:
    visible = false


func _on_start() -> void:
    TdmSettings.write(_cfg)
    visible = false
    start_requested.emit()


func _build_map_row() -> void:
    _row_label("竞技场")
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 16)
    _content.add_child(row)
    for entry: Dictionary in TdmMaps.catalog():
        var b := Ui.button(row, String(entry.name), Ui.S_BODY)
        b.custom_minimum_size = Vector2(180, 44)
        var map_id := String(entry.id)
        b.pressed.connect(func() -> void:
            _cfg.map = map_id
            _sync())
        _map_buttons.append(b)
    _blurb = Ui.label(_content, "", Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2(PANEL_W, 34))
    _blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## 通用二选/三选一行：名字靠左、按钮排右（与画质面板同尺）。
func _build_choice_row(label_text: String, values: Array, fmt: Callable,
        setter: Callable, sink: Array[Button]) -> void:
    _row_label(label_text)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 16)
    _content.add_child(row)
    for v: Variant in values:
        var b := Ui.button(row, String(fmt.call(v)), Ui.S_BODY)
        b.custom_minimum_size = Vector2(140, 40)
        var value := int(v)
        b.pressed.connect(func() -> void:
            setter.call(value)
            _sync())
        sink.append(b)


func _build_loadout_rows() -> void:
    _row_label("装备（三槽自由选配 · 每槽循环切换）")
    var names := ["主武器", "破门", "副武器"]
    for slot in WeaponData.SLOT_COUNT:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 16)
        _content.add_child(row)
        var tag := Ui.label(row, names[slot], Ui.S_BODY, Ui.INK, Vector2.ZERO, Vector2(120, 40))
        tag.name = "L:装备槽" + str(slot)
        var b := Ui.button(row, "", Ui.S_BODY)
        b.custom_minimum_size = Vector2(300, 40)
        b.pressed.connect(func() -> void: _cycle_gun(slot))
        _gun_buttons.append(b)


func _cycle_gun(slot: int) -> void:
    var ids := WeaponData.ids_for_slot(slot)
    if ids.is_empty():
        return
    var current := String(_cfg.loadout[slot])
    var index := ids.find(current)
    _cfg.loadout[slot] = ids[(index + 1) % ids.size()]
    _sync()


func _row_label(text: String) -> void:
    var l := Ui.label(_content, text, Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2(PANEL_W, 18))
    l.name = "L:" + text.left(8)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sync() -> void:
    for i in _map_buttons.size():
        var entry: Dictionary = TdmMaps.catalog()[i]
        _map_buttons[i].disabled = String(entry.id) == String(_cfg.map)
        if String(entry.id) == String(_cfg.map):
            _blurb.text = String(entry.blurb)
    for i in _kill_buttons.size():
        _kill_buttons[i].disabled = int(TdmSettings.KILL_LIMITS[i]) == int(_cfg.kill_limit)
    for i in _time_buttons.size():
        _time_buttons[i].disabled = int(TdmSettings.TIME_LIMITS[i]) == int(_cfg.time_limit)
    for slot in _gun_buttons.size():
        _gun_buttons[slot].text = _gun_label(String(_cfg.loadout[slot]))
    _career_line.text = TdmCareer.summary_line(TdmCareer.read())


func _gun_label(id: String) -> String:
    return "%s（%s）" % [WeaponData.make(id).display_name, id]
