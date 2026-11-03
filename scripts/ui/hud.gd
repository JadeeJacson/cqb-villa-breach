class_name HUD
extends CanvasLayer
const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")
## 战斗 HUD：准星（动态散布）、血量、弹药、目标、计时、击杀反馈、
## 受击/致盲/低血全屏效果、交互提示、开局简报。全部代码构建。
##
## 排版规矩（2026-10-10 体检后立的，判据在 ui_kit.audit）：
## 1. 屏幕切成六块，一块一个主人，谁也不越过谁 —— 左上任务 / 右上时间 /
##    右侧消息栈 / 中央交互 / 左下生命 / 右下弹药；
## 2. 居中的字一律走 `Ui.label_c`（它把"居中于谁"记进 meta，
##    于是"position=640 当成中心"那类错位当场红：交互提示曾偏右 250px、
##    倒计时行曾出屏 160px，都是这一条）；
## 3. 字号与颜色只从 ui_kit 取，不再在 HUD 里各写各的；
## 4. 压在 3D 上的字一律带描边 —— 体检帧里 26px 的简报字盖在亮灰地面上就糊。

const Ui := preload("res://scripts/ui/ui_kit.gd")
## 潜行片 D：噪声读数只在 Hears.enabled（潜行规则）时出现
const Hears = preload("res://scripts/core/hears.gd")

## 六区的边框（设计帧 1280×720；窗口拉伸是 canvas_items+keep，所以按这一帧摆）
const M := Ui.MARGIN            # 屏幕边距，四边同一个数（原来是 24/40/20 混着）
const RIGHT_X := Ui.FRAME.x - M # 右边界定死一个，右侧所有读数对齐到它
const FEED_MAX := 6             # 消息栈最多几行，多了从最旧那条挤掉
const HP_W := 240.0             # 血条宽：_update_hp 与血条底共用这一个数
const BRIEF_W := 728.0          # 简报卡里正文的宽度（卡片 = 这个数 + 两侧 26 内边距）

var player: Player = null

var _root: Control
var _hp_fill: ColorRect
var _hp_text: Label
var _ammo_big: Label
var _ammo_reserve: Label
var _weapon_name: Label
var _throwables: Label
var _objective: Label               # 主目标（每区那一行的大字）
var _objective_sub: Label           # 子目标（待上铐 / 人质 / 证据 / 增援）
var _buddy_lbl: Label
var _buddy: Buddy = null
var _buddy_downed_announced := false
var _timer: Label
var _feed_box: VBoxContainer        # 消息栈：一行一个 Label，才能分色分级
var _feed_rows: Array[Label] = []
var _interact: Label
var _briefing: RichTextLabel        # 简报卡：抬头与正文不同字号，只能富文本
var _briefing_card: Panel
var _flashlight_hint: Label
## 潜行片 D 可读性：有多吵（只认玩家自己出的声）/ 被目击计数。只在潜行规则开着时出现。
var _noise_lbl: Label
var _watched_lbl: Label
var _truck_timer: Label                # 商场图专属：卡车倒计时
var _truck_enabled := false            # 本局是否启用卡车倒计时
var _ch: Array[ColorRect] = []        # 准星四臂
var _ch_dot: ColorRect                # 红点镜的 2D 红点
var _ch_glow: ColorRect               # 红点外面那圈光晕
var _door_hint: Label                 # 近门上下文提示（准星下方，5Hz）
var _hm: Array[ColorRect] = []        # 命中标记四臂
var _dd: Array[ColorRect] = []        # 受击方向扇形（RoN 式：告诉你子弹从哪来）
var _dd_rad := 0.0
var _dd_time := 0.0
var _damage_flash: ColorRect
var _flash_white: ColorRect
var _lowhp: ColorRect
var _start_ticks := 0
var _feed_lines: Array = []           # [{text, t, col}]
var _briefing_time := 0.0
var _hm_time := 0.0
# 六区的容器：任务 / 时间 / 弹药。分区之后"谁该让位"变成一个开关，而不是一堆坐标。
var _task_box: VBoxContainer
var _time_box: VBoxContainer
var _ammo_box: VBoxContainer
# 风格层（2026-10-22）：下面这些全是装饰/反馈件，不承载必读信息，也不进 audit
var _task_bar: ColorRect               # 任务区左侧的琥珀竖标
var _feed_pips: Array[ColorRect] = []  # 消息栈右侧的分级色标（跟 TIER_COLOR 同色）
var _interact_plate: Panel             # 交互提示底板（琥珀左右边）
var _interact_shown := false
var _interact_tween: Tween
var _brief_tween: Tween
# 读数节流（2026-10-25）：目标行与倒计时每 0.2s 重算一次就够 —— 每帧扫敌人/人质/物证
# 四组节点 + 按名字找卡车，是主线程（本来就 CPU 饱和）白缴的税；准星/受击仍逐帧。
const SCAN_PERIOD := 0.2
var _scan_t := 0.0
var _truck: Node = null        # 商场卡车节点缓存：找不到时才重找，别每帧 get_node_or_null


func _ready() -> void:
    layer = 10
    _build()
    visible = false
    EventBus.player_damaged.connect(_on_player_damaged)
    EventBus.hit_confirmed.connect(_on_hit_confirmed)
    EventBus.enemy_died.connect(_on_enemy_died)
    EventBus.enemy_surrendered.connect(_on_enemy_surrendered)
    EventBus.enemy_arrested.connect(_on_enemy_arrested)
    EventBus.hostage_died.connect(_on_hostage_died)
    EventBus.hostage_rescued.connect(_on_hostage_rescued)
    EventBus.evidence_taken.connect(_on_evidence_taken)
    EventBus.explosion.connect(_on_explosion)
    EventBus.throwable_detonated.connect(_on_throwable_detonated)
    EventBus.buddy_command_changed.connect(_on_buddy_command)
    EventBus.run_started.connect(func() -> void:
        _start_ticks = Time.get_ticks_msec()
        _briefing_time = 5.5
    )
    EventBus.truck_timer.connect(_on_truck_timer)
    EventBus.truck_escaped.connect(_on_truck_escaped)
    EventBus.objective_beat.connect(_on_objective_beat)
    # 商场图专属：truck_enabled 标志由 main.gd 启动时设
    # 2026-10-13 missions 对调：商场从 2 号位挪到 3 号终章位
    _truck_enabled = (GameState.mission == 3)


