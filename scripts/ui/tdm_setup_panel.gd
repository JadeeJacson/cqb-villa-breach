extends CanvasLayer
## 独立对战出击设置。风格/规则/地图/装备均从各自数据表读取。
## 配置体限高滚动，风格与开始/返回固定；canvas_items + keep 负责小窗口缩放。
## 仅开始时写 TdmSettings；切换风格、返回均不写盘，不碰主 CQB 存档。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const TdmSettings = preload("res://scripts/tdm/tdm_settings.gd")
const TdmCareer = preload("res://scripts/tdm/tdm_career.gd")
const TdmMaps = preload("res://scripts/tdm/tdm_maps.gd")
const ModeRules = preload("res://scripts/tdm/mode_rules.gd")
const TdmRank = preload("res://scripts/tdm/tdm_rank.gd")
const TdmPerks = preload("res://scripts/tdm/tdm_perks.gd")
const CombatStyle = preload("res://scripts/tdm/combat_style.gd")

signal start_requested

const PANEL_W := 1040.0
const PANEL_H := 648.0

var _cfg: Dictionary = {}
var _map_buttons: Array[Button] = []
var _kill_buttons: Array[Button] = []
var _time_buttons: Array[Button] = []
var _gun_buttons: Array[Button] = []
var _mode_buttons: Array[Button] = []
var _respawn_buttons: Array[Button] = []
var _ai_buttons: Array[Button] = []
var _lock_buttons: Array[Button] = []
var _perk_buttons: Array[Button] = []
var _blurb: Label
var _career_line: Label
var _rank_line: Label
var _style_buttons: Array[Button] = []
var _style_description: Label
var _perk_note: Label
var _mode_note: Label
var _panel: PanelContainer
var _scroll: ScrollContainer
var _actions: HBoxContainer
var _start_button: Button
var _training_button: Button
var _back_button: Button
# validated() 会清掉经典风格的特长；面板草稿保留机动选择，切回时恢复。
var _mobile_perks: Array[String] = []


