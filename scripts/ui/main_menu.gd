class_name MainMenu
extends CanvasLayer
## 主菜单：三区分明 —— 左「出击配置」卡 / 中主按钮列 / 右「查阅」栏。
##
## 2026-10-25 重排版（此前七颗按钮挤中间、六个入口散在左缘各自为政）：
##   左卡（出击配置）＝ 行动/难度/时段三行选择 + 装备摘要 + 装备面板入口 + 回放录制开关；
##   中列（按钮列）  ＝ 开始行动 / 双人小队 / 每日挑战 / 退出；
##   右栏（查阅）    ＝ 训练与教学 · 更多地图（旅馆/商场/旧切片）· 档案与工具（实验室/战功/回放库）。
## 每个入口都在明面上、按性质分组；不再有挂在屏幕边角的自浮入口。
##
## 排版规矩（2026-10-10 体检后立的，判据在 ui_kit.audit）：
## 1. 按钮一律放进容器，宽度由容器给 —— 不再 `position = pos - (140,0)` 自己居中。
## 2. 面板用 PanelContainer 装**一个** VBox，绝不在 PanelContainer 里直接塞按钮；
## 3. 字号与颜色只从 ui_kit 取；
## 4. 键位表用两列表格对齐，不再用空格堆假表格。

const Ach = preload("res://scripts/core/achievements.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
## 画质与性能面板（与暂停菜单共用同一份实现）
const GraphicsPanel = preload("res://scripts/ui/graphics_panel.gd")
const TdmSetupPanel = preload("res://scripts/ui/tdm_setup_panel.gd")

signal start_requested(daily: bool)
signal channel_zero_requested
signal tdm_requested
signal quit_requested
signal motel_requested
signal environment_requested
signal labs_requested
signal replay_library_requested
signal training_requested
signal legacy_maps_requested

## 主页「行动选择卡」要直接走行动表（与 GameState.cycle_scenario 同一张表、同一套回落规则）
const Scenarios = preload("res://scripts/world/scenarios.gd")
const Missions = preload("res://scripts/world/missions.gd")

const CX := Ui.FRAME.x * 0.5        # 屏幕中线：所有居中的东西对齐到这一根
const COL_W := 420.0                # 中列按钮列宽
const BTN_W := 330.0                # 面板里那颗按钮的宽
const CARD_X := 48.0                # 左卡左缘
const CARD_W := 340.0               # 左卡宽
const CARD_ROW_W := 308.0           # 左卡内行的宽（卡宽减两侧 16 内边距）
const RAIL_X := 908.0               # 右栏左缘
const RAIL_W := 324.0               # 右栏宽
const RAIL_CX := RAIL_X + RAIL_W * 0.5   # 右栏说明行的居中中心

var _root: Control
var _help_panel: Control
var _loadout_panel: Control
var _ach_panel: Control
## 画质与性能面板：自带的 CanvasLayer，压在菜单之上（layer 50）
var _graphics_panel: CanvasLayer
var _tdm_panel: CanvasLayer
var _ach_rt: RichTextLabel
var _ach_head: Label
var _sup_btn: Button
var _optic_btn: Button
var _mag_btn: Button
var _stock_btn: Button
var _notes_rt: RichTextLabel
## 三个槽的选枪按钮（索引 = 槽位）
var _gun_btns: Array[Button] = []
## 配件开关当前配到哪一格（D3 每枪配件）：默认 0 号槽，点枪槽即切换目标
var _gear_slot := 0
var _flash_btn: Button
var _loadout_line: Label
var _career_line: Label
## 左下「行动速记」卡：定时换一条战术小贴士
var _tip_label: Label
var _tip_idx := 0
var _tips_card: Control
## 左「出击配置」卡：行动 / 难度 / 时段三行，主页直接点，不用钻装备面板
var _select_card: Control
var _sel_values: Array[Label] = []      # 0 行动 1 难度 2 时段
var _deploy_low: VBoxContainer          # 左卡下段（摘要+按钮+开关），结算卡高要用
## 面板打开时整块让位的区块（标题/中列/左卡/右栏各组）
var _hide_on_modal: Array[Control] = []
## _finish_menu_layout 的剩余等待帧数（替代两连 await 的生命周期安全版）
var _layout_frame_waits := 0


func _ready() -> void:
    layer = 20
    _root = Control.new()
    _root.set_anchors_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)

    var dim := ColorRect.new()
    dim.color = Color(0.02, 0.03, 0.05, 0.62)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(dim)

    # 风格层（2026-10-22）：暗角 + 扫描线 + 慢扫光带 + 取景器边框/刻度/机位栏。
    # 全是纯绘制，压在内容下面，不参与 audit，也不吞鼠标。
    Ui.vignette(_root, 0.62)
    Ui.scanlines(_root, 0.10)
    Ui.sweep(_root)
    _build_viewfinder()

    _build_title()
    _build_menu()
    _build_deploy_card()
    _build_rail()
    _build_tips()
    _build_version()
    _build_help()
    _build_loadout()
    _build_achievements()
    # 画质与性能：菜单自己的子层（CanvasLayer），盖在菜单之上。
    _graphics_panel = GraphicsPanel.new()
    _graphics_panel.name = "画质与性能"
    add_child(_graphics_panel)
    # 团队死斗出击设置（地图/杀数/局时/装备）：同款子层；「开始死斗」才落盘放行。
    _tdm_panel = TdmSetupPanel.new()
    _tdm_panel.name = "团队死斗设置"
    add_child(_tdm_panel)
    _tdm_panel.start_requested.connect(func() -> void: tdm_requested.emit())
    _refresh_loadout()
    # 左列自适应：摘要折几行、开关多高，要等容器真排完才知道（手算曾低估 12px，
    # 回放开关一度压到速记卡抬头）。卡高按实际内容结算，速记卡跟着下移。
    # 两步等待期间场景可能已被换走（art_entry / motel flow 的生命周期夹具都会踩）。
    # 不能用 await：实例被释放后协程恢复本身就会刷引擎错误——is_inside_tree 守卫
    # 只挡得住"已离树"，挡不住"已释放"（motel flow 2026-10-26 实测 4 条）。
    # 改用一次性信号回调：节点释放时引擎自动断开它名下的连接，恢复路径随之消失。
    _layout_frame_waits = 2
    get_tree().process_frame.connect(_finish_menu_layout, CONNECT_ONE_SHOT)


