class_name PauseMenu
extends CanvasLayer
## 暂停菜单：继续/重开/回菜单 + 灵敏度/音量/FOV 滑条 + 键位重绑定面板。
## 重绑定：点击动作按钮 → 按新键立即生效并存档；ESC 取消。
## 排版：字号与颜色只从 ui_kit 取；居中的标题走 `Ui.label_c`（pos 传的是**中心**）。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const Motion := preload("res://scripts/ui/ui_motion.gd")
## 画质与性能面板（与主菜单共用同一份实现）
const MasterMute := preload("res://scripts/ui/master_mute_control.gd")
const GraphicsPanel = preload("res://scripts/ui/graphics_panel.gd")

signal resume_requested
signal restart_requested
signal menu_requested
signal fullscreen_requested
signal plan_requested

# 可重绑定动作（不含鼠标键的 fire/aim）
const BINDINGS := [
    ["move_forward", "前进"], ["move_back", "后退"], ["move_left", "左移"],
    ["move_right", "右移"], ["jump", "跳跃"], ["sprint", "疾跑"],
    ["crouch", "蹲下"], ["lean_left", "左倾"], ["lean_right", "右倾"],
    ["interact", "开门/交互"], ["reload", "换弹"], ["flashlight", "手电"],
    ["throw_flash", "闪光弹"], ["throw_frag", "破片雷"], ["melee", "枪托近战"],
    ["shout", "喊话招降"], ["night_vision", "夜视镜"],
    ["weapon_1", "主武器"], ["weapon_2", "霰弹枪"], ["weapon_3", "手枪"],
]

var _bind_panel: Control
var _root: Control                       # 整页（压暗 + 全部控件）：打开时它自己淡入
var _bind_buttons: Dictionary = {}     # action -> Button
var _awaiting_action := ""
var _hint: Label
var _fs_btn: Button
var _crouch_btn: Button
var _lean_btn: Button
var _blood_btn: Button
var _feel_btn: Button
var _hurt_btn: Button
## 画质与性能面板：自带的 CanvasLayer（layer 50），压在暂停菜单之上
var _graphics_entry: Button
var _graphics_panel: CanvasLayer