func _ready() -> void:
    layer = 52
    visible = false
    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(root)
    _panel = PanelContainer.new()
    _panel.name = "出击设置"
    _panel.position = (Ui.FRAME - Vector2(PANEL_W, PANEL_H)) * 0.5
    _panel.size = Vector2(PANEL_W, PANEL_H)
    _panel.add_theme_stylebox_override("panel", Ui.panel_style(Color("121c26"), Ui.PANEL_EDGE, 2, 24))
    root.add_child(_panel)
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 10)
    _panel.add_child(content)
    var title := _wrap_label(content, "团队死斗 · 5v5 · 出击设置", Ui.S_LEAD, Ui.INK)
    title.name = "L:死斗设置"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.set_meta("cx", Ui.FRAME.x * 0.5)
    var subtitle := _wrap_label(content, "独立模式 · 本人 + 4 AI 对 5 AI · 独立生涯，不计主游戏档案")
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.set_meta("cx", Ui.FRAME.x * 0.5)

    var styles := HBoxContainer.new()
    styles.add_theme_constant_override("separation", 12)
    content.add_child(styles)
    for style: String in CombatStyle.STYLES:
        var b := _choice_button(styles, CombatStyle.display_name(style), 0, 46, Ui.S_LEAD)
        b.name = "风格:" + style
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        b.toggle_mode = true
        b.tooltip_text = CombatStyle.description(style)
        var selected := Ui.panel_style(Color("352d1d"), Ui.AMBER, 2, 12)
        selected.set_border_width_all(2)
        b.add_theme_stylebox_override("pressed", selected)
        b.add_theme_stylebox_override("hover_pressed", selected)
        b.add_theme_color_override("font_pressed_color", Ui.AMBER)
        b.add_theme_color_override("font_hover_pressed_color", Ui.AMBER)
        b.pressed.connect(func() -> void: _select_style(style))
        _style_buttons.append(b)
    _style_description = _wrap_label(content, "", Ui.S_TINY, Ui.GOLD)
    _style_description.name = "风格说明"

    _scroll = ScrollContainer.new()
    _scroll.name = "配置滚动区"
    _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
    _scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _scroll.follow_focus = true
    content.add_child(_scroll)
    var cols := HBoxContainer.new()
    cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    cols.add_theme_constant_override("separation", 24)
    _scroll.add_child(cols)
    var left := VBoxContainer.new()
    left.add_theme_constant_override("separation", 8)
    left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    cols.add_child(left)
    var right := VBoxContainer.new()
    right.add_theme_constant_override("separation", 8)
    right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    cols.add_child(right)

    # ── 左列：对局（竞技场 → 玩法 → 杀数 → 局时 → 重生）──
    _row_label(left, "竞技场")
    var map_row := _flow(left)
    for entry: Dictionary in TdmMaps.catalog():
        var b := _choice_button(map_row, String(entry.name), 144, 40)
        var map_id := String(entry.id)
        b.pressed.connect(func() -> void: _select_map(map_id))
        _map_buttons.append(b)
    _blurb = _wrap_label(left, "")
    _option_row(left, "玩法", TdmSettings.MODES,
        func(v: Variant) -> String: return String(ModeRules.display_name(String(v))),
        func(v: Variant) -> void: _select_mode(String(v)), _mode_buttons, 110.0, 36.0)
    _mode_note = _wrap_label(left, "", Ui.S_TINY, Ui.GOLD)
    _mode_note.name = "玩法说明"
    _option_row(left, "杀数上限", TdmSettings.KILL_LIMITS,
        func(v: Variant) -> String: return "%d 杀" % int(v),
        func(v: Variant) -> void: _cfg.kill_limit = int(v), _kill_buttons, 110.0, 36.0)
    _option_row(left, "局时", TdmSettings.TIME_LIMITS,
        func(v: Variant) -> String: return "%d 分钟" % (int(v) / 60),
        func(v: Variant) -> void: _cfg.time_limit = int(v), _time_buttons, 110.0, 36.0)
    _option_row(left, "重生延迟", TdmSettings.RESPAWN_CHOICES,
        func(v: Variant) -> String: return "%d 秒" % int(v),
        func(v: Variant) -> void: _cfg.respawn_delay = int(v), _respawn_buttons, 110.0, 36.0)

    _row_label(left, "技能特长（3 槽 · 点击切换）")
    var perk_row := _flow(left)
    for slot in TdmPerks.SLOT_COUNT:
        var b := _choice_button(perk_row, "无", 144, 36, Ui.S_TINY)
        var idx := slot
        b.pressed.connect(func() -> void: _cycle_perk(idx))
        _perk_buttons.append(b)
    _perk_note = _wrap_label(left, "")

    # ── 右列：强度与装备（AI → 武器限制 → 三槽 → 生涯）──
    _option_row(right, "AI 强度", TdmSettings.AI_LEVELS,
        func(v: Variant) -> String: return {"rookie": "新兵", "veteran": "老兵", "elite": "精英"}.get(String(v), ""),
        func(v: Variant) -> void: _cfg.ai_level = String(v), _ai_buttons, 144.0, 36.0)
    _option_row(right, "武器限制", TdmSettings.LOCKS,
        func(v: Variant) -> String: return {"all": "不限", "ar": "仅步枪", "shotgun": "仅霰弹",
            "pistol": "仅手枪", "smg": "仅冲锋"}.get(String(v), ""),
        func(v: Variant) -> void: _cfg.weapon_lock = String(v), _lock_buttons, 84.0, 36.0, Ui.S_TINY)
    _row_label(right, "装备（三槽循环切换 · 全枪械可选）")
    var names := ["主武器", "破门", "副武器"]
    for slot in WeaponData.SLOT_COUNT:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        right.add_child(row)
        var tag := _wrap_label(row, names[slot], Ui.S_BODY, Ui.INK)
        tag.custom_minimum_size.x = 72
        tag.size_flags_horizontal = Control.SIZE_FILL
        tag.name = "L:装备槽" + str(slot)
        var b := _choice_button(row, "", 0, 36)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        b.clip_text = true
        b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        b.pressed.connect(func() -> void: _cycle_gun(slot))
        _gun_buttons.append(b)
    _career_line = _wrap_label(right, "", Ui.S_TINY, Ui.GOLD)
    _career_line.name = "L:死斗生涯"
    _rank_line = _wrap_label(right, "")
    _rank_line.name = "L:死斗段位"

    _actions = HBoxContainer.new()
    _actions.name = "固定操作栏"
    _actions.add_theme_constant_override("separation", 24)
    content.add_child(_actions)
    var spacer := Control.new()
    spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _actions.add_child(spacer)
    _back_button = _choice_button(_actions, "返 回", 180, 46)
    _back_button.pressed.connect(close_panel)
    _training_button = _choice_button(_actions, "爆破训练", 150, 46)
    _training_button.pressed.connect(_on_training)
    _start_button = _choice_button(_actions, "开 始 死 斗", 220, 46, Ui.S_LEAD)
    _start_button.pressed.connect(_on_start)