## 左列自适应的两帧收尾（见 _ready 注释）。节点被释放时引擎自动断开它名下的
## 连接，本方法不会再被调用——这就是不残留 resume 路径的关键；离树未释放则当场放弃。
func _finish_menu_layout() -> void:
    if not is_inside_tree():
        return
    _layout_frame_waits -= 1
    if _layout_frame_waits > 0:
        get_tree().process_frame.connect(_finish_menu_layout, CONNECT_ONE_SHOT)
        return
    _fit_left_column()
    if not is_inside_tree():
        return
    # 任一面板打开时三区让位：面板（760 宽，居中）盖不住区块外缘，不让位就会半露在面板旁边、还点得到
    for panel in [_help_panel, _loadout_panel, _ach_panel]:
        (panel as Control).visibility_changed.connect(_sync_cards)


# ============================================================
#  摆位帮手
# ============================================================

## 一个竖直容器：位置按设计帧给，宽度就是里面所有行的宽度（按钮因此同宽）
func _col(name: String, pos: Vector2, sz: Vector2, sep := 10) -> VBoxContainer:
    var box := VBoxContainer.new()
    box.name = name
    box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    box.position = pos
    box.size = sz
    box.add_theme_constant_override("separation", sep)
    _root.add_child(box)
    return box


## 容器里的一行居中文字：把"居中于 640"这件事记进 meta，audit 才量得到
func _row(parent: Control, text: String, sz: int, col: Color, bold := false) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    Ui.ink(l, sz, col, bold, 0)
    l.set_meta("cx", CX)
    parent.add_child(l)
    return l


func _spacer(parent: Control, h: float) -> void:
    var s := Control.new()
    s.mouse_filter = Control.MOUSE_FILTER_IGNORE
    s.custom_minimum_size = Vector2(0, h)
    parent.add_child(s)


## HBox 里的一列
func _subcol(parent: HBoxContainer, name: String, sep := 8) -> VBoxContainer:
    var c := VBoxContainer.new()
    c.name = name
    c.mouse_filter = Control.MOUSE_FILTER_IGNORE
    c.add_theme_constant_override("separation", sep)
    parent.add_child(c)
    return c


## 一颗进容器的按钮：宽度由容器给，文字过长就自己折行，绝不把按钮撑出列宽
func _btn(parent: Control, text: String, cb: Callable) -> Button:
    var b := Ui.button(parent, text, Ui.S_LEAD)
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    # 46→40（2026-11-05）：中列加了《零号频道》第五颗按钮后总高把「退出」压到
    # 版本号（y524）上，整列收紧（高 40 / 间隔 7 / 间隔块 6）腾出 44px。
    b.custom_minimum_size = Vector2(0, 40)
    b.pressed.connect(cb)
    return b


## 面板里的按钮：小一号、固定宽。
## 为什么不把字号当参数传给 `_btn`：GDScript 里 lambda 后面不能再跟实参
## （`_btn(p, t, func() -> void: ..., 17)` 会被整个吞进 lambda 体），所以分两个工厂。
func _pbtn(parent: Control, text: String, cb: Callable) -> Button:
    var b := Ui.button(parent, text, Ui.S_BODY)
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER   # 面板宽 ≠ 按钮宽，别被拉满
    b.custom_minimum_size = Vector2(BTN_W, 44)
    b.pressed.connect(cb)
    return b


## 右栏的一个入口组：竖排容器（按钮 + 可选说明行）
func _rail_col(name: String, y: float) -> VBoxContainer:
    return _col(name, Vector2(RAIL_X, y), Vector2(RAIL_W, 64), 4)


## 右栏的小节标题
func _rail_cap(text: String, y: float) -> Label:
    var l := Ui.label(_root, text, Ui.S_TINY, Ui.MUTED, Vector2(RAIL_X, y), Vector2(RAIL_W, 16))
    l.name = "L:栏目标-" + text
    _hide_on_modal.append(l)
    return l


## 右栏入口的说明行（居中于右栏中轴）
func _rail_note(parent: Control, text: String) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    Ui.ink(l, Ui.S_TINY, Ui.MUTED, false, 0)
    l.set_meta("cx", RAIL_CX)
    parent.add_child(l)
    return l


## 右栏的一颗入口按钮
func _rail_btn(parent: Control, text: String, cb: Callable) -> Button:
    var b := Ui.button(parent, text, Ui.S_BODY)
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.custom_minimum_size = Vector2(0, 44)
    b.pressed.connect(cb)
    return b


## 一块居中的面板：PanelContainer 只装一个子节点（那个子节点才是 VBox）
func _panel(name: String, w: float, h: float, tag := "", tag2 := "") -> VBoxContainer:
    var p := PanelContainer.new()
    p.name = name
    p.add_theme_stylebox_override("panel", Ui.panel_style(
        Color(Ui.PANEL_BG, 1.0), Ui.PANEL_EDGE, 3, 26.0))
    p.position = Vector2(CX - w * 0.5, (Ui.FRAME.y - h) * 0.5 - 8)
    p.size = Vector2(w, h)
    p.visible = false
    _root.add_child(p)
    # 档案卡装饰：PanelContainer 会把它拉成「内容区」大小，所以 pad 取面板的内边距，
    # 它向外画回整块面板（顶部琥珀条 / 外角括号 / 框外抬头）。必须第一个加，垫在 VBox 下面。
    Ui.deco(p, Ui.Deco.K_DOSSIER, Vector2.ZERO, Vector2.ZERO,
        {"pad": Vector2(26.0, 15.6), "tag": tag, "tag2": tag2})
    var v := VBoxContainer.new()
    v.name = name + "/内容"
    v.mouse_filter = Control.MOUSE_FILTER_IGNORE
    v.add_theme_constant_override("separation", 8)
    p.add_child(v)
    return v


# ============================================================
#  标题 / 中列主按钮
# ============================================================

