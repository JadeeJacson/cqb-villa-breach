extends CanvasLayer
## 团队死斗 · 5v5 出击设置面板（自定义房）：玩法/竞技场/杀数/局时/重生延迟/
## AI 强度/武器限制/三槽装备。表驱动：键集与选项全部来自 TdmSettings/ModeRules/
## TdmMaps/WeaponData 的唯一真值，面板里不养第二份清单。
## 版面：双列（左=对局，右=强度与装备）——单列 13 行会顶出面板底边（实测溢出），
## 双列各自 ~390px 装得下，不用滚动容器（滚动裁字的审计口径要另算，不碰）。
## 按「开始死斗」写 TdmSettings（独立存档，不碰 GameState/主游戏存档）并放行
## start_requested；「返回」只关面板不落盘。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")
const ModeRules = preload("res://scripts/tdm/mode_rules.gd")

signal start_requested

const PANEL_X := 120.0
const PANEL_Y := 40.0
const PANEL_W := 1040.0
const PANEL_H := 648.0
const COL_W := 496.0

var _cfg: Dictionary = {}
var _map_buttons: Array[Button] = []
var _kill_buttons: Array[Button] = []
var _time_buttons: Array[Button] = []
var _gun_buttons: Array[Button] = []
var _mode_buttons: Array[Button] = []
var _respawn_buttons: Array[Button] = []
var _ai_buttons: Array[Button] = []
var _lock_buttons: Array[Button] = []
var _blurb: Label
var _career_line: Label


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
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 12)
    panel.add_child(content)
    Ui.label(content, "团队死斗 · 5v5 · 出击设置", Ui.S_LEAD, Ui.INK,
        Vector2.ZERO, Vector2(PANEL_W, 32), HORIZONTAL_ALIGNMENT_CENTER, true).name = "L:死斗设置"
    Ui.label(content, "独立模式 · 本人 + 4 AI 对 5 AI · 独立生涯，不计主游戏档案",
        Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2(PANEL_W, 16), HORIZONTAL_ALIGNMENT_CENTER)

    var cols := HBoxContainer.new()
    cols.add_theme_constant_override("separation", 28)
    content.add_child(cols)
    var left := VBoxContainer.new()
    left.add_theme_constant_override("separation", 8)
    left.custom_minimum_size = Vector2(COL_W, 0)
    cols.add_child(left)
    var right := VBoxContainer.new()
    right.add_theme_constant_override("separation", 8)
    right.custom_minimum_size = Vector2(COL_W, 0)
    cols.add_child(right)

    # ── 左列：对局（竞技场 → 玩法 → 杀数 → 局时 → 重生）──
    _row_label(left, "竞技场")
    var map_row := HBoxContainer.new()
    map_row.add_theme_constant_override("separation", 12)
    left.add_child(map_row)
    for entry: Dictionary in TdmMaps.catalog():
        var b := Ui.button(map_row, String(entry.name), Ui.S_BODY)
        b.custom_minimum_size = Vector2(152, 40)
        var map_id := String(entry.id)
        b.pressed.connect(func() -> void:
            _cfg.map = map_id
            _sync())
        _map_buttons.append(b)
    _blurb = Ui.label(left, "", Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2(COL_W, 32))
    _blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _option_row(left, "玩法", TdmSettings.MODES,
        func(v: Variant) -> String: return String(ModeRules.display_name(String(v))),
        func(v: Variant) -> void: _cfg.mode = String(v), _mode_buttons, 116.0, 36.0)
    _option_row(left, "杀数上限", TdmSettings.KILL_LIMITS,
        func(v: Variant) -> String: return "%d 杀" % int(v),
        func(v: Variant) -> void: _cfg.kill_limit = int(v), _kill_buttons, 116.0, 36.0)
    _option_row(left, "局时", TdmSettings.TIME_LIMITS,
        func(v: Variant) -> String: return "%d 分钟" % (int(v) / 60),
        func(v: Variant) -> void: _cfg.time_limit = int(v), _time_buttons, 116.0, 36.0)
    _option_row(left, "重生延迟", TdmSettings.RESPAWN_CHOICES,
        func(v: Variant) -> String: return "%d 秒" % int(v),
        func(v: Variant) -> void: _cfg.respawn_delay = int(v), _respawn_buttons, 116.0, 36.0)

    # ── 右列：强度与装备（AI → 武器限制 → 三槽 → 生涯）──
    _option_row(right, "AI 强度", TdmSettings.AI_LEVELS,
        func(v: Variant) -> String: return {"rookie": "新兵", "veteran": "老兵", "elite": "精英"}.get(String(v), ""),
        func(v: Variant) -> void: _cfg.ai_level = String(v), _ai_buttons, 152.0, 36.0)
    _option_row(right, "武器限制", TdmSettings.LOCKS,
        func(v: Variant) -> String: return {"all": "不限", "ar": "仅步枪", "shotgun": "仅霰弹",
            "pistol": "仅手枪", "smg": "仅冲锋"}.get(String(v), ""),
        func(v: Variant) -> void: _cfg.weapon_lock = String(v), _lock_buttons, 92.0, 36.0, Ui.S_TINY)
    _row_label(right, "装备（三槽循环切换 · 全枪械可选）")
    var names := ["主武器", "破门", "副武器"]
    for slot in WeaponData.SLOT_COUNT:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        right.add_child(row)
        var tag := Ui.label(row, names[slot], Ui.S_BODY, Ui.INK, Vector2.ZERO, Vector2(96, 36))
        tag.name = "L:装备槽" + str(slot)
        var b := Ui.button(row, "", Ui.S_BODY)
        b.custom_minimum_size = Vector2(384, 36)
        b.pressed.connect(func() -> void: _cycle_gun(slot))
        _gun_buttons.append(b)
    _career_line = Ui.label(right, "", Ui.S_TINY, Ui.GOLD, Vector2.ZERO, Vector2(COL_W, 18))
    _career_line.name = "L:死斗生涯"

    var buttons := HBoxContainer.new()
    buttons.add_theme_constant_override("separation", 24)
    content.add_child(buttons)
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