func open_panel() -> void:
    _cfg = TdmSettings.read()
    if String(_cfg.style) == CombatStyle.MOBILE or _mobile_perks.is_empty():
        _mobile_perks = TdmPerks.validated(_cfg.perks)
    _sync()
    _scroll.scroll_vertical = 0
    visible = true


func close_panel() -> void:
    visible = false


func _on_start() -> void:
    TdmSettings.write(_cfg)
    visible = false
    start_requested.emit()


func _on_training() -> void:
    _select_mode("demolition")
    TdmSettings.write(_cfg)
    TdmSettings.request_training()
    visible = false
    start_requested.emit()


func _select_style(style: String) -> void:
    var before := TdmSettings.validated(_cfg)
    if String(before.style) == CombatStyle.MOBILE:
        _mobile_perks = TdmPerks.validated(before.perks)
    _cfg.style = CombatStyle.validated(style)
    if String(_cfg.style) == CombatStyle.MOBILE:
        _cfg.perks = _mobile_perks.duplicate()
    _sync()


func _select_mode(mode: String) -> void:
    _cfg.mode = mode
    if mode == "demolition":
        _cfg.map = "freight"
    elif mode == "ffa":
        _cfg.map = "motel"
    _sync()


func _select_map(map_id: String) -> void:
    _cfg.map = map_id
    if map_id != "freight" and String(_cfg.mode) == "demolition":
        _cfg.mode = "tdm"
    elif map_id != "motel" and String(_cfg.mode) == "ffa":
        _cfg.mode = "tdm"
    _sync()


func _flow(parent: Control) -> HFlowContainer:
    var row := HFlowContainer.new()
    row.add_theme_constant_override("h_separation", 8)
    row.add_theme_constant_override("v_separation", 6)
    parent.add_child(row)
    return row


func _choice_button(parent: Control, text: String, width: float, height: float,
        font_size: int = Ui.S_BODY) -> Button:
    var b := Ui.button(parent, text, font_size, 6)
    # 默认左右留白 44px 不适合密集配置；只改本面板，不动共享样式。
    for state in ["normal", "hover", "pressed", "disabled"]:
        var box := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
        box.content_margin_left = 10
        box.content_margin_right = 10
        b.add_theme_stylebox_override(state, box)
    b.custom_minimum_size = Vector2(width, height)
    b.focus_mode = Control.FOCUS_ALL
    b.add_theme_stylebox_override("focus", Ui.panel_style(Color(0, 0, 0, 0), Ui.AMBER, 2, 0))
    return b


func _wrap_label(parent: Control, text: String, font_size: int = Ui.S_TINY,
        color: Color = Ui.MUTED) -> Label:
    var label := Ui.label(parent, text, font_size, color, Vector2.ZERO, Vector2.ZERO)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return label


## 通用多选一行（Variant 值；数值型 setter 内自己 int()）。
func _option_row(parent: VBoxContainer, label_text: String, values: Array, fmt: Callable,
        setter: Callable, sink: Array[Button], btn_w := 140.0, btn_h := 36.0,
        font_size: int = Ui.S_BODY) -> void:
    _row_label(parent, label_text)
    var row := _flow(parent)
    for v: Variant in values:
        var b := _choice_button(row, String(fmt.call(v)), btn_w, btn_h, font_size)
        var value: Variant = v
        b.pressed.connect(func() -> void:
            setter.call(value)
            _sync())
        sink.append(b)