func _build_title() -> void:
    var box := _col("标题区", Vector2(CX - 320, 70), Vector2(640, 170), 6)
    _hide_on_modal.append(box)
    var hero := _row(box, "VILLA BREACH", Ui.S_HERO, Color(0.96, 0.93, 0.85), true)
    hero.add_theme_font_override("font", Ui.font_spaced(true, 6))
    var sub := _row(box, "夜间战术清房", Ui.S_TITLE, Ui.MUTED)
    sub.add_theme_font_override("font", Ui.font_spaced(false, 8))
    # 副标题两侧的细线：挂在这个 Label 自己名下，宽度跟它走，文字宽度由 text_width 量
    Ui.deco(sub, Ui.Deco.K_SIDE_RULES, Vector2.ZERO, Vector2.ZERO,
        {"text_w": Ui.text_width(sub, sub.text)}, true)
    # 日期与今日最佳从按钮文案里挪出来：旧版「每日挑战   2026-10-10」让那颗按钮
    # 比别的宽 45px，整列中心从 640 漂到 663。
    var d := Time.get_date_string_from_system()
    var best := String(GameState.best_scores.get(d, ""))
    _row(box, "每日挑战 · %s%s" % [d, ("　·　今日最佳 %s" % best) if best != "" else ""],
        Ui.S_TINY, Ui.GOLD)
    # 生涯一行（原在左卡摘要里，四行选择卡装不下，挪到标题下居中）
    _career_line = _row(box, "", Ui.S_TINY, Color(0.50, 0.52, 0.42))
    _career_line.name = "L:生涯"
    # 《零号频道》通关角标（M3，只读）：读本模式独立存档的 ending 字段，
    # 无通关记录就不占这一行；与主线生涯/存档互不相干。
    var cz_ending := HorrorSave.ending_of(HorrorSave.read_save())
    if cz_ending != "":
        _row(box, "零号频道 · 已通关 · 结局：" + ("断电" if cz_ending == "cut" else "播出"), Ui.S_TINY, Ui.GOLD)


func _build_menu() -> void:
    # 中列只留「开局」与退出：查阅类入口全在右栏，配置在左卡。
    # y 286：标题区现在多了生涯一行（y~236-260），从 246 挪下来让开。
    # 六个入口保留原字号/间距；最长的继续章节文案可滚动，不挤版本号或左右两栏。
    var scroll := ScrollContainer.new()
    scroll.name = "开局入口滚动"
    scroll.position = Vector2(CX - COL_W * 0.5, 286)
    scroll.size = Vector2(COL_W, 344)
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _root.add_child(scroll)
    _hide_on_modal.append(scroll)
    var box := VBoxContainer.new()
    box.name = "按钮列"
    box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    box.add_theme_constant_override("separation", 7)
    scroll.add_child(box)
    _btn(box, "开 始 行 动（单 人）", func() -> void:
        GameState.with_buddy = false
        start_requested.emit(false))
    _btn(box, "双 人 小 队（AI 队友）", func() -> void:
        GameState.with_buddy = true
        start_requested.emit(false))
    _btn(box, "每 日 挑 战", func() -> void: start_requested.emit(true))
    var tdm := _btn(box, "团队死斗 · 5v5", func() -> void:
        if _tdm_panel != null:
            _tdm_panel.open_panel())
    tdm.tooltip_text = "正式模式 · 本人 + 4 AI 对 5 AI · 四张竞技场 · 六种玩法含双包点爆破与个人战（试水·固定双环旅馆） · 独立生涯"
    # 《零号频道》独立模式入口（2026-11-05 M2；M3 加继续语义）：新增按钮进
    # 独立场景，不改默认出击配置/存档；horror 场景内 Esc 走它自己的返回路径。
    # M3：本模式独立存档（HorrorSave，user://channel_zero_save.json）里有
    # 进行中快照时，按钮变「继续·第X章」，按下时先立一次性继续意图
    # （mode 启动时消费它才恢复，平时跑场景不受旧档影响）；通关角标在
    # 标题区只读展示（_build_title），本列版式与按钮数不动。
    var cz_progress := HorrorSave.progress_of(HorrorSave.read_save())
    var cz_text := "零 号 频 道 · 深夜电视台"
    if not cz_progress.is_empty():
        cz_text = _cz_spaced("零号频道·继续·" + _cz_chapter_title(String(cz_progress.get("chapter", ""))))
    var cz := _btn(box, cz_text, func() -> void:
        if not HorrorSave.progress_of(HorrorSave.read_save()).is_empty():
            HorrorSave.request_continue()
        channel_zero_requested.emit())
    cz.tooltip_text = "单楼恐怖线性 · 独立模式（WIP）"
    _spacer(box, 6)
    var quit := _btn(box, "退 出", func() -> void: quit_requested.emit())
    quit.add_theme_font_size_override("font_size", Ui.S_BODY)


## 《零号频道》继续按钮的章名：从 horror 数据表读章标题（菜单不硬编码剧情）。
func _cz_chapter_title(chapter_id: String) -> String:
    var text := FileAccess.get_file_as_string("res://data/horror/channel_zero.json")
    if not text.is_empty():
        var parsed: Variant = JSON.parse_string(text)
        if parsed is Dictionary:
            for row in (parsed as Dictionary).get("chapters", []):
                if row is Dictionary and String(row.get("id", "")) == chapter_id:
                    return String(row.get("title", chapter_id))
    return chapter_id


## 与既有按钮一致的字距排版（逐字空格）。
func _cz_spaced(s: String) -> String:
    var parts: Array = []
    for ch in s:
        parts.append(ch)
    return " ".join(parts)


# ============================================================
#  左卡：出击配置（地图 / 玩法 / 难度 / 时段 + 装备摘要 + 回放录制开关）
#  2026-10-25 制作人指令：选地图和选玩法分开 —— 各占一行，各自翻。
# ============================================================

