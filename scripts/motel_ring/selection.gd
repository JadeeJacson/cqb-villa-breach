extends Control
## 独立重制地图入口（双环旅馆）；本页的选择不写生涯、不写设置。
##
## 样式（2026-12-07 方向 C）：这一页原来自带一套青绿色板（172b2b / 223a38 / 718474 …），
## 和主菜单那套不是一家人 —— 现在底色、卡片、字号、颜色全部走 ui_kit 与 theme.tres。
## 但**布局契约一个字没动**：panel / scroll 两个节点名、四个行动按钮 ≥44px、
## 以及「键盘焦点能滚到每一颗按钮」这条（tests/motel_ring/mission_selection.gd 在五种
## 视口尺寸下量它，含 390×844 竖屏）—— 所以按钮用 Ui.button 之后必须把焦点模式还回去，
## Ui.button 工厂默认是 FOCUS_NONE。
const Ui := preload("res://scripts/ui/ui_kit.gd")
const MISSION = "res://scenes/dev/motel_ring_mission.tscn"
var actions: Array[Button] = []
var team: CheckBox
var config: Label
var error_label: Label
var panel: PanelContainer
var scroll: ScrollContainer
var back: Button
var _transitioning := false

func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var bg := ColorRect.new()
    bg.color = Color(Ui.SCRIM, 1.0)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(bg)
    panel = PanelContainer.new()
    # pad 传 25 而不是 24：panel_style 的上下边距是 pad*0.6，24 会得到 14.4 ——
    # 滚动页高度就成了小数，而 scroll_vertical 只能取整，最底下那颗按钮会差 0.8px 露不全
    # （实测：960×640 下 back 按钮底边比滚动区底边低 0.8px，键盘可达那条判据翻脸）。
    panel.add_theme_stylebox_override("panel",
        Ui.panel_style(Color(Ui.PANEL_BG, 1.0), Ui.PANEL_EDGE, 3, 25.0))
    add_child(panel)
    scroll = ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    panel.add_child(scroll)
    var col := VBoxContainer.new()
    col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    col.add_theme_constant_override("separation", 12)
    scroll.add_child(col)
    tline(col, "NIGHTFALL LODGE / COURTYARD RING", &"HeaderLabel")
    tline(col, "夜栖旅馆 · 双环行动", &"TitleLabel")
    tline(col, "两层围合 · 16 间客房 · 双楼梯 · 内外廊换位", &"MutedLabel")
    for i in 4:
        var operation := i
        var b := button(col, ["清剿｜控制嫌犯，收集物证并撤离", "解救｜释放两名人质，护送至前场", "守点｜守住办公室，阻止三路增援", "突袭｜找到二层装置，拆除后撤离"][i])
        b.pressed.connect(func() -> void: launch(operation))
        actions.append(b)
    team = CheckBox.new()
    team.text = "携带 AI 队友"
    team.button_pressed = GameState.with_buddy
    team.custom_minimum_size.y = 44
    col.add_child(team)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 12)
    col.add_child(row)
    var difficulty := button(row, "切换难度")
    difficulty.pressed.connect(func() -> void:
        GameState.difficulty = posmod(GameState.difficulty + 1, GameState.DIFF_NAMES.size())
        refresh())
    var variant := button(row, "切换时段")
    variant.pressed.connect(func() -> void:
        GameState.level_variant = posmod(GameState.level_variant + 1, 3)
        refresh())
    config = tline(col, "", &"ValueLabel")
    refresh()
    tline(col, "F 交互 · X 喊话 · Esc 暂停；队友 F1 跟随 / F2 待命。", &"MutedLabel")
    tline(col, "独立重制地图；本入口不写入旧生涯、解锁或排行榜。", &"DimLabel")
    error_label = tline(col, "", &"WarnLabel")
    error_label.visible = false
    back = button(col, "返回游戏主菜单")
    back.pressed.connect(back_to_game)
    resized.connect(_fit)
    _fit()
    actions[0].grab_focus()

func _fit() -> void:
    if panel == null:
        return
    var extent := Vector2(minf(720.0, maxf(0.0, size.x - 32.0)), maxf(0.0, size.y - 32.0))
    panel.size = extent
    panel.position = (size - extent) * 0.5

## 一行只挂主题变体的字（字号 / 颜色 / 字距全由 theme.tres 决定），自动折行。
func tline(parent: Node, text: String, variation: StringName) -> Label:
    var label := Label.new()
    label.text = text
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.theme_type_variation = variation
    parent.add_child(label)
    Ui.pair_font(label, variation)
    return label

func button(parent: Node, text: String) -> Button:
    var b := Ui.button(parent, text, -1, &"PanelButton")
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.custom_minimum_size = Vector2(0, 44)
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    b.focus_mode = Control.FOCUS_ALL      # Ui.button 默认 FOCUS_NONE，这页要键盘可达
    return b

func refresh() -> void:
    GameState.difficulty = clampi(GameState.difficulty, 0, GameState.DIFF_NAMES.size() - 1)
    GameState.level_variant = clampi(GameState.level_variant, 0, 2)
    config.text = "难度：%s　/　时段：%s" % [GameState.DIFF_NAMES[GameState.difficulty], ["夜间", "白天", "阴雨"][GameState.level_variant]]

func launch(operation: int) -> void:
    if _transitioning:
        return
    _transitioning = true
    GameState.op = clampi(operation, 0, 3)
    GameState.with_buddy = team.button_pressed
    GameState.daily_mode = false
    GameState.pending_seed = 0
    var error := LoadingGate.transition(MISSION, "夜栖旅馆 · 双环行动")
    if error != OK:
        _transitioning = false
        error_label.text = "无法载入地图，请检查资源完整性：" + str(error)
        error_label.visible = true
        scroll.ensure_control_visible(error_label)

func back_to_game() -> void:
    if _transitioning:
        return
    _transitioning = true
    GameState.auto_start = false
    GameState.daily_mode = false
    var error := LoadingGate.transition("res://scenes/main.tscn", "主菜单")
    if error != OK:
        _transitioning = false
        error_label.text = "无法返回主菜单：" + str(error)
        error_label.visible = true

func _unhandled_key_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel") and not event.is_echo():
        get_viewport().set_input_as_handled()
        back_to_game()