func bind_player(p: Player) -> void:
    player = p


## 噪声读数文案（潜行片 D 纯函数）：这一步会传到 Xm，隔一扇关着的门 Ym（×0.35，
## hears 的 DOOR_CLOSED——数字向玩家解释"为什么蹲着走隔壁听不见"）。
static func noise_text(radius: float) -> String:
    return "噪声 %.0fm · 隔门 %.0fm" % [radius, radius * 0.35]


## 近门提示文案（door-interaction 3.4）：按门状态给一行按键提示。
## 纯函数，回归直接喂状态，不必起一扇真门。锁门 F 是推不开的，别骗人按键。
static func door_hint_text(locked: bool, closed: bool) -> String:
    if locked:
        return "门上着锁 · [V] 踹开"
    if closed:
        return "开缝 [F] · 拉向自己 [Ctrl+F]"
    return "按住 F 前后走推拉 · 点按 [F] 关门"


func _on_player_damaged(hp: float, from: Vector3) -> void:
    _damage_flash.modulate.a = 0.55
    _update_hp(hp)
    _show_hit_direction(from)
    if hp < 35.0:
        AudioManager.play_2d("heartbeat", -8.0)


## 受击方向指示：把射手相对玩家朝向的方位角摊成 5 格扇形，1.4 秒内淡出
func _show_hit_direction(from: Vector3) -> void:
    if player == null:
        return
    var d := Vector3(from.x, 0.0, from.z) - Vector3(player.global_position.x, 0.0, player.global_position.z)
    if d.length_squared() < 0.001:
        return
    var bearing := atan2(d.x, d.z) + PI - player.rotation.y
    _dd_rad = _wrap_pi(bearing)
    _dd_time = 1.4


func _wrap_pi(a: float) -> float:
    var w := fmod(a + PI, TAU)
    if w < 0.0:
        w += TAU
    return w - PI


func _on_hit_confirmed(killed: bool) -> void:
    _hm_time = 0.14
    for r in _hm:
        r.color = Color(0.95, 0.2, 0.2) if killed else Color(1, 1, 1, 0.9)


func _on_enemy_died(enemy: Node) -> void:
    var e := enemy as Enemy
    _add_feed("目标已清除 · 爆头" if (e != null and e.last_hit_head) else "目标已清除")


func _on_enemy_surrendered(_enemy: Node) -> void:
    _add_feed("有人举手 · 按住 F 上铐", TIER_ORDER)


func _on_enemy_arrested(_enemy: Node) -> void:
    _add_feed("已逮捕 · 嫌犯入列")


## 成就「亮瞎我自己」：刚起爆的这颗闪光弹是不是玩家自己扔的。
## throwable 在实际演出之前先发 throwable_detonated，这里记旗标；_on_explosion 读完即清——
## 门后陷阱那类不带身份的 explosion 也走同一入口，旗标不会误记到它们头上。
var _flash_mine_next := false

func _on_throwable_detonated(projectile: Node) -> void:
    _flash_mine_next = projectile != null and is_instance_valid(projectile) \
        and projectile.get("kind") == "flash" and projectile.get("instigator") == player


func _on_explosion(pos: Vector3, is_flash: bool) -> void:
    if player == null:
        return
    var mine := _flash_mine_next
    _flash_mine_next = false
    var d := player.global_position.distance_to(pos)
    if not is_flash:
        return
    var fs := ThrowableData.spec("flash")
    if d < float(fs["player_close"]) or (d < float(fs["player_radius"]) and player.eye_forward().dot((pos - player.eye_position()).normalized()) > float(fs["player_dot"])):
        # 峰值刻意不到 1.0：整屏纯白会把后处理的过曝+拖影整个盖掉，糊成一块白板
        var cover := EffectCover.sample(player.get_world_3d().direct_space_state, pos,
            PackedVector3Array([player.eye_position()]), [], EffectCover.SOLID_MASK, true)
        if not cover.ok or float(cover.exposure) <= 0.0:
            return
        _flash_white.modulate.a = maxf(_flash_white.modulate.a, 0.72)
        if mine:
            preload("res://scripts/core/achievements.gd").note_self_flash()
        AudioManager.play_2d("flash_ring", -4.0)


## 当前致盲强度（0~1）：PostFX 拿它当唯一驱动，避免两处各写一套衰减
func flash_amount() -> float:
    return _flash_white.modulate.a


func set_flash(a: float) -> void:
    _flash_white.modulate.a = a


# ============================================================
#  构建
# ============================================================

func _build() -> void:
    _root = Control.new()
    _root.set_anchors_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)
    Ui.vignette(_root, 0.30)      # 取景器暗角：压在所有 HUD 件的最底下

    _build_briefing()
    _build_task()
    _build_time()
    _build_feed()
    _build_vitals()
    _build_ammo()

    # 交互提示：真居中。原来这里写的是 `position=(640,560) + 宽 500 + 居中对齐`，
    # 那个 640 是**左上角**，于是这行字实际画在 842~938（中心 890，偏右 250px）——
    # 和简报那一屏是同一个坑，简报已经改过，这两行是漏网的。
    # 框给两行高 + 折行：门那一行有五种按法（点按开缝 / 按住开到底 / 后退着按 / V 踹 / C+F 观察），
    # 折成两行读，比删掉其中一种诚实。
    # 底板先于文字加入 → 画在字后面；位置/尺寸每帧跟着文字走（_update_interact_plate）
    _interact_plate = Panel.new()
    _interact_plate.name = "交互底板"
    _interact_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var plate_sb := StyleBoxFlat.new()
    plate_sb.bg_color = Color(0.02, 0.03, 0.05, 0.58)
    plate_sb.border_color = Ui.AMBER
    plate_sb.border_width_left = 3
    plate_sb.border_width_right = 3
    _interact_plate.add_theme_stylebox_override("panel", plate_sb)
    _interact_plate.visible = false
    _root.add_child(_interact_plate)
    _interact = Ui.label_c(_root, "", Ui.S_LEAD, Ui.INK, Ui.FRAME.x * 0.5, 538.0, 640.0, 58.0, true, 3)
    _interact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _interact.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM


## 分区里的一个文本行：带描边（压在 3D 上必须有），宽度只吃自己那份（SHRINK_BEGIN），
## 于是"这行字有多长"直接反映在它的框上，audit 量得到。
func _zone_label(parent: Control, text: String, sz: int, col: Color,
        bold := false, right := false) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(10)
    l.text = text
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.size_flags_horizontal = Control.SIZE_SHRINK_END if right else Control.SIZE_SHRINK_BEGIN
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
    Ui.ink(l, sz, col, bold, 3)
    parent.add_child(l)
    return l


func _zone(name: String, pos: Vector2, sz: Vector2, sep := 3, bottom := false) -> VBoxContainer:
    var box := VBoxContainer.new()
    box.name = name
    box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    box.position = pos
    box.size = sz
    box.add_theme_constant_override("separation", sep)
    if bottom:
        box.alignment = BoxContainer.ALIGNMENT_END
    _root.add_child(box)
    return box


# ---- 简报卡：抬头与正文两个字号，所以只能富文本 ----
#
# 为什么用 Panel 而不是 PanelContainer：PanelContainer 会把子节点塞进"自己的高度减掉边距"，
# 而 fit_content 的 RichTextLabel 又要先有宽度才算得出高度 —— 两者互相等，
# 结果富文本被压成 0×0，卡片只剩一个空框（实测：简报卡框 780×40、富文本 0×0、内容高 0）。
# 这里两块矩形自己钉：宽度先给死，高度由内容算出来回填给卡片。
func _build_briefing() -> void:
    _briefing_card = Panel.new()
    _briefing_card.name = "简报卡"
    _briefing_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _briefing_card.add_theme_stylebox_override("panel", Ui.panel_style(
        Color(0.03, 0.04, 0.06, 0.88), Color(0.34, 0.36, 0.40), 6, 26.0))
    _briefing_card.position = Vector2(Ui.FRAME.x * 0.5 - 390.0, 56.0)
    _briefing_card.size = Vector2(780, 60)
    _root.add_child(_briefing_card)
    # 档案卡抬头：铺满整张卡（锚点），在文字之下；抬头字画在卡片外沿的留白里
    Ui.deco(_briefing_card, Ui.Deco.K_DOSSIER, Vector2.ZERO, Vector2.ZERO,
        {"tag": "MISSION BRIEFING", "tag2": "行动简报", "col": Ui.AMBER}, true)

    _briefing = RichTextLabel.new()
    _briefing.name = "L:简报"
    _briefing.bbcode_enabled = true
    _briefing.fit_content = true
    _briefing.scroll_active = false
    _briefing.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _briefing.position = Vector2(26, 20)
    _briefing.size = Vector2(BRIEF_W, 20)
    _briefing.add_theme_font_override("normal_font", Ui.FONT_REG)
    _briefing.add_theme_font_override("bold_font", Ui.FONT_BOLD)
    _briefing.add_theme_color_override("default_color", Ui.INK)
    _briefing.text = ""
    _briefing_card.add_child(_briefing)
    _briefing_card.visible = false


# ---- 左上：任务区。主目标一行、子目标一行 —— 原来四段挤在 420px 的框里画出 630px ----
func _build_task() -> void:
    _task_box = _zone("任务区", Vector2(M, 16), Vector2(600, 130))
    _objective = _zone_label(_task_box, "需制服  12 / 12", Ui.S_LEAD, Ui.INK, true)
    _objective_sub = _zone_label(_task_box, "", Ui.S_BODY, Ui.MUTED)
    _buddy_lbl = _zone_label(_task_box, "", Ui.S_BODY, Ui.OK)
    _buddy_lbl.visible = false
    _flashlight_hint = _zone_label(_task_box, "", Ui.S_TINY, Ui.MUTED)
    _noise_lbl = _zone_label(_task_box, "", Ui.S_TINY, Ui.MUTED)
    _noise_lbl.visible = false
    _watched_lbl = _zone_label(_task_box, "", Ui.S_TINY, Ui.WARN)
    _watched_lbl.visible = false
    _task_bar = ColorRect.new()
    _task_bar.name = "任务竖标"
    _task_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _task_bar.color = Ui.AMBER
    _task_bar.position = Vector2(M - 11.0, 19.0)
    _task_bar.size = Vector2(3.0, 24.0)
    _root.add_child(_task_bar)


# ---- 右上：时间。倒计时归这一区管，不再占"屏幕正中"那个假居中位 ----
func _build_time() -> void:
    _time_box = _zone("时间区", Vector2(RIGHT_X - 320, 16), Vector2(320, 60), 2)
    _timer = _zone_label(_time_box, "00:00", Ui.S_LEAD, Ui.INK, true, true)
    _truck_timer = _zone_label(_time_box, "", Ui.S_BODY, Ui.WARN, false, true)
    _truck_timer.visible = false
    # REC 红点：钉在计时数字左边的留白里（数字右对齐，最宽也不过 60px）
    Ui.deco(_root, Ui.Deco.K_REC_DOT, Vector2(RIGHT_X - 88.0, 26.0), Vector2(10.0, 10.0),
        {"col": Ui.REC_RED})


# ---- 右侧：消息栈。一行一个 Label 才能分级上色（原来一整块琥珀色，击毙和电台词一个样）----
func _build_feed() -> void:
    _feed_box = _zone("消息栈", Vector2(RIGHT_X - 470, 84), Vector2(470, FEED_MAX * 25))
    for i in FEED_MAX:
        var l := _zone_label(_feed_box, "", Ui.S_BODY, Ui.INK, false, true)
        l.visible = false
        _feed_rows.append(l)
        var pip := ColorRect.new()
        pip.name = "分级色标"
        pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
        pip.size = Vector2(3.0, 16.0)
        pip.visible = false
        _root.add_child(pip)
        _feed_pips.append(pip)