func _ready() -> void:
    layer = 40
    process_mode = Node.PROCESS_MODE_WHEN_PAUSED
    visible = false

    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(root)
    _root = root

    var dim := ColorRect.new()
    dim.color = Color(Ui.SCRIM, 0.88)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.add_child(dim)

    # 风格层（2026-12-07 方向 C）：整屏一块深色 + 抬头一行琥珀小字。
    # 暗角 / 扫描线 / 取景括号 / 「HOLD」机位栏那一套（2026-10-22）撤了 ——
    # 暂停菜单和主菜单得是同一套界面，不是在上面再套一层取景器。
    Ui.tlabel(root, "行动暂停 · HOLD", &"HeaderLabel", Vector2(640 - 400, 44),
        Vector2(800, 22), HORIZONTAL_ALIGNMENT_CENTER, 640)

    var pause_title := _mk_title(root, "已 暂 停", Ui.S_NUM, Vector2(640, 84))
    Ui.ink(pause_title, Ui.S_NUM, Ui.INK, true, 0)
    _mk_btn(root, "继 续", Vector2(640, 190), func() -> void: resume_requested.emit(),
        &"PrimaryButton")
    _mk_btn(root, "重 开 本 局", Vector2(640, 255), func() -> void: restart_requested.emit())
    _mk_btn(root, "返 回 主 菜 单", Vector2(640, 320), func() -> void: menu_requested.emit())
    _mk_btn(root, "键 位 设 置", Vector2(640, 385), func() -> void:
        _bind_panel.visible = true
        _refresh_bind_texts()
    )
    # P3 计划-突袭：行动计划面板（平面图 + 入口选择 + 简报折叠）。
    _mk_btn(root, "行 动 计 划", Vector2(900, 190), func() -> void: plan_requested.emit())

    # 灵敏度
    _mk_title(root, "鼠标灵敏度", Ui.S_BODY, Vector2(430, 450))
    var sens := HSlider.new()
    sens.min_value = 0.0005
    sens.max_value = 0.005
    sens.step = 0.0001
    sens.value = GameState.sensitivity
    sens.position = Vector2(430, 470)
    sens.size = Vector2(180, 20)
    Ui.style_slider(sens)
    root.add_child(sens)
    sens.value_changed.connect(func(v: float) -> void: GameState.sensitivity = v)

    # 音量
    _mk_title(root, "音量", Ui.S_BODY, Vector2(660, 450))
    var vol := HSlider.new()
    vol.min_value = -30.0
    vol.max_value = 6.0
    vol.step = 1.0
    vol.value = GameState.volume_db
    vol.position = Vector2(660, 470)
    vol.size = Vector2(180, 20)
    Ui.style_slider(vol)
    root.add_child(vol)
    vol.value_changed.connect(func(v: float) -> void:
        GameState.volume_db = v
        GameState._apply_volume()
    )

    # 分轨音量（P4-5 F2）：语音 / 环境，第二行两个小滑杆（不挪原有控件）
    for spec in [["语音音量", Vector2(545, 500), "voice"], ["环境音量", Vector2(750, 500), "ambience"]]:
        _mk_title(root, String(spec[0]), Ui.S_BODY, spec[1])
        var sub := HSlider.new()
        sub.min_value = -30.0
        sub.max_value = 6.0
        sub.step = 1.0
        sub.value = GameState.voice_volume_db if spec[2] == "voice" else GameState.ambience_volume_db
        sub.position = spec[1] + Vector2(0, 20)
        sub.size = Vector2(180, 20)
        Ui.style_slider(sub)
        root.add_child(sub)
        var which := String(spec[2])
        sub.value_changed.connect(func(v: float) -> void:
            if which == "voice":
                GameState.voice_volume_db = v
            else:
                GameState.ambience_volume_db = v
            GameState._apply_volume()
            GameState.save_settings()
        )

    # 视场角
    _mk_title(root, "视场角 FOV", Ui.S_BODY, Vector2(890, 450))
    var fov_s := HSlider.new()
    fov_s.min_value = 60.0
    fov_s.max_value = 100.0
    fov_s.step = 1.0
    fov_s.value = GameState.fov
    fov_s.position = Vector2(890, 470)
    fov_s.size = Vector2(180, 20)
    Ui.style_slider(fov_s)
    root.add_child(fov_s)
    fov_s.value_changed.connect(func(v: float) -> void: GameState.fov = v)

    _fs_btn = _mk_btn(root, "", Vector2(480, 545), func() -> void: fullscreen_requested.emit())
    refresh_fullscreen_label()
    _blood_btn = _mk_btn(root, "", Vector2(800, 545), func() -> void:
        GameState.cycle_blood()
        refresh_toggle_labels()
    )

    # 第一人称手感 / 受击画面强度（关 / 减弱 / 标准），右侧空位，不挪原有控件
    _feel_btn = _mk_btn(root, "", Vector2(1120, 545), func() -> void:
        GameState.cycle_fps_feel()
        refresh_toggle_labels()
    )
    _hurt_btn = _mk_btn(root, "", Vector2(1120, 615), func() -> void:
        GameState.cycle_hurt_fx()
        refresh_toggle_labels()
    )

    # 蹲 / 侧倾 的触发方式
    _crouch_btn = _mk_btn(root, "", Vector2(430, 615), func() -> void:
        GameState.crouch_toggle = not GameState.crouch_toggle
        GameState.save_settings()
        refresh_toggle_labels()
    )
    _lean_btn = _mk_btn(root, "", Vector2(850, 615), func() -> void:
        GameState.lean_toggle = not GameState.lean_toggle
        GameState.save_settings()
        refresh_toggle_labels()
    )
    refresh_toggle_labels()

    var nvg_panel := Control.new()
    nvg_panel.name = "NightVisionSettings"
    nvg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    nvg_panel.visible = false
    add_child(nvg_panel)
    # 底行两个入口：左边夜视设置，右边画质与性能（各 240 宽，430/850 两个中心不打架）。
    _mk_btn(root, "夜视设置", Vector2(430, 660), func() -> void: nvg_panel.visible = true)
    _graphics_entry = _mk_btn(root, "画质与性能", Vector2(850, 660), func() -> void:
        if _graphics_panel != null:
            _graphics_panel.open_panel())
    GraphicsPanel.Keyboard.enable(_graphics_entry)
    var mute_entry := MasterMute.add_to(root,_graphics_entry)
    var nvg_bg := ColorRect.new()
    nvg_bg.color = Color(0.02, 0.03, 0.025, 0.98)
    nvg_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    nvg_panel.add_child(nvg_bg)
    _mk_title(nvg_panel, "夜 视 镜", Ui.S_TITLE, Vector2(640, 180))
    _mk_title(nvg_panel, "切换键可重绑 · 夜视不向敌人发光", Ui.S_BODY, Vector2(640, 235))
    for index in 2:
        var is_gain := index == 0
        var y := 310.0 + index * 100.0
        _mk_title(nvg_panel, "增益强度" if is_gain else "传感器颗粒", Ui.S_BODY, Vector2(640, y))
        var slider := HSlider.new()
        slider.name = "NightVisionGain" if is_gain else "NightVisionNoise"
        slider.min_value = 0.6 if is_gain else 0.0
        slider.max_value = 1.4 if is_gain else 1.0
        slider.step = 0.05
        slider.value = GameState.nvg_strength if is_gain else GameState.nvg_noise
        slider.position = Vector2(460, y + 32)
        slider.size = Vector2(360, 24)
        Ui.style_slider(slider)
        nvg_panel.add_child(slider)
        slider.value_changed.connect(func(v: float) -> void:
            if is_gain: GameState.nvg_strength = v
            else: GameState.nvg_noise = v
            GameState.save_settings()
        )
    _mk_btn(nvg_panel, "关 闭", Vector2(640, 540), func() -> void: nvg_panel.visible = false)

    _build_bind_panel()
    # 画质与性能面板：暂停时也能改（面板继承本菜单的 PROCESS_MODE_WHEN_PAUSED）。
    _graphics_panel = GraphicsPanel.new()
    _graphics_panel.name = "画质与性能"
    add_child(_graphics_panel)
    var sync_mute_visibility := func() -> void:
        mute_entry.visible = not (_bind_panel.visible or nvg_panel.visible or _graphics_panel.visible)
    for cover in [_bind_panel, nvg_panel, _graphics_panel]:
        cover.visibility_changed.connect(sync_mute_visibility)
    sync_mute_visibility.call()
    # 菜单收起时把面板一起收起：CanvasLayer 的可见性不随父节点走，得自己收。
    visibility_changed.connect(func() -> void:
        if not visible and _graphics_panel != null:
            _graphics_panel.close_panel())
    visibility_changed.connect(_play_open)
    GameState.ui_motion_changed.connect(_sync_motion)