func _build_deploy_card() -> void:
    var card := Control.new()
    card.name = "出击卡"
    card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.position = Vector2(CARD_X, 170.0)
    card.size = Vector2(CARD_W, 390.0)
    _root.add_child(card)
    _select_card = card
    _hide_on_modal.append(card)
    Ui.deco(card, Ui.Deco.K_DOSSIER, Vector2.ZERO, card.size,
        {"fill": Color(0.03, 0.04, 0.06, 0.72), "tag": "MISSION SELECT", "tag2": "出击配置",
        "col": Color(Ui.AMBER, 0.9)})

    var titles := ["地图", "玩法", "难度", "时段"]
    for i in 4:
        var which := i
        var y := 12.0 + float(i) * 58.0
        var cap := Ui.label(card, String(titles[i]), Ui.S_TINY, Ui.MUTED,
            Vector2(16.0, y), Vector2(CARD_ROW_W, 18.0))
        cap.name = "L:选择标题%d" % i
        var row := HBoxContainer.new()
        row.name = "选择行%d" % i
        row.mouse_filter = Control.MOUSE_FILTER_IGNORE
        row.position = Vector2(16.0, y + 18.0)
        row.size = Vector2(CARD_ROW_W, 38.0)
        row.add_theme_constant_override("separation", 6)
        card.add_child(row)
        _sel_arrow(row, "‹", func() -> void: _step_select(which, -1))
        var val := Label.new()
        val.name = "L:选择值%d" % i
        val.mouse_filter = Control.MOUSE_FILTER_IGNORE
        val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        val.custom_minimum_size = Vector2(200.0, 38.0)
        val.set_meta("cx", CARD_X + 16.0 + CARD_ROW_W * 0.5)    # 两侧箭头同宽 → 值的中心 = 行的中心
        Ui.ink(val, Ui.S_BODY, Ui.INK, true, 0)
        row.add_child(val)
        _sel_values.append(val)
        _sel_arrow(row, "›", func() -> void: _step_select(which, 1))

    var rule := ColorRect.new()
    rule.color = Color(1.0, 1.0, 1.0, 0.08)
    rule.position = Vector2(16.0, 250.0)
    rule.size = Vector2(CARD_ROW_W, 1.0)
    rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.add_child(rule)

    var low := VBoxContainer.new()
    low.name = "出击下段"
    low.mouse_filter = Control.MOUSE_FILTER_IGNORE
    low.position = Vector2(16.0, 258.0)
    low.size = Vector2(CARD_ROW_W, 120.0)
    low.add_theme_constant_override("separation", 6)
    card.add_child(low)
    _deploy_low = low
    _loadout_line = _card_line(low)
    var gear := _pbtn(low, "装 备 与 配 件", func() -> void:
        _refresh_loadout()
        _loadout_panel.visible = true)
    gear.size_flags_horizontal = Control.SIZE_FILL      # 卡里的按钮吃满行宽，不再是面板里的 330
    var replay := CheckButton.new()
    replay.text = "战术回放录制（默认关）"
    replay.name = "战局回放开关"
    Ui.ink(replay, Ui.S_TINY, Ui.MUTED)
    replay.button_pressed = Engine.get_meta("cqb_live_replay_enabled", false)
    replay.toggled.connect(func(enabled: bool) -> void: Engine.set_meta("cqb_live_replay_enabled", enabled))
    low.add_child(replay)


## 左卡里的一行摘要（左对齐、可折行；装备与生涯两行都是"提示"性质的次级信息）
func _card_line(parent: VBoxContainer, col := Color(0.50, 0.52, 0.42)) -> Label:
    var l := Label.new()
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    Ui.ink(l, Ui.S_TINY, col, false, 0)
    parent.add_child(l)
    return l


## 排版结算（等两帧后跑）：左卡高度吃住下段实际内容（折行数说不准），
## 速记卡顶到卡底 + 18px —— 档案卡抬头画在框外上方，这个间隙就是给它留的。
func _fit_left_column() -> void:
    if _select_card == null or _deploy_low == null or _tips_card == null:
        return
    var content_bottom := _deploy_low.position.y \
        + _deploy_low.get_combined_minimum_size().y + 14.0
    if content_bottom > _select_card.size.y:
        _select_card.size.y = content_bottom
    _tips_card.position.y = _select_card.position.y + _select_card.size.y + 18.0


# ============================================================
#  右栏：查阅（训练与教学 / 更多地图 / 档案与工具）
# ============================================================

func _build_rail() -> void:
    _rail_cap("训练与教学", 142.0)
    var train := _rail_col("训练入口", 162.0)
    _hide_on_modal.append(train)
    var train_btn := _rail_btn(train, "行动前训练 / 自由靶场", func() -> void:
        training_requested.emit())
    train_btn.tooltip_text = "可跳过 · 可重进 · 不计生涯"
    _rail_note(train, "可跳过 · 可重进 · 不计生涯")
    var help_col := _rail_col("操作说明入口", 232.0)
    _hide_on_modal.append(help_col)
    _rail_btn(help_col, "操 作 说 明", func() -> void: _help_panel.visible = true)

    # 2026-10-25 三新图转正：旅馆/商场已进地图行，北仓重置同理；右栏不再放单图入口，
    # 老图（夜栖旅舍/北仓/商场/旧切片）统一收进「经典地图」页。
    _rail_cap("更多地图", 300.0)
    var legacy := _rail_col("经典地图入口", 320.0)
    _hide_on_modal.append(legacy)
    _rail_btn(legacy, "经典地图 · 老图体验", func() -> void: legacy_maps_requested.emit())
    _rail_note(legacy, "夜栖旅舍 · 北仓 · 商场 · 旧切片")

    _rail_cap("档案与工具", 404.0)
    var labs := _rail_col("实验室入口", 424.0)
    _hide_on_modal.append(labs)
    _rail_btn(labs, "内容与实验室", func() -> void: labs_requested.emit())
    _rail_note(labs, "武器 · 人物 · 新地图 · 历史")
    var misc := _rail_col("查阅入口", 494.0)
    _hide_on_modal.append(misc)
    _rail_btn(misc, "战 功 与 称 号", func() -> void:
        _refresh_achievements()
        _ach_panel.visible = true)
    var lib := Ui.button(misc, "已保存回放", Ui.S_BODY)
    lib.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    lib.custom_minimum_size = Vector2(0, 44)
    lib.pressed.connect(func() -> void: replay_library_requested.emit())
    lib.name = "回放库入口"
    # 画质与性能：六档预设 + 每一项都能单独调（面板自带一层压暗，吃掉下面的点击）。
    var gfx := _rail_btn(misc, "画 质 与 性 能", func() -> void:
        if _graphics_panel != null:
            _graphics_panel.open_panel())
    gfx.name = "画质与性能入口"