# ---- 左下：生命 ----
func _build_vitals() -> void:
    var top := Ui.FRAME.y - 76.0
    _hp_text = Ui.label(_root, "100", Ui.S_LEAD, Ui.INK, Vector2(M, top),
        Vector2(120, 26), HORIZONTAL_ALIGNMENT_LEFT, true, 3)
    var bar_bg := ColorRect.new()
    bar_bg.name = "血条底"
    bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    bar_bg.color = Color(0.0, 0.0, 0.0, 0.55)
    bar_bg.position = Vector2(M, top + 32)
    bar_bg.size = Vector2(HP_W, 10)
    _root.add_child(bar_bg)
    _hp_fill = ColorRect.new()
    _hp_fill.name = "血条"
    _hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _hp_fill.color = Color(0.90, 0.91, 0.90)      # 满血是白，掉血才变色（_update_hp）
    _hp_fill.position = Vector2(M + 1, top + 33)
    _hp_fill.size = Vector2(HP_W - 2, 8)
    _root.add_child(_hp_fill)
    # 血条 10% 刻度 + 「HP」小标：数字右侧的留白里（三位数最宽 ~40px，标签从 +44 起）
    Ui.deco(_root, Ui.Deco.K_TICKS, Vector2(M, top + 32.0), Vector2(HP_W, 10.0))
    Ui.deco(_root, Ui.Deco.K_TEXT, Vector2(M + 44.0, top + 8.0), Vector2(30.0, 14.0),
        {"tag": "HP", "col": Color(Ui.MUTED, 0.9)})


# ---- 右下：弹药。武器名 / 弹匣+备弹 / 投掷物，整列贴右边界 ----
func _build_ammo() -> void:
    _ammo_box = _zone("弹药区", Vector2(RIGHT_X - 380, 596), Vector2(380, 114), 2)
    _weapon_name = _zone_label(_ammo_box, "M4 CARBINE", Ui.S_BODY, Ui.MUTED, false, true)
    var row := HBoxContainer.new()
    row.name = "弹匣行"
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.alignment = BoxContainer.ALIGNMENT_END
    row.add_theme_constant_override("separation", 8)
    _ammo_big = _zone_label(row, "30", Ui.S_NUM, Ui.INK, true, true)
    _ammo_reserve = _zone_label(row, "/ 90", Ui.S_BODY, Ui.MUTED, false, true)
    _ammo_box.add_child(row)
    _throwables = _zone_label(_ammo_box, "闪光 ×3　破片 ×2", Ui.S_TINY, Ui.MUTED, false, true)

    # 准星（四臂，动态 gap）
    for i in 4:
        var r := ColorRect.new()
        r.color = Color(0.95, 0.96, 0.98, 0.9)
        r.size = Vector2(2, 9) if i % 2 == 0 else Vector2(9, 2)
        r.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 装饰件绝不能吞鼠标转向事件
        _root.add_child(r)
        _ch.append(r)
    # 红点：镜筒在 3D 里跟着枪晃，这颗点永远钉在屏幕正中（也就是弹道起点）——
    # 真红点镜就是这么回事，所以它不会有视差，也不会被摆动糊掉
    _ch_glow = ColorRect.new()
    _ch_glow.color = Color(1.0, 0.35, 0.25, 0.22)
    _ch_glow.size = Vector2(13, 13)
    _ch_glow.position = Vector2(640 - 6.5, 360 - 6.5)
    _ch_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _ch_glow.visible = false
    _root.add_child(_ch_glow)
    _ch_dot = ColorRect.new()
    _ch_dot.color = Color(1.0, 0.12, 0.12, 0.95)
    _ch_dot.size = Vector2(5, 5)
    _ch_dot.position = Vector2(640 - 2.5, 360 - 2.5)
    _ch_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _ch_dot.visible = false
    _root.add_child(_ch_dot)
    # 近门提示（door-interaction 3.4）：准星下方一行小字，走 5Hz 重算。
    # 纯反馈件不进 audit；带投影保 bright 场景可读。
    _door_hint = Label.new()
    _door_hint.name = "门提示"
    _door_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _door_hint.add_theme_font_size_override("font_size", Ui.S_TINY)
    _door_hint.add_theme_color_override("font_color", Ui.INK)
    _door_hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
    _door_hint.add_theme_constant_override("shadow_offset_x", 1)
    _door_hint.add_theme_constant_override("shadow_offset_y", 1)
    _door_hint.position = Vector2(640 - 180, 388)
    _door_hint.size = Vector2(360, 22)
    _door_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _door_hint.visible = false
    _root.add_child(_door_hint)
    # 命中标记（四斜臂）
    for i in 4:
        var r := ColorRect.new()
        r.color = Color(1, 1, 1, 0.9)
        r.size = Vector2(10, 2)
        r.pivot_offset = Vector2(5, 1)
        r.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _root.add_child(r)
        r.visible = false
        _hm.append(r)

    # 受击方向扇形（5 格弧，绕屏幕中心转到子弹来的方位）
    for i in 5:
        var r := ColorRect.new()
        r.color = Color(1.0, 0.35, 0.3, 0.0)
        r.size = Vector2(3, 16)
        r.pivot_offset = Vector2(1.5, 8)
        r.mouse_filter = Control.MOUSE_FILTER_IGNORE
        r.visible = false
        _root.add_child(r)
        _dd.append(r)

    # 全屏效果层
    _damage_flash = _full_rect(Color(0.7, 0.05, 0.05, 0.0))
    _lowhp = _full_rect(Color(0.6, 0.02, 0.02, 0.0))
    _flash_white = _full_rect(Color(1, 1, 1, 0.0))
    # PostFX reads modulate alpha, not ColorRect color alpha. A fresh
    # mission must not inherit CanvasItem default alpha1 as a fake flash.
    _flash_white.modulate.a = 0.0


func _full_rect(color: Color) -> ColorRect:
    var r := ColorRect.new()
    r.color = color
    r.set_anchors_preset(Control.PRESET_FULL_RECT)
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(r)
    return r


## 消息分级：一个意思一个色。原来整条 feed 是一色琥珀 —— 击毙、电台剧情词、
## 队友倒地、成就解锁全长得一样，玩家得分完句才知道该不该动手。
const TIER_TACTIC := 0    # 战果（击毙 / 逮捕 / 收证 / 解缚）
const TIER_ORDER := 1     # 要你现在就动手（投降待铐、队友流血、增援到）
const TIER_RADIO := 2     # 电台剧情词
const TIER_ALERT := 3     # 坏事已经发生

const TIER_COLOR := {
    TIER_TACTIC: Ui.INK, TIER_ORDER: Ui.WARN, TIER_RADIO: Ui.MUTED, TIER_ALERT: Ui.DANGER,
}


func _add_feed(text: String, tier: int = TIER_TACTIC) -> void:
    _feed_lines.append({"text": text, "t": 4.0, "tier": tier})