func _cycle_perk(slot: int) -> void:
    if String(TdmSettings.validated(_cfg).style) == CombatStyle.CLASSIC:
        return
    var ids: Array[String] = TdmPerks.ids()
    var selected := TdmPerks.validated(_cfg.get("perks", []))
    var index := ids.find(selected[slot])
    selected[slot] = ids[(index + 1) % ids.size()]
    _cfg.perks = TdmPerks.validated(selected)
    _mobile_perks = _cfg.perks.duplicate()
    _sync()


func _cycle_gun(slot: int) -> void:
    var ids := WeaponData.ids_for_slot(slot)
    if ids.is_empty():
        return
    var current := String(_cfg.loadout[slot])
    var index := ids.find(current)
    _cfg.loadout[slot] = ids[(index + 1) % ids.size()]
    _sync()


func _row_label(parent: VBoxContainer, text: String) -> void:
    var l := _wrap_label(parent, text)
    l.name = "L:" + text.left(8)
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sync() -> void:
    # 半装配置也照常刷；只读 validated 结果，避免清掉机动特长草稿。
    var cfg := TdmSettings.validated(_cfg)
    var classic := String(cfg.style) == CombatStyle.CLASSIC
    var demolition := String(cfg.mode) == "demolition"
    var ffa := String(cfg.mode) == "ffa"
    _start_button.text = "开 始 爆 破" if demolition else ("开 始 个 人 战" if ffa else "开 始 死 斗")
    _mode_note.text = "爆破固定货运中转场 · 先赢 5 回合 · 第 5 回合换边 · 杀数/局时/重生设置不生效" if demolition \
        else ("个人战固定双环旅馆 · 十人混战各自为战 · 击杀计个人分 · 率先达标或时限最高分者胜" if ffa \
        else "同一套 5v5 对局框架 · 模式规则独立计分")
    for i in _style_buttons.size():
        var style: String = CombatStyle.STYLES[i]
        var selected := style == String(cfg.style)
        _style_buttons[i].set_pressed_no_signal(selected)
        _style_buttons[i].text = CombatStyle.display_name(style) + (" · 已选" if selected else "")
    _style_description.text = CombatStyle.description(String(cfg.style))
    for i in _map_buttons.size():
        var entry: Dictionary = TdmMaps.catalog()[i]
        _map_buttons[i].disabled = String(entry.id) == String(cfg.map)
        if String(entry.id) == String(cfg.map):
            _blurb.text = String(entry.blurb)
    for i in _mode_buttons.size():
        _mode_buttons[i].disabled = String(TdmSettings.MODES[i]) == String(cfg.mode)
    for i in _respawn_buttons.size():
        _respawn_buttons[i].disabled = int(TdmSettings.RESPAWN_CHOICES[i]) == int(cfg.respawn_delay) or demolition
    for i in _ai_buttons.size():
        _ai_buttons[i].disabled = String(TdmSettings.AI_LEVELS[i]) == String(cfg.ai_level)
    for i in _lock_buttons.size():
        _lock_buttons[i].disabled = String(TdmSettings.LOCKS[i]) == String(cfg.weapon_lock)
    for i in _kill_buttons.size():
        _kill_buttons[i].disabled = int(TdmSettings.KILL_LIMITS[i]) == int(cfg.kill_limit) or demolition
    for i in _time_buttons.size():
        _time_buttons[i].disabled = int(TdmSettings.TIME_LIMITS[i]) == int(cfg.time_limit) or demolition
    for slot in _gun_buttons.size():
        _gun_buttons[slot].text = _gun_label(String(cfg.loadout[slot]))
        _gun_buttons[slot].tooltip_text = _gun_buttons[slot].text
    for slot in _perk_buttons.size():
        var id := String(cfg.perks[slot])
        _perk_buttons[slot].disabled = classic
        _perk_buttons[slot].text = "· " + TdmPerks.display_name(id)
        _perk_buttons[slot].tooltip_text = CombatStyle.description(String(cfg.style)) if classic else TdmPerks.desc(id)
    _perk_note.text = "当前风格禁用特长；切回机动保留本次选择。" if classic else "特长说明见悬停提示；同一特长不可重复装备。"
    var career := TdmCareer.read()
    _career_line.text = TdmCareer.summary_line(career)
    _rank_line.text = TdmRank.summary_line(career)


func _gun_label(id: String) -> String:
    return "%s（%s）" % [WeaponData.make(id).display_name, id]