# ============================================================
#  风格层：取景器 + 行动速记
# ============================================================

## 战术小贴士：每一条都是游戏里真有的机制（键位表 / 装备说明 / 队友指令里能查到），
## 不写空话。≤ 48 字，S_BODY 在 268px 宽里最多折 4 行，装得进 112px 的框。
const TIPS := [
    "门缝先开，闪光再进：点按 F 推开一条缝，再按 G 把闪光弹丢进去。",
    "举手的人别开枪：铐走比击毙值钱，过半才够格 S / A。",
    "手电是双刃剑：你照亮了路，也照亮了自己。",
    "抑制器把枪声压到「隔壁只当是关门」，代价是换弹慢 0.25 秒。",
    "F4 让队友就地占区，F1 召回跟随，H 让他去收俘。",
    "Q / E 侧倾探头：墙角后只露半个身子。",
    "落点附近有人质时，队友会拒绝投掷破片雷。",
    "队友倒地后按住 F 救起，流血倒计时就在左上角。",
    "夜视镜（I）不向敌人发光，手电会。",
    "蹲着按 F（C + F）可以低姿观察门缝。",
    "V 对着门是踹门，对着人是枪托。",
    "喊话招降（X）：先喊，再决定要不要开枪。",
]


## 取景器：四角括号 + 两侧刻度 + 顶部机位栏（REC 红点每秒闪、时钟走真实时间）
func _build_viewfinder() -> void:
    Ui.deco(_root, Ui.Deco.K_BRACKETS, Vector2.ZERO, Vector2.ZERO,
        {"pad": Vector2(14.0, 14.0), "arm": 30.0, "col": Color(Ui.AMBER, 0.55)}, true)
    Ui.deco(_root, Ui.Deco.K_RULER, Vector2.ZERO, Vector2.ZERO,
        {"col": Color(Ui.AMBER, 0.9)}, true)
    Ui.deco(_root, Ui.Deco.K_TOPBAR, Vector2(28.0, 14.0), Vector2(1224.0, 28.0),
        {"tag": "CAM-03", "tag2": "NVG READY", "col": Ui.AMBER})


## 左下「行动速记」卡：出击卡（y 170~550）下面那块地。
func _build_tips() -> void:
    var card := Control.new()
    card.name = "速记卡"
    card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.position = Vector2(CARD_X, 578.0)
    card.size = Vector2(300.0, 112.0)
    _root.add_child(card)
    _tips_card = card
    _hide_on_modal.append(card)
    Ui.deco(card, Ui.Deco.K_DOSSIER, Vector2.ZERO, card.size,
        {"fill": Color(0.03, 0.04, 0.06, 0.72), "tag": "FIELD NOTE", "tag2": "行动速记",
        "col": Color(Ui.AMBER, 0.9)})
    _tip_idx = randi() % TIPS.size()
    _tip_label = Ui.label(card, String(TIPS[_tip_idx]), Ui.S_BODY, Ui.INK,
        Vector2(16.0, 18.0), Vector2(268.0, 86.0))
    _tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    var timer := Timer.new()
    timer.wait_time = 7.5
    timer.autostart = true
    timer.timeout.connect(_next_tip)
    add_child(timer)


func _build_version() -> void:
    # 中列按钮下方的空地：左下角归速记卡 + 取景框角臂，版本号别再去挤。
    # 挪进中列后它落在了三块面板的开屏区里 —— 面板打开时必须让位（content_hub 的
    # 全菜单审计当场逮住：面板文字与版本号压叠 162px）。
    # 中列滚动口止于 y630；版本号独占下一行，不受入口数量/继续章节长度影响。
    var ver := Ui.label_c(_root, "开发版本 · Godot 4.7.2", Ui.S_TINY,
        Color(0.40, 0.42, 0.45), CX, 650.0, 320.0, 20.0)
    ver.name = "L:版本"
    _hide_on_modal.append(ver)


func _sel_arrow(parent: Control, text: String, cb: Callable) -> void:
    var b := Ui.button(parent, text, Ui.S_LEAD)
    b.custom_minimum_size = Vector2(36.0, 46.0)
    # 箭头键不吃 Ui.button 默认的 22px 左右内边距：留着它，两颗箭头 + 值行在 308 的行宽里
    # 放不下（总最小宽 324 > 308），HBox 溢出会把值标签挤偏 3px——audit 的偏心判据当场逮住。
    for state in ["normal", "hover", "pressed", "disabled"]:
        var sb := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
        if sb != null:
            sb.content_margin_left = 8.0
            sb.content_margin_right = 8.0
            b.add_theme_stylebox_override(state, sb)
    b.pressed.connect(cb)


## which: 0 地图 / 1 玩法 / 2 难度 / 3 时段。step: ±1。
## 2026-10-25 制作人指令：选地图和选玩法分开 —— 地图沿正位任务表走，
## 玩法沿「这张图在正位菜单提供的玩法」走（北仓重置/商场重制只有自家那一条）。
func _step_select(which: int, step: int) -> void:
    match which:
        0:
            # P1 主菜单聚焦：地图行沿首屏可见表循环（跳过 WIP 图，实验室仍可玩）。
            # 当前 mission 若是 WIP 图（读档/实验室进入），先夹到可见表最近一格再翻。
            var visible := Missions.menu_missions()
            var vi := visible.find(GameState.mission)
            if vi < 0:
                vi = 0
            GameState.mission = int(visible[posmod(vi + step, visible.size())])
            # 换图后当前玩法可能不在新图的玩法表里（如从别墅守点切到北仓重置）→ 夹回表内
            var ops := Scenarios.menu_ops(GameState.mission)
            if not ops.has(GameState.op):
                GameState.op = ops[0] if not ops.is_empty() else 0
            # 时段同理：停电档是别墅专属，切到别的图要夹回三档
            GameState.level_variant = mini(GameState.level_variant, GameState.variant_count() - 1)
        1:
            var ops2 := Scenarios.menu_ops(GameState.mission)
            if ops2.size() > 1:
                var idx := ops2.find(GameState.op)
                if idx < 0:
                    idx = 0
                GameState.op = ops2[posmod(idx + step, ops2.size())]
        2:
            GameState.difficulty = posmod(GameState.difficulty + step, GameState.DIFF_NAMES.size())
        3:
            GameState.level_variant = posmod(GameState.level_variant + step, GameState.variant_count())
    GameState.save_settings()
    _refresh_loadout()