## 把 _feed_lines 摊到那几行上：最新在顶，一行一色。
## 简报期间整栈让位 —— 右上那块地同一时刻只能有一个主人（体检帧里两者框相交 169×95）。
func _render_feed() -> void:
    var n := mini(_feed_lines.size(), FEED_MAX)
    for i in FEED_MAX:
        var l := _feed_rows[i]
        var pip := _feed_pips[i]
        if i >= n or _briefing_active():
            l.visible = false
            pip.visible = false
            continue
        var e: Dictionary = _feed_lines[_feed_lines.size() - 1 - i]
        var tier := int(e["tier"])
        l.text = _tier_prefix(tier) + String(e["text"])
        l.add_theme_color_override("font_color", TIER_COLOR[tier])
        l.visible = true
        # 色标：VBox 里可见行从顶往下连排，第 i 行的 y 可直接算出来（不等布局回填）
        var rh := l.get_combined_minimum_size().y
        pip.position = Vector2(RIGHT_X + 8.0,
            _feed_box.position.y + float(i) * (rh + 3.0) + (rh - 16.0) * 0.5)
        pip.color = Color(TIER_COLOR[tier], 0.85)
        pip.visible = true


static func _tier_prefix(tier: int) -> String:
    if tier == TIER_RADIO:
        return "电台 · "
    if tier == TIER_ALERT:
        return "! "
    return ""


static func _tint(l: Label, col: Color) -> void:
    l.add_theme_color_override("font_color", col)


func _briefing_active() -> bool:
    return _briefing_time > 0.0


func _on_hostage_rescued(_hostage: Node) -> void:
    _add_feed("人质已解缚 · 蹲在原地等撤离")


func _on_hostage_died(_hostage: Node) -> void:
    _add_feed("人质死亡 · 任务失败", TIER_ALERT)


func _on_evidence_taken(evidence: Node) -> void:
    _add_feed("证据已封存：%s" % (evidence as Evidence).label)


# 商场图：卡车倒计时刷新（EventBus.truck_timer）。归"时间区"那一行，不再假居中。
func _on_truck_timer(time_left: float) -> void:
    if _truck_timer == null:
        return
    _truck_timer.text = "卡车 %ds 后开走" % int(ceil(time_left))
    _tint(_truck_timer, Ui.WARN if time_left > 30.0 else Ui.DANGER)


## 现场的一条"我刚按了什么"确认（F4 切敌人战术档这类），走同一个 feed 栈。
## 不复用 `_on_objective_beat`：那条带电台语义（咔哒音 + 「电台」前缀），是给剧情节点的；
## 成就线也记过一句"别把别的消息混进战术 feed"。这里只借栈，不借那层意思。
func notify(text: String, urgent: bool = false) -> void:
    _add_feed(text, TIER_ORDER if urgent else TIER_TACTIC)


# 场上剧情节点：指挥台／队友的一句电台词（第一波抵达、只剩三十秒、人齐了…）
# 走"电台"那一档：灰蓝、带「电台」前缀，跟战术结果一眼分得开。
# 借用队友的确认音当"电台咔哒"——不给 audio_manager 的声音表添条目（那张表也被并行线改过）。
func _on_objective_beat(text: String, urgent: bool) -> void:
    if text == "":
        return
    _add_feed(text, TIER_ORDER if urgent else TIER_RADIO)
    AudioManager.play_2d("buddy_ack", -13.0, 1.1 if urgent else 0.95)


# 商场图：truck 越界逃逸（EventBus.truck_escaped）→ 立即改 briefing
func _on_truck_escaped() -> void:
    if _briefing == null:
        return
    show_briefing("卡车已开走 · 任务失败")


# ============================================================
#  帧更新
# ============================================================

