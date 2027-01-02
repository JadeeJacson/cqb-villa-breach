class_name MainMenu
extends CanvasLayer
## 主菜单 · 方向 C（电影感，2026-12-07 制作人拍板）。
##
## 版式三段：
##   左列  —— 抬头 / 游戏名 / 副题 / 主行动（全场唯一一颗实心琥珀）+ 三种开法
##            （单人 / 双人小队 / 每日挑战），再一道「其他模式」抬头带出另外两套玩法；
##   右卡  —— 出击配置（地图 / 玩法 / 难度 / 环境）+ 装备摘要 + 装备抽屉入口 + 回放录制；
##   底行  —— 查阅与设置入口（训练 / 说明 / 经典地图 / 实验室 / 战功 / 回放 / 画质 / 退出）。
## 三块面板（操作说明 / 装备与配件 / 战功与称号）不再居中弹窗，改成右侧抽屉：
## 左列在抽屉打开时仍然看得见、点得到，所以不必整屏让位——只有右卡与底行会被抽屉盖住，
## 它们仍然照旧让位（tests/mall_reset/menu_entry.gd 与 tests/content_hub/verify.gd 钉这条）。
##
## 样式全部出自 res://ui/theme.tres（tools/ui/build_theme.gd 生成），本文件只选变体、不抄样式。
## 排版判据仍在 ui_kit.audit：撑破 / 出屏 / 偏心 / 压叠。

const Ach := preload("res://scripts/core/achievements.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
const Motion := preload("res://scripts/ui/ui_motion.gd")
## 画质与性能面板（与暂停菜单共用同一份实现）
const MasterMute := preload("res://scripts/ui/master_mute_control.gd")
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

## 主页「出击配置」要直接走行动表（与 GameState.cycle_scenario 同一张表、同一套回落规则）
const Scenarios := preload("res://scripts/world/scenarios.gd")
const Missions := preload("res://scripts/world/missions.gd")

# ---- 左列 ----
const COL_X := 84.0          # 左列左缘：抬头、游戏名、条目、底行全部对齐这一根
const COL_W := 420.0         # 主行动与条目的宽（按钮同宽同左缘，audit 钉这条）
const ITEM_H := 46.0
const ITEM_STEP := 52.0
const ITEM_Y := 312.0

# ---- 右卡 ----
const CARD_X := 836.0
const CARD_Y := 182.0
const CARD_W := 360.0
const CARD_H := 381.0
const CARD_PAD := 30.0       # theme.tres 里 PanelContainer 的左右内边距
const ROW_CAP_W := 52.0
const ROW_ARROW_W := 30.0
const ROW_SEP := 2
## 配置值那一格的中心（绝对坐标）：audit 的偏心判据靠它，theme 的内边距改了这行必须跟着改
const ROW_VALUE_CX := CARD_X + CARD_PAD + ROW_CAP_W + ROW_SEP + ROW_ARROW_W + ROW_SEP \
        + (CARD_W - CARD_PAD * 2.0 - ROW_CAP_W - (ROW_ARROW_W + ROW_SEP) * 2.0) * 0.5

# ---- 底行 ----
const LINK_Y := 610.0
const LINK_SEP := 22

# ---- 抽屉 ----
const DRAWER_X := 640.0
const DRAWER_W := 640.0

var _root: Control
var _help_panel: Control
var _loadout_panel: Control
var _ach_panel: Control
## 画质与性能面板：自带的 CanvasLayer，压在菜单之上（layer 50）
var _graphics_entry: Button
var _mute_entry: Button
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
var _gear_cap: Label
var _loadout_line: Label
var _career_line: Label
## 底行那条行动速记：定时换一条战术小贴士
var _tip_label: Label
var _tip_idx := 0
var _tip_timer: Timer
## 回放录制开关（文本开关：关 / 开）
var _replay_btn: Button
var _daily_btn: Button
## 右「出击配置」卡：地图 / 玩法 / 难度 / 环境四行，主页直接点，不用钻装备面板
var _select_card: Control
var _sel_values: Array[Label] = []      # 0 地图 1 玩法 2 难度 3 环境
## 面板打开时整块让位的区块（右卡 / 底行 / 底部三行）
var _hide_on_modal: Array[Control] = []
## _drawer() 刚建好的那块面板（它返回的是正文 VBox，面板本身记在这儿）
var _last_drawer: Control


func _ready() -> void:
    layer = 20
    _root = Control.new()
    _root.set_anchors_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)

    # 背景只压左侧：3D 室内留在右边看得见，这是电影感版式的全部前提。
    Ui.scrim(_root, true, 0.94, 0.80)

    _build_title()
    _build_menu()
    _build_deploy_card()
    _build_links()
    _build_footer()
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
    for panel in [_help_panel, _loadout_panel, _ach_panel]:
        (panel as Control).visibility_changed.connect(_sync_cards)
    _graphics_panel.visibility_changed.connect(_sync_cards)
    _tdm_panel.visibility_changed.connect(_sync_cards)
    _sync_cards()
    GameState.ui_motion_changed.connect(_sync_motion)
    _sync_motion(GameState.ui_reduced_motion)
    _play_entrance()