func _sync_motion(reduced: bool) -> void:
    if reduced:
        Motion.settle(self)


## 打开时整页淡入 0.16s：暂停那一下从游戏画面里"浮"出来，而不是啪地盖上去。
## **只动不透明度**——控件位置尺寸一个字不动，audit 的判据量不到变化。
func _play_open() -> void:
    if not visible or _root == null:
        return
    _root.modulate.a = 0.0
    var tw := create_tween()
    tw.tween_property(_root, "modulate:a", 1.0, 0.16) \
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


## pos 传的是**中心**（旧写法 `pos - (200,0)` 配 400 宽等价，现在换成 label_c 好让 audit 量得到）
func _mk_title(parent: Control, text: String, size: int, pos: Vector2) -> Label:
    return Ui.label_c(parent, text, size, Ui.INK, pos.x, pos.y, 400, size + 12)


func _mk_btn(parent: Control, text: String, pos: Vector2, cb: Callable,
        variation := &"PanelButton") -> Button:
    var b := Ui.button(parent, text, -1, variation)
    b.position = pos - Vector2(120, 0)
    b.size = Vector2(240, 44)
    _hover_fade(b)
    b.pressed.connect(cb)
    return b


func refresh_fullscreen_label() -> void:
    if _fs_btn != null:
        _fs_btn.text = "全 屏：开" if GameState.fullscreen else "全 屏：关"


func refresh_toggle_labels() -> void:
    if _blood_btn != null:
        _blood_btn.text = "血迹：" + GameState.BLOOD_NAMES[clampi(GameState.blood_level, 0, 2)]
    if _feel_btn != null:
        _feel_btn.text = "枪械手感：" + GameState.FEEL_NAMES[clampi(GameState.fps_feel, 0, 2)]
    if _hurt_btn != null:
        _hurt_btn.text = "受击画面：" + GameState.FEEL_NAMES[clampi(GameState.hurt_fx, 0, 2)]
    if _crouch_btn != null:
        _crouch_btn.text = "蹲下：切换" if GameState.crouch_toggle else "蹲下：长按"
    if _lean_btn != null:
        _lean_btn.text = "探头：切换" if GameState.lean_toggle else "探头：长按"


# ============================================================
#  键位重绑定面板
# ============================================================