func _process(delta: float) -> void:
    if not visible or player == null:
        return

    if not player.weapon_mgr.throw_changed.is_connected(_on_throw_changed):
        player.weapon_mgr.throw_changed.connect(_on_throw_changed)
    # 计时
    _timer.text = GameManager.fmt_time(float(Time.get_ticks_msec() - _start_ticks) / 1000.0)
    # 目标行 / 倒计时行：5Hz 重算（_rescan_readouts），读数滞后 0.2s 人眼读不出
    _scan_t -= delta
    if _scan_t <= 0.0:
        _scan_t = SCAN_PERIOD
        _rescan_readouts()

    # 弹药 / 投掷物 / 武器
    var w := player.weapon_mgr.current()
    if w != null:
        if w.data.model_kind == "knife":
            _ammo_big.text = "—"
            _ammo_reserve.text = ""
            _tint(_ammo_big, Ui.INK)
            _ammo_big.modulate.a = 1.0
        else:
            _ammo_big.text = str(w.ammo_in_mag)
            var reserve := int(w.call("reserve_rounds"))
            _ammo_reserve.text = "/ " + str(reserve)
            _tint_ammo(w.ammo_in_mag, w.data, reserve)
        # 配件写进名字里：抑制器与倍镜都有代价，玩家得知道自己今天多吵
        var tag := ""
        if w.data.suppressed:
            tag += " · 抑制器"
        if w.data.optic == WeaponData.OPTIC_SCOPE:
            tag += " · 3 倍镜"
        _weapon_name.text = w.data.display_name + tag
    _throwables.text = "闪光 ×%d　破片 ×%d" % [player.weapon_mgr.flash_count, player.weapon_mgr.frag_count]
    var light_key := GameState.bound_key_text("flashlight")
    var nvg_key := GameState.bound_key_text("night_vision")
    _flashlight_hint.text = "手电 %s（%s） · 夜视 %s（%s）" % ["开" if player.flashlight_on else "关",
        light_key, "开" if player.night_vision_on else "关", nvg_key]

    # 目标行 / 倒计时行见 _rescan_readouts（节流）。

    # 队友状态
    if _buddy == null:
        _buddy = get_tree().get_first_node_in_group("buddies") as Buddy
    if _buddy != null and is_instance_valid(_buddy):
        if _buddy.is_downed and not _buddy.is_dead:
            if not _buddy_downed_announced:
                _buddy_downed_announced = true
                _add_feed("%s 倒地 · 按住 F 救起" % _buddy.call_sign, TIER_ORDER)
            _buddy_lbl.text = "%s 倒地 %ds · 按住 F 救起" % [
                _buddy.call_sign, int(ceil(_buddy.bleed_left))]
            _tint(_buddy_lbl, Ui.WARN)
        else:
            if _buddy_downed_announced and not _buddy.is_dead:
                _add_feed("%s 归队 · 他带着伤继续打" % _buddy.call_sign)
            _buddy_downed_announced = false
            if _buddy.is_dead:
                _buddy_lbl.text = "%s 阵亡" % _buddy.call_sign
                _tint(_buddy_lbl, Ui.DANGER)
            else:
                var hp_bars := int(ceil(_buddy.hp / 24.0))
                var bars := ""
                for i in 5:
                    bars += "●" if i < hp_bars else "○"
                var st := "跟随" if _buddy.order == Buddy.Order.FOLLOW else "待命"
                if _buddy.order == Buddy.Order.BREACH:
                    st = "破门中"
                elif _buddy.order == Buddy.Order.CRACK_FLASH:
                    st = "开缝 + 闪光"
                elif _buddy.order == Buddy.Order.THROW_FRAG:
                    st = "开缝 + 手雷"
                elif _buddy.order == Buddy.Order.SECTOR:
                    # 不加这一条，占区会显示成 else 分支里的「待命」—— 那是错标签，不是缺标签：
                    # 玩家按下 F4 想知道的正是"他真的不跟过来了"。
                    st = "占区中"
                elif _buddy.cuffing:
                    st = "上铐中"
                elif _buddy.has_target:
                    st = "交战中"
                # 投掷物数量要看得见（制作人的第 8 条）：他带的是我的两倍，派他先上是划算的
                _buddy_lbl.text = "%s %s %s · 闪 %d · 雷 %d" % [
                    _buddy.call_sign, bars, st, _buddy.flash_count, _buddy.frag_count]
                _tint(_buddy_lbl, Ui.OK)
        _buddy_lbl.visible = true
    else:
        _buddy_lbl.visible = false

    # 交互提示：简报期间让位（那 5.5 秒屏上只有简报，读字的时候不需要提示按键）
    _interact.text = "" if _briefing_active() else player.current_interact_text
    _update_interact_plate()

    # 准星
    var spread := 8.0
    if player.weapon_mgr != null:
        spread = player.weapon_mgr.current_spread_px()
    var gap := 4.0 + spread
    _ch[0].position = Vector2(640 - 1, 360 - 9 - gap)      # 上
    _ch[1].position = Vector2(640 - 1, 360 + gap)           # 下
    _ch[2].position = Vector2(640 - 9 - gap, 360 - 1)      # 左
    _ch[3].position = Vector2(640 + gap, 360 - 1)           # 右
    var ads := 0.0
    if player.weapon_mgr != null:
        ads = player.weapon_mgr.ads_amount
    # 三层交接：举起枪的过程中腰射十字先收掉（0→0.5），
    # 0.5~0.85 这一段刻意什么都不画 —— 只有镜筒划过视野的空窗期，
    # 据枪到位那一刻红点才点亮（0.85→1.0）。少了这一拍，开镜就只是换了张图。
    for r in _ch:
        r.color.a = clampf(0.9 - ads * 1.8, 0.0, 0.9)
    var dot_a := clampf((ads - 0.85) / 0.15, 0.0, 1.0)
    # Sensor-compatible reticle, without amplifying HUD into a bright bloom.
    _ch_dot.color = Color(0.65, 1.0, 0.72, 0.9) if player.night_vision_on else Color(1.0, 0.12, 0.12, 0.95)
    _ch_glow.modulate = Color(0.3, 0.55, 0.35, dot_a * 0.3) if player.night_vision_on else Color(1, 1, 1, dot_a)
    _ch_dot.visible = dot_a > 0.01
    _ch_glow.visible = _ch_dot.visible
    _ch_dot.modulate.a = dot_a
    _ch_glow.modulate.a = dot_a

    # 命中标记
    if _hm_time > 0.0:
        _hm_time -= delta
        var d2 := 7.0
        _hm[0].position = Vector2(640 - 3, 360 - 3 - d2); _hm[0].rotation_degrees = 45; _hm[0].visible = true
        _hm[1].position = Vector2(640 + 3, 360 - 3 - d2); _hm[1].rotation_degrees = -45; _hm[1].visible = true
        _hm[2].position = Vector2(640 - 3, 360 + 3 + d2); _hm[2].rotation_degrees = -45; _hm[2].visible = true
        _hm[3].position = Vector2(640 + 3, 360 + 3 + d2); _hm[3].rotation_degrees = 45; _hm[3].visible = true
    else:
        for r in _hm:
            r.visible = false

    # 受击红闪衰减
    if _damage_flash.modulate.a > 0.0:
        _damage_flash.modulate.a = maxf(0.0, _damage_flash.modulate.a - delta * 1.6)

    # 受击方向扇形（1.4 秒淡出）
    if _dd_time > 0.0:
        _dd_time -= delta
        var alpha := clampf(_dd_time / 1.4, 0.0, 1.0)
        for i in 5:
            var ang := _dd_rad + (float(i) - 2.0) * 0.24
            var p := Vector2(640, 360) + Vector2(sin(ang), -cos(ang)) * 116.0
            _dd[i].position = p - _dd[i].size * 0.5
            _dd[i].rotation_degrees = rad_to_deg(ang)
            _dd[i].color.a = alpha * 0.9
            _dd[i].visible = true
    else:
        for r in _dd:
            r.visible = false

    # 闪光致盲衰减（前 1.2s 缓慢，之后加快）
    if _flash_white.modulate.a > 0.0:
        var rate := 0.28 if _flash_white.modulate.a > 0.5 else 0.8
        _flash_white.modulate.a = maxf(0.0, _flash_white.modulate.a - delta * rate)

    # 低血脉冲
    if player.hp < 40.0 and not player.is_dead:
        var pulse := (1.0 - player.hp / 40.0) * (0.16 + 0.1 * absf(sin(Time.get_ticks_msec() / 380.0)))
        _lowhp.modulate.a = pulse
    else:
        _lowhp.modulate.a = 0.0

    # 消息栈过期（渲染在 _render_feed：一行一个色，才分得出战果与电台）
    for line in _feed_lines.duplicate():
        line.t -= delta
        if line.t <= 0.0:
            _feed_lines.erase(line)

    # 简报卡
    if _briefing_time > 0.0:
        _briefing_time -= delta
    _show_briefing(_briefing_active())
    _render_feed()


