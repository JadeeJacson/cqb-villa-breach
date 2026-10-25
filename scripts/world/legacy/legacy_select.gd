extends CanvasLayer
## 「经典地图」页：三张新图转正（2026-10-25 制作人指令）之后，老图统一收进这一个入口。
## 老夜栖旅舍 / 老北仓（清剿 · 解救 · 守点）/ 老商场 / 别墅旧切片预览。
## 每张老图走 legacy_mission_scenes（继承 main.gd 的完整主管线），文案与分数线
## 按**当年**口径（builder 子类的 configure_scenario 覆写），不冒充正位成绩。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const Objectives := preload("res://scripts/world/objectives.gd")

const CX := Ui.FRAME.x * 0.5


func _ready() -> void:
    layer = 20
    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(root)

    var dim := ColorRect.new()
    dim.color = Color(0.02, 0.03, 0.05, 0.86)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(dim)
    Ui.vignette(root, 0.6)
    Ui.scanlines(root, 0.10)
    Ui.deco(root, Ui.Deco.K_BRACKETS, Vector2.ZERO, Vector2.ZERO,
        {"pad": Vector2(14.0, 14.0), "arm": 30.0, "col": Color(Ui.AMBER, 0.55)}, true)
    Ui.deco(root, Ui.Deco.K_TOPBAR, Vector2(28.0, 14.0), Vector2(1224.0, 28.0),
        {"tag": "ARCHIVE", "tag2": "经典地图", "col": Ui.AMBER})

    var title := Ui.label_c(root, "经 典 地 图", Ui.S_HERO, Color(0.96, 0.93, 0.85),
        CX, 84.0, 640.0, 80.0, true)
    title.add_theme_font_override("font", Ui.font_spaced(true, 6))
    var sub := Ui.label_c(root, "老图为体验保留 · 玩法与分数线按当年口径，不计正位进度",
        Ui.S_TINY, Ui.MUTED, CX, 168.0, 720.0, 24.0)

    var col := VBoxContainer.new()
    col.name = "经典卡列"
    col.position = Vector2(CX - 220.0, 226.0)
    col.size = Vector2(440.0, 420.0)
    col.add_theme_constant_override("separation", 12)
    root.add_child(col)

    _card(col, "夜栖旅舍 · 老图", "公路旅舍两层客房 · 清剿",
        "res://scenes/dev/legacy_motel_mission.tscn", -1)
    _depot_card(col)
    _card(col, "商场 · 老图", "四层限时拦截 · 清剿",
        "res://scenes/dev/legacy_mall_mission.tscn", -1)
    _card(col, "别墅 · 旧切片预览", "历史美术切片 · 非完整行动",
        "res://scenes/dev/villa_art_slice.tscn", -1)

    var back := Ui.button(col, "返 回 主 菜 单", Ui.S_BODY)
    back.custom_minimum_size = Vector2(0, 40)
    back.pressed.connect(func() -> void: _go("res://scenes/main.tscn", "主菜单"))


## 一张老图卡：按钮 + 说明行
func _card(parent: VBoxContainer, text: String, note: String, scene: String, op: int) -> void:
    var b := Ui.button(parent, text, Ui.S_LEAD)
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.custom_minimum_size = Vector2(0, 46)
    b.pressed.connect(func() -> void: _go(scene, text, op))
    var l := Label.new()
    l.text = note
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.set_meta("cx", CX)
    Ui.ink(l, Ui.S_TINY, Ui.MUTED, false, 0)
    parent.add_child(l)


## 老北仓特殊：三种玩法各一颗按钮（解救/守点的行还在 scenarios.ROWS，逐字没动）
func _depot_card(parent: VBoxContainer) -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 8)
    parent.add_child(row)
    for def in [["清剿", Objectives.SWEEP], ["解救", Objectives.RESCUE], ["守点", Objectives.HOLD]]:
        var op := int(def[1])
        var b := Ui.button(row, "北仓 · 老图 · %s" % String(def[0]), Ui.S_LEAD)
        b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        b.custom_minimum_size = Vector2(0, 46)
        b.pressed.connect(func() -> void:
            _go("res://scenes/dev/legacy_depot_mission.tscn", "北仓 · 老图", op))
    var l := Label.new()
    l.text = "单层库房 · 三种玩法按当年口径"
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.set_meta("cx", CX)
    Ui.ink(l, Ui.S_TINY, Ui.MUTED, false, 0)
    parent.add_child(l)


func _go(scene: String, title: String, op: int = -1) -> void:
    get_tree().paused = false
    if op >= 0:
        GameState.op = op
    GameState.auto_start = false
    if LoadingGate.transition(scene, title) != OK:
        push_error("Cannot open legacy scene: " + scene)