func _refresh_select() -> void:
    if _sel_values.size() < 4:
        return
    _sel_values[0].text = Missions.menu_name_of(GameState.mission)
    _sel_values[1].text = Scenarios.op_display(GameState.mission, GameState.op)
    _sel_values[2].text = GameState.diff_name()
    _sel_values[3].text = GameState.variant_name()


func _sync_cards() -> void:
    var modal: bool = (_help_panel != null and _help_panel.visible) \
        or (_loadout_panel != null and _loadout_panel.visible) \
        or (_ach_panel != null and _ach_panel.visible)
    for c in _hide_on_modal:
        if c != null:
            (c as Control).visible = not modal


func _next_tip() -> void:
    if _tip_label == null or not is_instance_valid(_tip_label):
        return
    _tip_idx = (_tip_idx + 1) % TIPS.size()
    var tw := create_tween()
    tw.tween_property(_tip_label, "modulate:a", 0.0, 0.25)
    tw.tween_callback(func() -> void: _tip_label.text = String(TIPS[_tip_idx]))
    tw.tween_property(_tip_label, "modulate:a", 1.0, 0.35)


# ============================================================
#  操作说明：两列表格（键位 | 动作），不再用空格对齐
# ============================================================

const KEYS := [
    ["W A S D", "移动"],
    ["Shift / C / Space", "疾跑 / 蹲下 / 跳跃"],
    ["Q / E", "左右侧倾（探头射击）"],
    ["鼠标左键 / 右键", "开火 / 机瞄"],
    ["R / 1–3 / 4 / 滚轮", "换弹 / 切枪 / 匕首 / 切换"],
    ["G / B", "投掷闪光弹 / 破片手雷"],
    ["V", "枪托近战（对门 = 踹门）"],
    ["F（按住）", "开门 · 上铐 · 扶起人质 · 救起 · 拆弹"],
    ["X / T / I", "喊话招降 / 战术手电 / 被动夜视"],
    ["F1 / F2 / F4 / H", "队友：跟随 / 待命 / 就地占区 / 收俘"],
    ["F3 / F5", "帧时间读数表 / 敌人战术档"],
    ["Esc / F11", "暂停 / 全屏"],
]

const RULES := [
    "评分取决于 用时 · 命中率 · 受击 · 人质 · 逮捕与物证。",
    "敌人会巡逻、听声、包抄、找掩体，也会投降；夜间行动，手电是双刃剑。",
    "每局的目标与规矩以开局简报为准 —— 四张行动表各不相同。",
]


func _build_help() -> void:
    var v := _panel("操作说明面板", 740, 660, "OPERATIONS MANUAL", "SEC-01 · 操作")
    _help_panel = v.get_parent()
    _row(v, "操 作 说 明", Ui.S_TITLE, Ui.INK, true)
    _spacer(v, 6)

    var g := Ui.grid(2, Vector2(26, 5))
    g.add_theme_constant_override("v_separation", 5)
    v.add_child(g)
    for kv in KEYS:
        _grid_cell(g, String(kv[0]), Ui.S_BODY, Ui.GOLD, HORIZONTAL_ALIGNMENT_RIGHT,
            Control.SIZE_SHRINK_END)
        _grid_cell(g, String(kv[1]), Ui.S_BODY, Ui.INK, HORIZONTAL_ALIGNMENT_LEFT,
            Control.SIZE_SHRINK_BEGIN)

    _spacer(v, 10)
    for r in RULES:
        _grid_note(v, String(r))
    _spacer(v, 8)
    _pbtn(v, "关 闭", func() -> void: _help_panel.visible = false)


func _grid_cell(g: GridContainer, text: String, sz: int, col: Color,
        align: int, flag: int) -> void:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = align
    l.size_flags_horizontal = flag
    Ui.ink(l, sz, col, false, 0)
    g.add_child(l)


## 表下那条说明：整宽、折行，居中于 640
func _grid_note(v: VBoxContainer, text: String) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    Ui.ink(l, Ui.S_TINY, Ui.MUTED, false, 0)
    l.set_meta("cx", CX)
    v.add_child(l)
    return l

# ============================================================
#  装备与配件：两样东西都能改变这一局怎么打
#  行动 / 难度 / 时段的切换在主页左卡（出击配置），面板里不再重复三颗按钮
# ============================================================