func _build_bind_panel() -> void:
    _bind_panel = Control.new()
    _bind_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
    _bind_panel.visible = false
    add_child(_bind_panel)

    var bg := ColorRect.new()
    bg.color = Color(0.03, 0.035, 0.05, 0.96)
    bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    _bind_panel.add_child(bg)

    var frame := ColorRect.new()
    frame.color = Color(0.05, 0.06, 0.09, 1.0)
    frame.position = Vector2(240, 40)
    frame.size = Vector2(800, 640)
    _bind_panel.add_child(frame)
    var border := ColorRect.new()
    border.color = Color(0.30, 0.33, 0.38)
    border.position = Vector2(238, 38)
    border.size = Vector2(804, 644)
    _bind_panel.add_child(border)
    _bind_panel.move_child(border, 1)

    _mk_title(_bind_panel, "键 位 设 置", Ui.S_TITLE, Vector2(640, 78))
    _mk_title(_bind_panel, "点击按键位 → 按新键 · Esc 取消", Ui.S_TINY, Vector2(640, 112))

    var rows := BINDINGS.size()
    var half := int(ceil(rows / 2.0))
    for i in rows:
        var col := 0 if i < half else 1
        var row := i if i < half else i - half
        var base_x := 280.0 if col == 0 else 670.0
        var y := 160.0 + row * 32.0

        var def: Array = BINDINGS[i]
        var name_l := Label.new()
        name_l.name = "L:" + String(def[1])
        name_l.text = String(def[1])
        name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
        Ui.ink(name_l, Ui.S_BODY, Ui.MUTED, false, 0)
        name_l.position = Vector2(base_x, y)
        name_l.size = Vector2(112, 26)
        _bind_panel.add_child(name_l)

        # 键位那颗按钮挤在 32px 的行距里：上下留 2px 内边距，
        # 用默认的 8px 会把最小高度顶到 40 → 实测相邻两行压叠 9px
        var b := Ui.button(_bind_panel, "", Ui.S_BODY)
        b.position = Vector2(base_x + 120, y - 2)
        b.size = Vector2(120, 28)
        var action_name: String = def[0]
        b.pressed.connect(func() -> void:
            _awaiting_action = action_name
            _refresh_bind_texts()
        )
        _bind_buttons[action_name] = b

    _hint = _mk_title(_bind_panel, "", Ui.S_BODY, Vector2(640, 580))
    _hint.add_theme_color_override("font_color", Ui.WARN)

    # 两颗按钮原来摆在 540 / 740，各宽 240 → 420..660 与 620..860，实打实重叠 40px
    _mk_btn(_bind_panel, "恢 复 默 认", Vector2(500, 620), func() -> void:
        for def in BINDINGS:
            GameState.reset_bind(def[0])
        # 移除所有动作后重注册默认（直接重跑注册）
        for def in BINDINGS:
            _restore_default_key(def[0])
        GameState.save_settings()
        _refresh_bind_texts()
        _hint.text = "已恢复默认键位"
    )
    _mk_btn(_bind_panel, "关 闭", Vector2(780, 620), func() -> void: _bind_panel.visible = false)
    _refresh_bind_texts()


const _DEFAULT_KEYS := {
    "move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
    "jump": KEY_SPACE, "sprint": KEY_SHIFT, "crouch": KEY_C,
    "lean_left": KEY_Q, "lean_right": KEY_E, "interact": KEY_F,
    "night_vision": KEY_I, "reload": KEY_R, "flashlight": KEY_T, "throw_flash": KEY_G, "throw_frag": KEY_B,
    "melee": KEY_V, "shout": KEY_X, "weapon_1": KEY_1, "weapon_2": KEY_2, "weapon_3": KEY_3,
}


func _restore_default_key(action_name: String) -> void:
    for ev in InputMap.action_get_events(action_name):
        if ev is InputEventKey:
            InputMap.action_erase_event(action_name, ev)
    if _DEFAULT_KEYS.has(action_name):
        var ev := InputEventKey.new()
        ev.physical_keycode = _DEFAULT_KEYS[action_name]
        InputMap.action_add_event(action_name, ev)


func _current_key_str(action_name: String) -> String:
    for ev in InputMap.action_get_events(action_name):
        if ev is InputEventKey:
            var k: Key = ev.physical_keycode
            return OS.get_keycode_string(k)
    return "—"


func _refresh_bind_texts() -> void:
    for action_name in _bind_buttons:
        var b: Button = _bind_buttons[action_name]
        if action_name == _awaiting_action:
            b.text = "按 新 键 ..."
        else:
            b.text = _current_key_str(action_name)


func _input(event: InputEvent) -> void:
    if not GraphicsPanel.Keyboard.is_navigation_tab(event):
        return
    if not visible or _graphics_panel == null or _graphics_panel.visible or _awaiting_action != "":
        return
    if (_bind_panel != null and _bind_panel.visible) or (has_node("NightVisionSettings") and get_node("NightVisionSettings").visible):
        return
    GraphicsPanel.Keyboard.start_from_tab(_graphics_entry)


func _unhandled_input(event: InputEvent) -> void:
    if not visible:
        return
    # 等待新按键
    if _awaiting_action != "":
        if event is InputEventKey and event.pressed and not event.echo:
            get_viewport().set_input_as_handled()
            if event.physical_keycode == KEY_ESCAPE:
                _awaiting_action = ""
                _hint.text = "已取消"
            else:
                GameState.rebind(_awaiting_action, event.physical_keycode)
                _hint.text = "%s → %s" % [_awaiting_action, _current_key_str(_awaiting_action)]
                _awaiting_action = ""
            _refresh_bind_texts()
        return
    # ESC：先关键位面板，再恢复游戏
    if event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        if _bind_panel != null and _bind_panel.visible:
            _bind_panel.visible = false
        else:
            resume_requested.emit()
