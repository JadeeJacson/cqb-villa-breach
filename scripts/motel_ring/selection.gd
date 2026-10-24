extends Control
## Independent motel entry; choices never write progression or settings to disk.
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
    bg.color = Color("172b2b")
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(bg)
    panel = PanelContainer.new()
    var style := StyleBoxFlat.new()
    style.bg_color = Color("223a38")
    style.border_color = Color("718474")
    style.set_border_width_all(1)
    style.set_content_margin_all(24)
    panel.add_theme_stylebox_override("panel", style)
    add_child(panel)
    scroll = ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    panel.add_child(scroll)
    var col := VBoxContainer.new()
    col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    col.add_theme_constant_override("separation", 12)
    scroll.add_child(col)
    line(col, "NIGHTFALL LODGE / COURTYARD RING", 16, Color("c5b89a"))
    line(col, "夜栖旅馆 · 双环行动", 30, Color("eee7d7"))
    line(col, "两层围合 · 16 间客房 · 双楼梯 · 内外廊换位", 18, Color("c5d2c6"))
    for i in 4:
        var operation := i
        var b := button(col, ["清剿｜控制嫌犯，收集物证并撤离", "解救｜释放两名人质，护送至前场", "守点｜守住办公室，阻止三路增援", "突袭｜找到二层装置，拆除后撤离"][i])
        b.pressed.connect(func() -> void: launch(operation))
        actions.append(b)
    team = CheckBox.new()
    team.text = "携带 AI 队友"
    team.button_pressed = GameState.with_buddy
    team.custom_minimum_size.y = 44
    team.add_theme_font_size_override("font_size", 18)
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
    config = line(col, "", 18, Color("c5d2c6"))
    refresh()
    line(col, "F 交互 · X 喊话 · Esc 暂停；队友 F1 跟随 / F2 待命。", 16, Color("c5d2c6"))
    line(col, "独立重制地图；本入口不写入旧生涯、解锁或排行榜。", 16, Color("c5b89a"))
    error_label = line(col, "", 16, Color("ffbe9d"))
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

func line(parent: Node, text: String, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = text
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    parent.add_child(label)
    return label

func button(parent: Node, text: String) -> Button:
    var b := Button.new()
    b.text = text
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.custom_minimum_size = Vector2(0, 44)
    b.add_theme_font_size_override("font_size", 18)
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    parent.add_child(b)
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
    var error := get_tree().change_scene_to_file(MISSION)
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
    var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
    if error != OK:
        _transitioning = false
        error_label.text = "无法返回主菜单：" + str(error)
        error_label.visible = true

func _unhandled_key_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel") and not event.is_echo():
        get_viewport().set_input_as_handled()
        back_to_game()