## 目标行 + 倒计时行（0.2s 一拍）：这一段每拍要扫敌人/人质/物证三组节点、
## 问一遍导演、按名字找一次卡车 —— 全是主线程的活，逐帧跑纯属白缴税。
func _rescan_readouts() -> void:
    # 近门提示（door-interaction 3.4）：与交互键同一条射线，玩家侧 5Hz 算一次足够。
    # player 在 _process 里保证非空；门为 null（没瞄准/低姿观察中）就收起来。
    var door: Door = player.aimed_door()
    if door != null:
        _door_hint.text = door_hint_text(door.locked, door.is_closed())
    _door_hint.visible = door != null
    # 潜行可读性（片 D）：有多吵（只认玩家自己出的声）/ 被目击 ×N。
    # 只在潜行规则开着时出现——默认档 HUD 一个字不变（ui 套件审计的是既有面板）。
    if Hears.enabled:
        var ev: Dictionary = SoundBus.last_event()
        var ev_radius := float(ev.get("radius", 0.0))
        if ev.get("source") == player and ev_radius > 0.0:
            _noise_lbl.text = noise_text(ev_radius)
            _noise_lbl.visible = true
        else:
            _noise_lbl.visible = false
        var watchers := 0
        for n in get_tree().get_nodes_in_group("enemies"):
            var en := n as Node
            var sa: Variant = en.get("see_acc") if en != null else null
            if en != null and not bool(en.get("is_dead")) and sa != null and float(sa) > 0.1:
                watchers += 1
        _watched_lbl.text = "被目击 ×%d" % watchers
        _watched_lbl.visible = watchers > 0
    else:
        _noise_lbl.visible = false
        _watched_lbl.visible = false
    # 卡车倒计时（仅商场图）
    if _truck_enabled and _truck_timer != null:
        _truck_timer.visible = true
        if not is_instance_valid(_truck):
            _truck = get_tree().get_root().get_node_or_null("GetawayTruck")
        if _truck != null and _truck.has_method("get"):
            var state := int(_truck.get("state"))
            if state == 2:  # DRIVING
                _truck_timer.text = "卡车正在开走 · 拦截"
                _tint(_truck_timer, Ui.DANGER)
            else:
                _truck_timer.text = "卡车 %ds 后开走" % int(ceil(float(_truck.get("time_left"))))
    elif _truck_timer != null:
        # 这一行是"这局还剩多少时间"的共用位：守点局是收工读秒、突袭局是引信，
        # 商场那张图才是卡车。同一位置只可能有一个主人，所以卡车优先、其余走导演。
        var od = get_tree().get_first_node_in_group("op_director")
        var tl := "" if od == null else String(od.call("timer_line"))
        if tl != "":
            _truck_timer.visible = true
            _truck_timer.text = tl
            _tint(_truck_timer, Ui.DANGER \
                if tl.contains("起爆") or tl.contains("站进") else Ui.WARN)
        else:
            _truck_timer.visible = false

    # 目标：主目标一行、子目标一行。原来四段串成 630px 一句话画出 420px 的框，
    # 玩家扫一眼抓不到"现在该干嘛"，只知道"信息很多"。
    var enemies := get_tree().get_nodes_in_group("enemies")
    var alive := 0
    var uncuffed := 0
    for e in enemies:
        var en := e as Enemy
        if en != null and en.state != en.State.DEAD and en.state != en.State.ARRESTED:
            alive += 1
        if en != null and en.state == en.State.SURRENDER:
            uncuffed += 1
    var subs: Array[String] = []
    if uncuffed > 0:
        subs.append("%d 人待上铐" % uncuffed)
    var hs := get_tree().get_nodes_in_group("hostages")
    var tied := 0
    for h in hs:
        var ho := h as Hostage
        if ho != null and ho.state == ho.State.TIED:
            tied += 1
    if not hs.is_empty():
        subs.append("人质 %d / %d 待解缚" % [tied, hs.size()])
    var evs := get_tree().get_nodes_in_group("evidence")
    if not evs.is_empty():
        subs.append("证据 %d 处待收" % evs.size())
    _objective.text = "需制服 %d / %d" % [alive, enemies.size()]
    _objective_sub.text = " · ".join(subs)
    # 玩法目标行：清剿局上面那套就是全部（导演对清剿返回空串，这里一个字不改它的输出）；
    # 解救/守点/突袭三局的目标不是"处理完所有人"，得换成导演按当前状态拼出来的那一行。
    # 导演那行内部就用「　·　」分段：头一段当主目标，其余当子目标，切法与清剿行同一套。
    var d = get_tree().get_first_node_in_group("op_director")
    if d != null:
        var line := String(d.call("objective_line"))
        if line != "":
            var parts := line.split("　·　")
            _objective.text = String(parts[0]).strip_edges()
            _objective_sub.text = " · ".join(PackedStringArray(parts.slice(1, parts.size())))


## 开局淡入：整层 UI 从 0 到 1 用半秒，别"啪"一下糊脸上 —— 简报卡自己有打字机，配得上这一拍。
func appear() -> void:
    visible = true
    _root.modulate.a = 0.0
    var tw := create_tween()
    tw.tween_property(_root, "modulate:a", 1.0, 0.5)


## 简报期间屏上只留简报：任务区与消息栈整块让位，右上时间留着（玩家仍要知道现在几点）。
## 让位挂在**容器**上而不是挂在"下一次渲染"上 —— 只靠 _render_feed 里那个判断的话，
## 谁先谁后一换，消息栈就会从简报底下透出来（回归里正是这么抓到的）。
func _show_briefing(on: bool) -> void:
    _briefing_card.visible = on
    _briefing_card.modulate.a = clampf(_briefing_time / 1.2, 0.0, 1.0) if on else 0.0
    _task_box.visible = not on
    _task_bar.visible = not on
    _feed_box.visible = not on