func _build_loadout() -> void:
    var v := _panel("装备面板", 760, 620, "LOADOUT", "SEC-02 · 装备")
    _loadout_panel = v.get_parent()
    _row(v, "装 备 与 配 件", Ui.S_TITLE, Ui.INK, true)
    _grid_note(v, "全部枪械可直接选用；配置在行动开始时生效，配件解锁条件见下方。")

    _spacer(v, 4)
    # 两列：左边三个枪槽 + 手电，右边抑制器 / 瞄具两个开关。
    var cols := HBoxContainer.new()
    cols.name = "装备两列"
    cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
    cols.add_theme_constant_override("separation", 18)
    v.add_child(cols)
    var left := _subcol(cols, "枪槽")
    var right := _subcol(cols, "开关")

    # 三个槽各选一（键位仍是 1/2/3；加枪不改背包大小，改的是"每个槽装什么"）。
    # 点哪一格，右边的抑制器/瞄具开关就配哪把枪（D3 每枪配件）。
    for slot in WeaponData.SLOT_COUNT:
        var s := slot
        var b := _pbtn(left, "", func() -> void:
            _gear_slot = s
            GameState.cycle_gun(s)
            _refresh_loadout())
        _gun_btns.append(b)

    # D3 战术侧挂（手电）：per-gun，无解锁门槛（照明工具不是奖励）。
    _flash_btn = _pbtn(left, "", func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_flashlight(gid, not bool(att["flashlight"]))
        GameState.save_settings()
        _refresh_loadout())

    # 枪匠一期：弹匣/枪托两槽，循环切换（无解锁门槛）。
    _mag_btn = _pbtn(right, "", func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_mag(gid, {"std": "extended", "extended": "quick",
            "quick": "std"}[String(att["mag"])])
        GameState.save_settings()
        _refresh_loadout())
    _stock_btn = _pbtn(right, "", func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_stock(gid, {"std": "stable", "stable": "light",
            "light": "std"}[String(att["stock"])])
        GameState.save_settings()
        _refresh_loadout())

    _sup_btn = _pbtn(right, "", func() -> void:
        if not GameState.is_unlocked("suppressor"):
            return
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_suppressor(gid, not bool(att["suppressor"]))
        GameState.save_settings()
        _refresh_loadout())
    _optic_btn = _pbtn(right, "", func() -> void:
        if not GameState.is_unlocked("scope"):
            return
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_optic(gid, WeaponData.OPTIC_DOT if int(att["optic"]) == WeaponData.OPTIC_SCOPE else WeaponData.OPTIC_SCOPE)
        GameState.save_settings()
        _refresh_loadout())

    _spacer(v, 6)
    # 说明块：可滚动，所以再长也不会溢出面板
    _notes_rt = RichTextLabel.new()
    _notes_rt.name = "L:装备说明"
    _notes_rt.bbcode_enabled = false     # 这段是纯文本（里面有 ×0.72、+0.5°，别当标签解析）
    _notes_rt.scroll_active = true
    _notes_rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _notes_rt.custom_minimum_size = Vector2(660, 120)
    _notes_rt.add_theme_font_override("normal_font", Ui.FONT_REG)
    _notes_rt.add_theme_font_size_override("normal_font_size", Ui.S_TINY)
    _notes_rt.add_theme_color_override("default_color", Ui.MUTED)
    v.add_child(_notes_rt)

    _pbtn(v, "关 闭", func() -> void: _loadout_panel.visible = false)

# ============================================================
#  战功与称号：把成就目录摊开 —— 已达成的写"哪天拿的"，没达成的写"怎么才给"
# ============================================================
#
# 只读 `GameState.career`，不写、不判、不碰装备解锁门槛与分数线（成就纯荣誉，这是制作人 2026-10-09 定过的）
# 未达成的条目也把判据原话写在牌位上：让玩家不用先猜有个隐藏条件、再在菜单里纳闷。

func _build_achievements() -> void:
    var v := _panel("战功面板", 760, 620, "SERVICE RECORD", "SEC-03 · 战功")
    _ach_panel = v.get_parent()
    _row(v, "战 功 与 称 号", Ui.S_TITLE, Ui.INK, true)
    _ach_head = _grid_note(v, "")
    _ach_head.add_theme_color_override("font_color", Color(0.62, 0.60, 0.44))
    _ach_head.set_meta("cx", CX)

    var sc := ScrollContainer.new()
    sc.name = "成就滚动"
    sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
    sc.custom_minimum_size = Vector2(0, 400)
    v.add_child(sc)

    _ach_rt = RichTextLabel.new()
    _ach_rt.name = "L:成就目录"
    _ach_rt.bbcode_enabled = true
    _ach_rt.fit_content = true          # 由内容决定高度，ScrollContainer 才有得滚
    _ach_rt.scroll_active = false
    _ach_rt.custom_minimum_size = Vector2(680, 0)
    _ach_rt.add_theme_font_override("normal_font", Ui.FONT_REG)
    _ach_rt.add_theme_font_size_override("normal_font_size", Ui.S_BODY)
    _ach_rt.add_theme_color_override("default_color", Ui.MUTED)
    sc.add_child(_ach_rt)

    _pbtn(v, "关 闭", func() -> void: _ach_panel.visible = false)


## 每次打开重画一遍：档案在结算时就变了，菜单不重开也要看得见新牌
func _refresh_achievements() -> void:
    var career: Dictionary = GameState.career
    var done: Dictionary = career.get("ach", {})
    var of := int(career.get("ach_of", Ach.total_count()))
    _ach_head.text = "已达成 %d / %d　·　称号：%s" % [done.size(), of, Ach.title_of(career)]

    var body: Array[String] = []
    for line in Ach.gallery_lines(career):
        var s := String(line)
        if s.strip_edges() == "":
            body.append("")
        elif s.begins_with("——"):
            body.append("[color=#8a93a6]%s[/color]" % s)
        elif s.contains("〔耻辱柱〕"):
            # 黑底白字的那一类：白到发冷，跟金牌一眼分得开
            body.append("[color=#e9edf2]%s[/color]" % s)
        elif s.begins_with("■"):
            body.append("[color=#d8c07a]%s[/color]" % s)
        else:
            body.append("[color=#767d8b]%s[/color]" % s)
    _ach_rt.text = "\n".join(body)


## 面板里那段「拿到了什么 / 付出了什么」——数字直接从 SoundBus 读，不写死
## 分隔规矩（全场统一）：全角空格「　」分**标签与值**，「 · 」分**句内子句**。
func _loadout_notes_text() -> String:
    var l: Array[String] = []
    var r := SoundBus.radius_of(SoundBus.GUNSHOT)
    var s := SoundBus.radius_of(SoundBus.GUNSHOT_SUPPRESSED)
    if GameState.suppressor:
        l.append("抑制器　枪声半径 %dm → %dm：降低枪声传播范围" % [r, s])
        l.append("　　　　代价　枪管变长：腰射散布 +0.5°，换弹 +0.25s")
    else:
        l.append("抑制器　未装：步枪 / 手枪枪声 %dm，声音传播范围较大" % r)
        l.append("　　　　好处　手感不变，破门霰弹枪本来也不给装")
    if GameState.optic == WeaponData.OPTIC_SCOPE:
        l.append("三倍镜　机瞄视场 ×0.72、瞄准散布 ×0.7：提高远距离瞄准精度")
        l.append("　　　　代价　视场变窄，腰射散布 +0.4°")
    else:
        l.append("红点　视场较宽，适合近距离观察与瞄准")
    l.append("M870 破门霰弹枪不能装抑制器 —— 它要的就是那一声响。")
    # 没解锁的东西把"怎么才给"写在这儿：按钮上只留状态，门槛原话在这块里查。
    # 只列**表里真写了门槛**的：默认就有的枪没有 need，硬打一行会留一个光秃秃的冒号。
    for id in ["suppressor", "scope"]:
        if not GameState.is_unlocked(id) and GameState.unlock_hint(id) != "":
            l.append("未解锁 · %s：%s" % ["抑制器" if id == "suppressor" else "瞄具",
                GameState.unlock_hint(id)])
    l.append("难度　%s" % _diff_notes_text())
    l.append("行动 · 难度 · 时段　在主界面左侧「出击配置」卡上切换，开局生效。")
    l.append("武器　1–3 为枪械槽，4 为匕首；全部枪械可直接选用。")
    return "\n".join(l)