# ============================================================
#  动效
# ============================================================

## 进场：整页从黑里按块浮出来。
## **只动不透明度**——位置尺寸一个字不动，所以 audit 的四条判据、
## 「左缘对齐 84」「同宽」这些契约全都量不到变化，也不会因为动画中途被量而翻脸。
func _sync_motion(reduced: bool) -> void:
    if reduced:
        Motion.settle(self)
        _tip_timer.stop()
    elif _tip_timer.is_stopped():
        _tip_timer.start()


func _play_entrance() -> void:
    var blocks: Array[Control] = []
    for child in _root.get_children():
        var c := child as Control
        # 压暗层必须一直在：它闪一下，右边那半个 3D 室内就漏出来了。
        if c == null or not c.visible or c.name == &"压暗":
            continue
        blocks.append(c)
    for i in blocks.size():
        var c := blocks[i]
        c.modulate.a = 0.0
        var tw := create_tween()
        tw.tween_interval(0.045 * float(i))
        tw.tween_property(c, "modulate:a", 1.0, 0.30) \
            .set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        Motion.track(self, tw)


## 悬停高亮淡入：主题里的 hover 是「啪」地换一块底色，这里给每颗按钮一份自己的
## hover 样式盒，从全透明推到主题那个值（0.12s）。同样不碰几何。
func _hover_fade(b: Button) -> void:
    var src := b.get_theme_stylebox("hover") as StyleBoxFlat
    if src == null or src.bg_color.a <= 0.0:
        return
    var sb := src.duplicate() as StyleBoxFlat
    var target := sb.bg_color.a
    sb.bg_color.a = 0.0
    b.add_theme_stylebox_override("hover", sb)
    b.mouse_entered.connect(func() -> void:
        sb.bg_color.a = 0.0
        var tw := create_tween()
        tw.tween_property(sb, "bg_color:a", target, 0.12) \
            .set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        Motion.track(self, tw))


# ============================================================
#  摆位帮手
# ============================================================