## 通用多选一行（Variant 值；数值型 setter 内自己 int()）。
func _option_row(parent: VBoxContainer, label_text: String, values: Array, fmt: Callable,
        setter: Callable, sink: Array[Button], btn_w := 140.0, btn_h := 36.0,
        font_size: int = Ui.S_BODY) -> void:
    _row_label(parent, label_text)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 12)
    parent.add_child(row)
    for v: Variant in values:
        var b := Ui.button(row, String(fmt.call(v)), font_size)
        b.custom_minimum_size = Vector2(btn_w, btn_h)
        var value: Variant = v
        b.pressed.connect(func() -> void:
            setter.call(value)
            _sync())
        sink.append(b)


func _cycle_gun(slot: int) -> void:
    var ids := WeaponData.ids_for_slot(slot)
    if ids.is_empty():
        return
    var current := String(_cfg.loadout[slot])
    var index := ids.find(current)
    _cfg.loadout[slot] = ids[(index + 1) % ids.size()]
    _sync()


func _row_label(parent: VBoxContainer, text: String) -> void:
    var l := Ui.label(parent, text, Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2(COL_W, 16))
    l.name = "L:" + text.left(8)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sync() -> void:
    # 半装配置（只改了部分键）也照常刷：全部经 validated 回落默认。
    var cfg := TdmSettings.validated(_cfg)
    for i in _map_buttons.size():
        var entry: Dictionary = TdmMaps.catalog()[i]
        _map_buttons[i].disabled = String(entry.id) == String(cfg.map)
        if String(entry.id) == String(cfg.map):
            _blurb.text = String(entry.blurb)
    for i in _mode_buttons.size():
        _mode_buttons[i].disabled = String(TdmSettings.MODES[i]) == String(cfg.mode)
    for i in _respawn_buttons.size():
        _respawn_buttons[i].disabled = int(TdmSettings.RESPAWN_CHOICES[i]) == int(cfg.respawn_delay)
    for i in _ai_buttons.size():
        _ai_buttons[i].disabled = String(TdmSettings.AI_LEVELS[i]) == String(cfg.ai_level)
    for i in _lock_buttons.size():
        _lock_buttons[i].disabled = String(TdmSettings.LOCKS[i]) == String(cfg.weapon_lock)
    for i in _kill_buttons.size():
        _kill_buttons[i].disabled = int(TdmSettings.KILL_LIMITS[i]) == int(cfg.kill_limit)
    for i in _time_buttons.size():
        _time_buttons[i].disabled = int(TdmSettings.TIME_LIMITS[i]) == int(cfg.time_limit)
    for slot in _gun_buttons.size():
        _gun_buttons[slot].text = _gun_label(String(cfg.loadout[slot]))
    _career_line.text = TdmCareer.summary_line(TdmCareer.read())


func _gun_label(id: String) -> String:
    return "%s（%s）" % [WeaponData.make(id).display_name, id]