## 难度那行的数字全部从 DIFF_PLAN 读，绝不在 UI 里再抄一份数值表
func _diff_notes_text() -> String:
    var d := GameState.diff_cfg()
    if GameState.mission==3 and not "--legacy-mall" in OS.get_cmdline_user_args():
        return "%d 名嫌犯 · 四层证物撤离 · 敌方血量 ×%.2f、伤害 ×%.2f、散布 ×%.2f、开火间隔 ×%.2f" % [
            int(d.enemies),float(d.hp),float(d.dmg),float(d.spread),float(d.rate)]
    var base := "%d 名嫌犯（%d 狙击 + %d 冲锋）· 敌方血量 ×%.2f、伤害 ×%.2f、散布 ×%.2f、开火间隔 ×%.2f" % [
        int(d["enemies"]), int(d["marksmen"]), int(d["rush"]),
        float(d["hp"]), float(d["dmg"]), float(d["spread"]), float(d["rate"])]
    # 噩梦档的规则变化必须写在脸上：人质看守/处决是新玩法规则，不是数值，
    # 玩家在开局前就该知道"这个难度的人质不是跪着等救的"
    if bool(d.get("vigilant", false)):
        base += "。全员警戒：掩体戒备、闻声锁枪口、守区成组。人质由看守挟持在门后，开门对视 1.5 秒内不解决看守人质就会被处决；他们也会朝你扔闪光"
    return base


## 三个选枪按钮的文案：只报"这一槽现在是谁 + 下一把还差什么"，门槛原话在下面的说明块里
func _refresh_gun_buttons() -> void:
    var labels := ["主武器", "破门", "副武器"]
    for i in _gun_btns.size():
        var b := _gun_btns[i]
        var cur := GameState.gun_id(i)
        var choices := GameState.gun_choices(i)
        b.text = "%s　%s（点击切换）" % [labels[i], WeaponData.make(cur).display_name]
        b.disabled = choices.size() <= 1


func _refresh_loadout() -> void:
    # 解锁没到手时按钮是灰的，门槛写在下面的说明块里：
    # 玩家不需要先猜到有个隐藏门槛，再在菜单里纳闷为什么按了没反应
    var sup_ok := GameState.is_unlocked("suppressor")
    var scope_ok := GameState.is_unlocked("scope")
    # 适用性同解锁一样上按钮：这把枪装不上就置灰并写明（唯一真值在 WeaponData），
    # 不再出现「菜单显示已装、三倍镜，实战被静默丢弃」的两张皮（P4-2 F4）。
    var gear_id: String = GameState.gun_id(_gear_slot)
    var sup_fits := WeaponData.suppressor_ok(gear_id)
    var optic_fixed := WeaponData.fixed_optic_of(gear_id)
    _sup_btn.disabled = not sup_ok or not sup_fits
    _optic_btn.disabled = not scope_ok or optic_fixed
    # 抑制器/瞄具开关是「当前选中那把枪」的（D3 每枪配件）：标签带枪名，配哪把一眼可见
    var gear_gun: String = GameState.gun_display_name(_gear_slot)
    var gear_att: Dictionary = GameState.attachments_for(gear_id)
    _sup_btn.text = ("抑制器·%s　已装" % gear_gun if bool(gear_att["suppressor"]) else "抑制器·%s　未装" % gear_gun) \
        if sup_ok and sup_fits else ("抑制器·%s　装不上" % gear_gun if sup_ok else "抑制器　未解锁")
    _optic_btn.text = ("瞄具·%s　三倍镜" % gear_gun if int(gear_att["optic"]) == WeaponData.OPTIC_SCOPE else "瞄具·%s　红点" % gear_gun) \
        if scope_ok and not optic_fixed else ("瞄具·%s　固定红点" % gear_gun if scope_ok else "瞄具　未解锁")
    _flash_btn.text = "战术手电·%s　已装" % gear_gun if bool(gear_att["flashlight"]) else "战术手电·%s　未装" % gear_gun
    _mag_btn.text = "弹匣·%s　%s" % [gear_gun,
        {"std": "标准", "extended": "扩容", "quick": "快拔"}.get(String(gear_att.get("mag", "std")), "标准")]
    _stock_btn.text = "枪托·%s　%s" % [gear_gun,
        {"std": "标准", "stable": "稳定", "light": "轻量"}.get(String(gear_att.get("stock", "std")), "标准")]
    # 三个槽：当前这把 + 下一把没打出来时提示去说明块看门槛。
    # 只有一把可用时按钮置灰 —— 按了没反应比按得动却转不动诚实。
    _refresh_gun_buttons()
    _refresh_select()
    _notes_rt.text = _loadout_notes_text()
    # 装备行按 per-gun 真相说：三把都装才写「抑制器」，有人没装写「部分枪抑制器」
    var sup_all := true
    var sup_any := false
    for s in WeaponData.SLOT_COUNT:
        var a: Dictionary = GameState.attachments_for(GameState.gun_id(s))
        if bool(a["suppressor"]):
            sup_any = true
        else:
            sup_all = false
    _loadout_line.text = "装备：%s · %s · %s" % [
        "抑制器" if sup_all else ("部分枪抑制器" if sup_any else "无抑制器"),
        "三倍镜" if int(GameState.attachments_for(GameState.gun_id(0))["optic"]) == WeaponData.OPTIC_SCOPE else "红点",
        GameState.diff_name()]
    _career_line.text = GameState.career_text()