## 绝对摆位的主题变体标签（不进容器时用）。居中必须把 cx 传进来。
func _tl(text: String, variation: StringName, pos: Vector2, box: Vector2,
        align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    return Ui.tlabel(_root, text, variation, pos, box, align)


## 容器里的主题变体标签（位置交给容器，宽度吃满）。
func _tl_in(parent: Control, text: String, variation: StringName,
        align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(12).replace("\n", "⏎")
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.text = text
    l.theme_type_variation = variation
    l.horizontal_alignment = align
    parent.add_child(l)
    Ui.pair_font(l, variation)
    return l


func _vbox(parent: Control, name: String, sep: int) -> VBoxContainer:
    var v := VBoxContainer.new()
    v.name = name
    v.mouse_filter = Control.MOUSE_FILTER_IGNORE
    v.add_theme_constant_override("separation", sep)
    parent.add_child(v)
    return v


func _rule(parent: Control) -> ColorRect:
    var r := ColorRect.new()
    r.name = "分隔线"
    r.color = Color(1.0, 1.0, 1.0, 0.10)
    r.custom_minimum_size = Vector2(0, 1)
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(r)
    return r


## 底行的一颗链接
func _link(parent: Control, text: String, cb: Callable, tip := "") -> Button:
    var b := Ui.button(parent, text, -1, &"LinkItem")
    b.pressed.connect(cb)
    if tip != "":
        b.tooltip_text = tip
    return b


# ============================================================
#  标题
# ============================================================

func _build_title() -> void:
    _tl("夜间清房 · 交战规则 · 物证", &"HeaderLabel", Vector2(COL_X, 56), Vector2(COL_W, 22))
    _tl(Ui.GAME_TITLE, &"HeroLabel", Vector2(COL_X, 84), Vector2(COL_W, 96))
    _tl(Ui.GAME_TITLE_LATIN, &"SubtitleLabel", Vector2(COL_X, 180), Vector2(COL_W, 36))
    # 《零号频道》通关角标（M3，只读）：读本模式独立存档的 ending 字段，
    # 无通关记录就不占这一行；与主线生涯/存档互不相干。
    var cz_ending := HorrorSave.ending_of(HorrorSave.read_save())
    if cz_ending != "":
        _tl("零号频道 · 已通关 · 结局：" + ("断电" if cz_ending == "cut" else "播出"),
            &"GoldLabel", Vector2(COL_X, 214), Vector2(COL_W, 22))

# ============================================================
#  左列：主行动 + 开局条目
# ============================================================

func _build_menu() -> void:
    var box := _vbox(_root, "按钮列", 0)
    box.position = Vector2(COL_X, ITEM_Y - 80.0)
    box.size = Vector2(COL_W, 320.0)

    var start := Ui.button(box, "单人行动", -1, &"PrimaryButton")
    start.custom_minimum_size = Vector2(COL_W, 64)
    start.alignment = HORIZONTAL_ALIGNMENT_LEFT
    _hover_fade(start)
    start.pressed.connect(func() -> void:
        GameState.with_buddy = false
        start_requested.emit(false))

    _item(box, "双人小队 · AI 队友", func() -> void:
        GameState.with_buddy = true
        start_requested.emit(false))

    _daily_btn = _item(box, "每日挑战", func() -> void:
        if Missions.allows_daily(GameState.mission):
            start_requested.emit(true))

    # 上面三条是同一场行动的几种开法，下面两条是另外两套玩法（各自的场景、存档与生涯）。
    # 平铺成一根列表时玩家分不出这两类，所以中间插一道分组抬头。
    _section(box, "其他模式")

    var tdm := _item(box, "团队死斗 · 5v5", func() -> void:
        if _tdm_panel != null:
            _tdm_panel.open_panel())
    tdm.tooltip_text = "正式模式 · 本人 + 4 AI 对 5 AI · 四张竞技场 · 六种玩法含双包点爆破与个人战（试水·固定双环旅馆） · 独立生涯"

    # 《零号频道》独立模式入口（2026-11-05 M2；M3 加继续语义）：新增按钮进
    # 独立场景，不改默认出击配置/存档；horror 场景内 Esc 走它自己的返回路径。
    # M3：本模式独立存档（HorrorSave，user://channel_zero_save.json）里有
    # 进行中快照时，按钮变「继续·第X章」，按下时先立一次性继续意图
    # （mode 启动时消费它才恢复，平时跑场景不受旧档影响）。
    var cz_progress := HorrorSave.progress_of(HorrorSave.read_save())
    var cz_text := "零号频道 · 深夜电视台"
    if not cz_progress.is_empty():
        cz_text = "零号频道 · 继续 · " + _cz_chapter_title(String(cz_progress.get("chapter", "")))
    var cz := _item(box, cz_text, func() -> void:
        if not HorrorSave.progress_of(HorrorSave.read_save()).is_empty():
            HorrorSave.request_continue()
        channel_zero_requested.emit())
    cz.tooltip_text = "单楼恐怖线性 · 独立模式（WIP）"


## 分组抬头：一截留白 + 一行琥珀小字（HeaderLabel 就是干这个的）。
func _section(parent: Control, text: String) -> void:
    var gap := Control.new()
    gap.name = "分组留白"
    gap.custom_minimum_size = Vector2(COL_W, 22.0)
    gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(gap)
    var cap := _tl_in(parent, text, &"HeaderLabel")
    cap.custom_minimum_size = Vector2(COL_W, 24.0)


func _item(parent: Control, text: String, cb: Callable) -> Button:
    var b := Ui.button(parent, text, -1, &"MenuItem")
    b.custom_minimum_size = Vector2(COL_W, ITEM_H)
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    _hover_fade(b)
    b.pressed.connect(cb)
    return b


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


# ============================================================
#  右卡：出击配置（地图 / 玩法 / 难度 / 环境 + 装备摘要 + 回放录制）
#  2026-10-25 制作人指令：选地图和选玩法分开 —— 各占一行，各自翻。
# ============================================================

func _build_deploy_card() -> void:
    var card := PanelContainer.new()
    card.name = "出击卡"
    card.position = Vector2(CARD_X, CARD_Y)
    card.size = Vector2(CARD_W, CARD_H)
    _root.add_child(card)
    _select_card = card
    _hide_on_modal.append(card)

    var v := _vbox(card, "出击内容", 8)
    _tl_in(v, "出击配置", &"HeaderLabel")
    _rule(v)

    var rows := _vbox(v, "选择行", 6)
    var titles := ["地图", "玩法", "难度", "环境"]
    for i in 4:
        var which := i
        var row := HBoxContainer.new()
        row.name = "选择行%d" % i
        row.mouse_filter = Control.MOUSE_FILTER_IGNORE
        row.add_theme_constant_override("separation", ROW_SEP)
        row.custom_minimum_size = Vector2(0, 34)
        rows.add_child(row)

        var cap := _tl_in(row, String(titles[i]), &"MutedLabel")
        cap.custom_minimum_size = Vector2(ROW_CAP_W, 34)
        cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

        row.add_child(_arrow("‹", func() -> void: _step_select(which, -1)))

        var val := _tl_in(row, "", &"ValueLabel", HORIZONTAL_ALIGNMENT_CENTER)
        val.name = "L:选择值%d" % i
        val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        val.custom_minimum_size = Vector2(0, 34)
        val.clip_text = true
        val.set_meta("cx", ROW_VALUE_CX)
        _sel_values.append(val)

        row.add_child(_arrow("›", func() -> void: _step_select(which, 1)))

    _rule(v)
    _loadout_line = _tl_in(v, "", &"DimLabel")
    _loadout_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

    var gear := Ui.button(v, "装备与配件", -1, &"PanelButton")
    gear.custom_minimum_size = Vector2(0, 46)
    gear.pressed.connect(func() -> void:
        _refresh_loadout()
        _loadout_panel.visible = true)

    _replay_btn = Ui.button(v, "", -1, &"PanelButton")
    _replay_btn.custom_minimum_size = Vector2(0, 46)
    _replay_btn.pressed.connect(func() -> void:
        var on := not bool(Engine.get_meta("cqb_live_replay_enabled", false))
        Engine.set_meta("cqb_live_replay_enabled", on)
        _refresh_replay())
    _refresh_replay()


func _arrow(text: String, cb: Callable) -> Button:
    var b := Button.new()
    b.name = "B:箭头" + text
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    b.theme_type_variation = &"ConfigArrow"
    b.custom_minimum_size = Vector2(ROW_ARROW_W, 34)
    _hover_fade(b)
    b.pressed.connect(cb)
    return b


func _refresh_replay() -> void:
    if _replay_btn == null:
        return
    _replay_btn.disabled = not Missions.allows_replay(GameState.mission)
    if _replay_btn.disabled:
        _replay_btn.text = "战术回放　此图暂不支持"
        return
    _replay_btn.text = "战术回放录制　%s" % (
        "开" if bool(Engine.get_meta("cqb_live_replay_enabled", false)) else "关")


# ============================================================
#  底行：查阅与设置
# ============================================================

func _build_links() -> void:
    var row := HBoxContainer.new()
    row.name = "查阅入口"
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.position = Vector2(COL_X, LINK_Y)
    row.add_theme_constant_override("separation", LINK_SEP)
    _root.add_child(row)
    _hide_on_modal.append(row)

    _link(row, "训练靶场", func() -> void: training_requested.emit(),
        "行动前训练 / 自由靶场 · 可跳过 · 可重进 · 不计生涯")
    _link(row, "操作说明", func() -> void: _help_panel.visible = true)
    _link(row, "经典地图", func() -> void: legacy_maps_requested.emit(),
        "夜栖旅舍 · 北仓旧版 · 商场旧版 · 别墅旧切片")
    # 这颗被 tests/content_hub/verify.gd 按名字取（get_node("实验室入口").get_child(0)），
    # 所以单独套一层容器；它自己也进让位表，测试读的是节点自己的 visible。
    var labs_box := HBoxContainer.new()
    labs_box.name = "实验室入口"
    labs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_child(labs_box)
    _hide_on_modal.append(labs_box)
    var content_entry:=_link(labs_box, "内容与实验室", func() -> void: labs_requested.emit(),
        "武器 · 人物 · 新地图 · 历史")
    _link(row, "战功与称号", func() -> void:
        _refresh_achievements()
        _ach_panel.visible = true)
    _link(row, "已保存回放", func() -> void: replay_library_requested.emit())
    _graphics_entry = _link(row, "画质与性能", func() -> void:
        if _graphics_panel != null:
            _graphics_panel.open_panel())
    GraphicsPanel.Keyboard.enable(_graphics_entry)
    _mute_entry = MasterMute.add_to(_root,_graphics_entry)
    # Preserve the established first Tab and audio switch, then offer content
    # browsing without forcing players to reach for the mouse.
    GraphicsPanel.Keyboard.enable(content_entry)
    _mute_entry.focus_next=_mute_entry.get_path_to(content_entry)
    content_entry.focus_previous=content_entry.get_path_to(_mute_entry)
    content_entry.focus_next=content_entry.get_path_to(_graphics_entry)
    _graphics_entry.focus_previous=_graphics_entry.get_path_to(content_entry)
    _link(row, "退出", func() -> void: quit_requested.emit())


# ============================================================
#  底栏：生涯一行 + 行动速记 + 版本
# ============================================================

## 战术小贴士：每一条都是游戏里真有的机制（键位表 / 装备说明 / 队友指令里能查到），不写空话。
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


func _build_footer() -> void:
    _career_line = _tl("", &"MutedLabel", Vector2(COL_X, 652), Vector2(CARD_X - COL_X, 22))
    _career_line.name = "L:生涯"
    _hide_on_modal.append(_career_line)

    var ver := _tl(Ui.GAME_TITLE + " · 开发版本 · Godot 4.7.2", &"DimLabel",
        Vector2(CARD_X, 652), Vector2(CARD_X + CARD_W - CARD_X, 22),
        HORIZONTAL_ALIGNMENT_RIGHT)
    ver.name = "L:版本"
    _hide_on_modal.append(ver)

    _tip_idx = randi() % TIPS.size()
    _tip_label = _tl(String(TIPS[_tip_idx]), &"DimLabel",
        Vector2(COL_X, 678), Vector2(CARD_X + CARD_W - COL_X, 22))
    _hide_on_modal.append(_tip_label)
    var timer := Timer.new()
    timer.wait_time = 7.5
    timer.autostart = not GameState.ui_reduced_motion
    _tip_timer = timer
    timer.timeout.connect(_next_tip)
    add_child(timer)


## which: 0 地图 / 1 玩法 / 2 难度 / 3 环境。step: ±1。
## 2026-10-25 制作人指令：选地图和选玩法分开 —— 地图沿正位任务表走，
## 玩法沿「这张图在正位菜单提供的玩法」走（北仓 / 商场只有自家那一条）。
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
            # 换图后当前玩法可能不在新图的玩法表里（如从别墅守点切到北仓）→ 夹回表内
            var ops := Scenarios.menu_ops(GameState.mission)
            if not ops.has(GameState.op):
                GameState.op = ops[0] if not ops.is_empty() else 0
            # 环境同理：停电档是别墅专属，切到别的图要夹回三档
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


func _input(event: InputEvent) -> void:
    if not GraphicsPanel.Keyboard.is_navigation_tab(event):
        return
    if not visible or _graphics_panel == null or _graphics_panel.visible:
        return
    if (_tdm_panel != null and _tdm_panel.visible) or (_help_panel != null and _help_panel.visible) or (_loadout_panel != null and _loadout_panel.visible) or (_ach_panel != null and _ach_panel.visible):
        return
    GraphicsPanel.Keyboard.start_from_tab(_graphics_entry)


func _refresh_select() -> void:
    if _sel_values.size() < 4:
        return
    var id := GameState.mission
    var ops := Scenarios.menu_ops(id)
    if not ops.has(GameState.op) and not ops.is_empty():
        GameState.op = ops[0]
    _refresh_replay()
    var today := Time.get_date_string_from_system()
    var best := String(GameState.best_scores.get(today, ""))
    _daily_btn.disabled = not Missions.allows_daily(id)
    _daily_btn.tooltip_text = "每日挑战 · %s　·　固定种子" % today
    if _daily_btn.disabled:
        _daily_btn.text = "每日挑战 · 暂不可用"
        _daily_btn.tooltip_text = "封存行动试运行期间不计每日成绩"
    elif not Missions.runtime_scene(id).is_empty():
        _daily_btn.text = "每日挑战 · 独立记录"
    else:
        _daily_btn.text = "每日挑战" + ("　·　今日最佳 %s" % best if best != "" else "")
    _sel_values[0].text = Missions.name_of(GameState.mission)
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
    if _mute_entry:
        _mute_entry.visible = not modal and (_graphics_panel == null or not _graphics_panel.visible) \
            and (_tdm_panel == null or not _tdm_panel.visible)


func _next_tip() -> void:
    if GameState.ui_reduced_motion or _tip_label == null or not is_instance_valid(_tip_label):
        return
    _tip_idx = (_tip_idx + 1) % TIPS.size()
    var tw := create_tween()
    tw.tween_property(_tip_label, "modulate:a", 0.0, 0.25)
    tw.tween_callback(func() -> void: _tip_label.text = String(TIPS[_tip_idx]))
    tw.tween_property(_tip_label, "modulate:a", 1.0, 0.35)
    Motion.track(self, tw)


# ============================================================
#  抽屉：三块面板共用一个壳
# ============================================================

func _drawer(node_name: String, title: String) -> VBoxContainer:
    var p := PanelContainer.new()
    p.name = node_name
    p.add_theme_stylebox_override("panel", Ui.drawer_style())
    p.position = Vector2(DRAWER_X, 0.0)
    p.size = Vector2(DRAWER_W, Ui.FRAME.y)
    p.visible = false
    _root.add_child(p)
    _last_drawer = p
    var v := _vbox(p, node_name + "/内容", 8)
    var head := HBoxContainer.new()
    head.name = "抬头"
    head.mouse_filter = Control.MOUSE_FILTER_IGNORE
    v.add_child(head)
    var t := _tl_in(head, title, &"TitleLabel")
    t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var close := Ui.button(head, "关闭", -1, &"LinkItem")
    close.custom_minimum_size = Vector2(72, 36)
    close.pressed.connect(func() -> void: p.visible = false)
    _rule(v)
    # 正文整块进滚动口：文案再长（装备说明那一大段、成就目录四十多条）也只会滚，
    # 不会把内容顶出抽屉底 —— 抽屉是固定 720 高的，溢出的部分玩家根本看不见。
    var sc := ScrollContainer.new()
    sc.name = "正文滚动"
    sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
    sc.custom_minimum_size = Vector2(0, 400)
    v.add_child(sc)
    var body := _vbox(sc, node_name + "/正文", 8)
    body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return body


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
    var v := _drawer("操作说明面板", "操作说明")
    _help_panel = _last_drawer

    var g := Ui.grid(2, Vector2(26, 6))
    g.name = "键位表"
    v.add_child(g)
    for kv in KEYS:
        _grid_cell(g, String(kv[0]), Ui.S_BODY, Ui.GOLD, HORIZONTAL_ALIGNMENT_RIGHT,
            Control.SIZE_SHRINK_END)
        _grid_cell(g, String(kv[1]), Ui.S_BODY, Ui.INK, HORIZONTAL_ALIGNMENT_LEFT,
            Control.SIZE_SHRINK_BEGIN)

    _rule(v)
    for r in RULES:
        var l := _tl_in(v, String(r), &"MutedLabel")
        l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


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


# ============================================================
#  装备与配件：两样东西都能改变这一局怎么打
#  地图 / 玩法 / 难度 / 环境的切换在主页右卡（出击配置），抽屉里不再重复
# ============================================================

func _build_loadout() -> void:
    var v := _drawer("装备面板", "装备与配件")
    _loadout_panel = _last_drawer

    var note := _tl_in(v, "全部枪械可直接选用；配置在行动开始时生效，配件解锁条件见下方。",
        &"MutedLabel")
    note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

    # 三个槽各选一（键位仍是 1/2/3；加枪不改背包大小，改的是"每个槽装什么"）。
    # 点哪一格，下面那组配件开关就配哪把枪（D3 每枪配件）。
    for slot in WeaponData.SLOT_COUNT:
        var s := slot
        var b := _gear_button(v, func() -> void:
            _gear_slot = s
            GameState.cycle_gun(s)
            _refresh_loadout())
        _gun_btns.append(b)

    _rule(v)
    _gear_cap = _tl_in(v, "", &"HeaderLabel")

    # D3 战术侧挂（手电）：per-gun，无解锁门槛（照明工具不是奖励）。
    _flash_btn = _gear_button(v, func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_flashlight(gid, not bool(att["flashlight"]))
        GameState.save_settings()
        _refresh_loadout())

    # 枪匠一期：弹匣/枪托两槽，循环切换（无解锁门槛）。
    _mag_btn = _gear_button(v, func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_mag(gid, {"std": "extended", "extended": "quick",
            "quick": "std"}[String(att["mag"])])
        GameState.save_settings()
        _refresh_loadout())
    _stock_btn = _gear_button(v, func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_stock(gid, {"std": "stable", "stable": "light",
            "light": "std"}[String(att["stock"])])
        GameState.save_settings()
        _refresh_loadout())

    _sup_btn = _gear_button(v, func() -> void:
        if not GameState.is_unlocked("suppressor"):
            return
        var gid: String = GameState.gun_id(_gear_slot)
        var att: Dictionary = GameState.attachments_for(gid)
        GameState.set_gun_suppressor(gid, not bool(att["suppressor"]))
        GameState.save_settings()
        _refresh_loadout())
    _optic_btn = _gear_button(v, func() -> void:
        var gid: String = GameState.gun_id(_gear_slot)
        var choices := [WeaponData.OPTIC_DOT]
        if GameState.is_unlocked("scope"):
            choices.append(WeaponData.OPTIC_SCOPE)
        if WeaponData.classic_ak(gid):
            choices.append(WeaponData.OPTIC_IRON)
        var current := int(GameState.attachments_for(gid).optic)
        GameState.set_gun_optic(gid, choices[(choices.find(current) + 1) % choices.size()])
        GameState.save_settings()
        _refresh_loadout())

    _rule(v)
    # 说明块：跟着抽屉正文一起滚（fit_content 让它按内容长高），所以再长也不会溢出抽屉
    _notes_rt = RichTextLabel.new()
    _notes_rt.name = "L:装备说明"
    _notes_rt.bbcode_enabled = false     # 这段是纯文本（里面有 ×0.72、+0.5°，别当标签解析）
    _notes_rt.fit_content = true
    _notes_rt.scroll_active = false
    _notes_rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _notes_rt.add_theme_font_override("normal_font", Ui.FONT_REG)
    _notes_rt.add_theme_font_size_override("normal_font_size", Ui.S_TINY)
    _notes_rt.add_theme_color_override("default_color", Ui.MUTED)
    v.add_child(_notes_rt)


func _gear_button(parent: Control, cb: Callable) -> Button:
    var b := Ui.button(parent, "", -1, &"PanelButton")
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    b.custom_minimum_size = Vector2(0, 44)
    b.pressed.connect(cb)
    return b


# ============================================================
#  战功与称号：把成就目录摊开 —— 已达成的写"哪天拿的"，没达成的写"怎么才给"
# ============================================================
#
# 只读 `GameState.career`，不写、不判、不碰装备解锁门槛与分数线（成就纯荣誉，这是制作人 2026-10-09 定过的）
# 未达成的条目也把判据原话写在牌位上：让玩家不用先猜有个隐藏条件、再在菜单里纳闷。

func _build_achievements() -> void:
    var v := _drawer("战功面板", "战功与称号")
    _ach_panel = _last_drawer
    _ach_head = _tl_in(v, "", &"MutedLabel")

    _ach_rt = RichTextLabel.new()
    _ach_rt.name = "L:成就目录"
    _ach_rt.bbcode_enabled = true
    _ach_rt.fit_content = true          # 按内容长高，滚动交给抽屉正文那个滚动口
    _ach_rt.scroll_active = false
    _ach_rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _ach_rt.add_theme_font_override("normal_font", Ui.FONT_REG)
    _ach_rt.add_theme_font_size_override("normal_font_size", Ui.S_BODY)
    _ach_rt.add_theme_color_override("default_color", Ui.MUTED)
    v.add_child(_ach_rt)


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


## 抽屉里那段「拿到了什么 / 付出了什么」——数字直接从 SoundBus 读，不写死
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
    var sight := int(GameState.attachments_for(GameState.gun_id(_gear_slot)).optic)
    if sight == WeaponData.OPTIC_IRON:
        l.append("机械瞄具　使用枪身上的照门与准星")
    elif sight == WeaponData.OPTIC_SCOPE:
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
    l.append("地图 · 玩法 · 难度 · 环境　在主界面右侧「出击配置」卡上切换，开局生效。")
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


## 三个选枪按钮的文案：只报"这一槽现在是谁"，门槛原话在下面的说明块里
func _refresh_gun_buttons() -> void:
    var labels := ["主武器", "破门", "副武器"]
    for i in _gun_btns.size():
        var b := _gun_btns[i]
        var cur := GameState.gun_id(i)
        var choices := GameState.gun_choices(i)
        b.text = "%s　%s" % [labels[i], WeaponData.make(cur).display_name]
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
    var has_irons := WeaponData.classic_ak(gear_id)
    _optic_btn.disabled = (not scope_ok and not has_irons) or optic_fixed
    # 配件开关是「当前选中那把枪」的（D3 每枪配件）：抬头带枪名，配哪把一眼可见
    var gear_gun: String = GameState.gun_display_name(_gear_slot)
    var gear_att: Dictionary = GameState.attachments_for(gear_id)
    _gear_cap.text = "配件 · %s" % gear_gun
    _sup_btn.text = ("抑制器　已装" if bool(gear_att["suppressor"]) else "抑制器　未装") \
        if sup_ok and sup_fits else ("抑制器　装不上" if sup_ok else "抑制器　未解锁")
    if _optic_btn.disabled:
        _optic_btn.text = "瞄具　固定红点" if scope_ok else "瞄具　未解锁"
    else:
        _optic_btn.text = "瞄具　" + WeaponData.optic_name(int(gear_att.optic))
    if gear_id in ["m4a1", "mp5"]:
        _optic_btn.text = "瞄具　机械瞄具"
        _gear_cap.text += "  ·  K 检视"
    _flash_btn.text = "战术手电　%s" % ("已装" if bool(gear_att["flashlight"]) else "未装")
    _mag_btn.text = "弹匣　%s" % {"std": "标准", "extended": "扩容", "quick": "快拔"}.get(
        String(gear_att.get("mag", "std")), "标准")
    _stock_btn.text = "枪托　%s" % {"std": "标准", "stable": "稳定", "light": "轻量"}.get(
        String(gear_att.get("stock", "std")), "标准")
    # 三个槽：当前这把。只有一把可用时按钮置灰 —— 按了没反应比按得动却转不动诚实。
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
        WeaponData.optic_name(int(GameState.attachments_for(GameState.gun_id(0))["optic"])),
        GameState.diff_name()]
    _career_line.text = GameState.career_text()