func show_briefing(text: String) -> void:
    _briefing.text = _briefing_bbcode(text)
    # 宽度早就给死了（728），所以这里能直接问折行后有多高，再把这个高回填给卡片
    var h := float(_briefing.get_content_height())
    _briefing.size = Vector2(BRIEF_W, h)
    _briefing_card.size = Vector2(BRIEF_W + 52.0, h + 40.0)
    _briefing_time = 5.5
    # 打字机：只在真有玩家（正式一局）时做；高度已在上面按整段文字量好，几何不受影响
    if _brief_tween != null and _brief_tween.is_valid():
        _brief_tween.kill()
    _briefing.visible_ratio = 1.0
    if player != null:
        _briefing.visible_ratio = 0.0
        _brief_tween = create_tween()
        _brief_tween.tween_property(_briefing, "visible_ratio", 1.0, 1.1)


## 第一行是抬头（行动名），其余是正文与规则。抬头 26 加粗、正文 17，
## 卡片由 fit_content 自己撑高 —— 不再靠"猜一个 300 高的框"。
func _briefing_bbcode(text: String) -> String:
    var lines := text.split("\n")
    var body: Array = lines.slice(1, lines.size())
    var s := "[b][font_size=%d][color=%s]%s[/color][/font_size][/b]\n" % [
        Ui.S_TITLE, Ui.GOLD.to_html(false), String(lines[0])]
    for ln in body:
        s += "[font_size=%d]%s[/font_size]\n" % [Ui.S_BODY, String(ln)]
    return s


func _update_hp(hp: float) -> void:
    _hp_fill.size.x = (HP_W - 2.0) * clampf(hp / 100.0, 0.0, 1.0)
    _hp_text.text = str(int(round(hp)))
    # 白 → 琥珀（<60）→ 红（<35）：低血时数字跟着变，余光里也读得出
    var hp_col := Color(0.90, 0.91, 0.90)
    if hp < 35.0:
        hp_col = Ui.DANGER
    elif hp < 60.0:
        hp_col = Ui.WARN
    _hp_fill.color = hp_col
    _tint(_hp_text, hp_col if hp < 60.0 else Ui.INK)


## 弹匣见底的色阶：≤ 1/4 弹匣（至少 1 发；双管那把容量 2，满匣不该亮）变琥珀，打空变红并闪；备弹为 0 时「/ 0」也变红。
## 弹匣容量从武器资料里取（字段缺了就按 30 算，不报错）。
func _tint_ammo(mag: int, data: Resource, reserve: int) -> void:
    var cap := 30
    var cap_v = data.get("mag_size") if data != null else null
    if cap_v != null:
        cap = maxi(int(cap_v), 1)
    var low := maxi(1, int(ceil(float(cap) * 0.25)))
    var col := Ui.INK
    var alpha := 1.0
    if mag <= 0:
        col = Ui.DANGER
        alpha = 1.0 if int(Time.get_ticks_msec() / 250.0) % 2 == 0 else 0.55
    elif mag <= low:
        col = Ui.WARN
    _tint(_ammo_big, col)
    _ammo_big.modulate.a = alpha
    _tint(_ammo_reserve, Ui.DANGER if reserve <= 0 else Ui.MUTED)


## 交互提示底板：跟着文字的宽/行数走；只在「从无到有」那一下弹出（文字逐帧变，如进度百分比，不重放）。
func _update_interact_plate() -> void:
    var txt := _interact.text
    if txt == "":
        _interact_plate.visible = false
        _interact_shown = false
        return
    var w := minf(Ui.text_width(_interact, txt), _interact.size.x) + 40.0
    var lines := maxi(_interact.get_line_count(), 1)
    var h := float(lines) * float(_interact.get_line_height()) + 14.0
    var cx := _interact.position.x + _interact.size.x * 0.5
    var bottom := _interact.position.y + _interact.size.y + 2.0
    _interact_plate.size = Vector2(w, h)
    _interact_plate.position = Vector2(cx - w * 0.5, bottom - h)
    _interact_plate.pivot_offset = Vector2(w * 0.5, h * 0.5)
    _interact_plate.visible = true
    if not _interact_shown:
        _interact_shown = true
        if _interact_tween != null and _interact_tween.is_valid():
            _interact_tween.kill()
        _interact_plate.scale = Vector2(0.9, 0.9)
        _interact_plate.modulate.a = 0.0
        _interact_tween = create_tween().set_parallel(true)
        _interact_tween.tween_property(_interact_plate, "scale", Vector2.ONE, 0.16) \
            .set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
        _interact_tween.tween_property(_interact_plate, "modulate:a", 1.0, 0.12)


func _on_buddy_command(buddy: Node, _id: int, action: int, phase: String, reason: String) -> void:
    var actions := ["跟随", "待命", "破门", "开缝闪光", "开缝破片", "占区", "收俘"]
    var phases := {"accepted": "已接令", "executing": "执行中", "completed": "完成",
        "failed": "失败", "cancelled": "已取消", "rejected": "拒绝"}
    var reasons := {"reassigned": "改派", "no_ammo": "弹药不足", "invalid_door": "门目标失效",
        "hostage_nearby": "落点附近有人质", "no_prisoner": "没有可收俘目标",
        "prisoner_unreachable": "部分俘虏无法到达", "sweep_timeout": "收俘超时",
        "navigation_or_door_timeout": "未能及时抵达或打开门", "buddy_downed": "队友倒地",
        "buddy_dead": "队友牺牲", "missing_effect_root": "场景未就绪", "no_player": "玩家不在场",
        "use_dedicated_command": "无效指令"}
    if phase == "executing":
        return # Accepted + persistent status below are enough; do not spam the feed twice.
    var name_text: String = actions[action] if action >= 0 and action < actions.size() else "指令"
    var detail := " · " + String(reasons.get(reason, reason)) if reason != "" else ""
    notify("%s · %s%s%s" % [buddy.get("call_sign"), name_text, phases.get(phase, phase), detail],
        phase in ["failed", "rejected"])


func _on_throw_changed(kind: String, phase: String, reason: String) -> void:
    var label := "闪光弹" if kind == "flash" else "破片雷"
    var reasons := {"no_ammo": "弹药不足", "weapon_busy": "武器操作中", "scene_not_ready": "场景未就绪",
        "no_release_clearance": "出手空间不足", "player_dead": "玩家倒地"}
    if phase == "prepare": notify(label + " · 拔销")
    elif phase == "release": notify(label + " · 已出手")
    elif phase in ["failed", "rejected"]:
        notify(label + " · " + String(reasons.get(reason, reason)), true)
