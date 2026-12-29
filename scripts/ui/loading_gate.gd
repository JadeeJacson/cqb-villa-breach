extends CanvasLayer
## 加载门：场景切换 / 重新部署期间的全屏加载动画层（autoload，名字 LoadingGate）。
##
## 为什么做成 autoload 而不是场景内节点：开局 = reload_current_scene，旧场景（连同它的
## UI）整个被释放，加载画面必须活在场景树之外才不会被一起拆掉。
##
## 三种用法：
##   LoadingGate.transition(path, "标题")   # begin + change_scene_to_file，新场景就位后自动收
##   LoadingGate.reload("标题")             # begin + reload_current_scene，同上
##   LoadingGate.begin/hold/step/finish     # main.gd 在 _ready 里报构建进度（建图要好几秒）
## 自动收的判据是 current_scene 换了实例：换景后第一帧就淡出；长构建的场景（main.tscn）
## 在 _ready 里 hold() 一下，构建完自己 finish()。
##
## 纪律：**不 begin 就不显示**。verify / shot_ui 直接 change_scene 加载 main.tscn，
## 不经这扇门 → 画面零污染；headless 回归里它只是个 visible=false 的空层。
## 不注册 class_name：与 ui_kit 同一条约定，引用方一律走 autoload 单例名。

const Ui := preload("res://scripts/ui/ui_kit.gd")

## 不定进度条：琥珀段在槽里来回扫。加载时长不可知（建图 0.5~4s 不等），
## 假进度条会走到 100% 卡住，来回扫不会撒谎。
const BAR_W := 320.0
const SWEEP_W := 84.0
const FADE := 0.35          # 收门的淡出秒数
## 开门时内容自己淡入的秒数。**底色那一层不参与**：门的职责是把换景那一下藏住，
## 底色只要有一帧是半透明，旧场景/新场景的第一帧就漏出来了；内容淡入只是质感。
const OPEN_FADE := 0.22
## 最短显示时间：换景只花了几十毫秒时，门闪一下就没了 —— 那一下比多等半秒更难受。
## 只卡「自动收」那条路；main.tscn 长构建后自己 finish() 不受它拖累。
const MIN_SHOW := 0.6
const FORCE_FADE := 30.0    # 兜底：begin 后超这数还没 finish 就强制收（防卡死在门上）

var _root: Control
var _content: Control                  # 门里的内容层（抬头/标题/准星/进度槽），开门时它淡入
var _open_left := 0.0                  # 开门淡入还剩几秒
var _title: Label
var _status: Label
var _bar_bg: ColorRect
var _sweep: ColorRect
var _reticle: Control                  # 四臂准星的旋转轴心
var _arms: Array[ColorRect] = []
var _held := false                     # main.tscn 长构建：不许自动收
var _finishing := false
var _fade_left := 0.0
var _begin_age := 0.0
var _scene_id_at_begin := 0             # 不保留即将被 SceneTree 释放的旧节点
var _anim_t := 0.0


func _ready() -> void:
    layer = 100
    # ALWAYS：转场发生在 pause 解除之后本来就不暂停，但兜底任何时序下动画都不该冻住
    process_mode = Node.PROCESS_MODE_ALWAYS
    visible = false
    set_process_input(false)
    set_process(false)
    # 窗口标题在运行时设，不动 project.godot 的 config/name：那个名字决定
    # 用户数据目录（%APPDATA%\Godot\app_userdata\「config/name」\），改了生涯存档就成孤儿。
    get_window().title = Ui.GAME_TITLE_FULL
    _build()
    GameState.ui_motion_changed.connect(_sync_motion)
    _sync_motion(GameState.ui_reduced_motion)


# ============================================================
#  对外契约
# ============================================================

## 显示加载门。title 是要去哪（行动名/场景名），sub 是当前在干嘛。
func begin(title := "", sub := "载入中") -> void:
    _begin_from(_current_scene_id(), title, sub)


func _current_scene_id() -> int:
    var scene := get_tree().current_scene
    return scene.get_instance_id() if scene != null else 0


func _begin_from(scene_id: int, title: String, sub: String) -> void:
    _title.text = title if title != "" else "载入中"
    _status.text = sub
    _held = false
    _finishing = false
    _begin_age = 0.0
    _anim_t = 0.0
    _reticle.rotation_degrees = 0.0
    _sweep.position.x = _bar_bg.position.x
    _scene_id_at_begin = scene_id
    _root.modulate.a = 1.0
    _content.modulate.a = 0.0
    _open_left = OPEN_FADE
    _sync_motion(GameState.ui_reduced_motion)
    _root.mouse_filter = Control.MOUSE_FILTER_STOP     # 加载期间吞掉点击，别漏到旧界面上
    visible = true
    set_process_input(true)
    set_process(true)


## 长构建场景（main.tscn）在 _ready 里叫这一声：构建跨数秒，不许换景即收。
## 门没开时是 no-op——测试直接跑 main.tscn 不经门，不该被点亮。
func hold(sub := "") -> void:
    if not visible:
        return
    _held = true
    if sub != "":
        _status.text = sub


## 报进度：只换状态行那行字（"烘焙导航网"…"布置嫌犯 · 人质 · 物证"）。
func step(sub := "") -> void:
    if visible and sub != "":
        _status.text = sub


## 收门：淡出后隐藏。可重复调用、没开门也能调用（no-op）。
func finish() -> void:
    if not visible or _finishing:
        return
    _finishing = true
    _held = false
    _fade_left = FADE
    if GameState.ui_reduced_motion:
        _close_now()


## SceneTree 接单后才遮住旧界面。换景当帧就可能卸载旧场景，先记它的 ID。
func transition(path: String, title := "") -> Error:
    var previous_id := _current_scene_id()
    var error := get_tree().change_scene_to_file(path)
    if error == OK:
        _begin_from(previous_id, title, "载入中")
    return error


## begin + 重载当前场景（开局 / 重开 / 回菜单那条 reload_current_scene 的路）。
func reload(title := "") -> Error:
    var previous_id := _current_scene_id()
    if previous_id == 0:
        return ERR_UNCONFIGURED
    var error := get_tree().reload_current_scene()
    if error == OK:
        _begin_from(previous_id, title, "载入中")
    return error


# ============================================================
#  帧驱动
# ============================================================

# A mouse-blocking Control alone cannot stop input going to a focused Button
# behind it. Consume GUI navigation before the viewport dispatches it. Do not
# steal focus: a destination menu can set its own focus while it is covered.
func _input(event: InputEvent) -> void:
    if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction:
        get_viewport().set_input_as_handled()


func _close_now() -> void:
    visible = false
    set_process_input(false)
    set_process(false)
    _finishing = false
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _sync_motion(reduced: bool) -> void:
    _bar_bg.visible = not reduced
    _sweep.visible = not reduced
    if reduced:
        if _finishing:
            _close_now()
        _content.modulate.a = 1.0
        _open_left = 0.0
        _reticle.rotation_degrees = 0.0


func _process(delta: float) -> void:
    if not visible:
        return

    if _finishing:
        _fade_left -= delta
        _root.modulate.a = clampf(_fade_left / FADE, 0.0, 1.0)
        if _fade_left <= 0.0:
            _close_now()
        return

    _begin_age += delta
    if _begin_age > FORCE_FADE:
        finish()          # 兜底：转场失败也不能把玩家永远关在门里
        return

    # 简易动画三件：开门内容淡入 + 四臂准星慢转 + 进度段来回扫
    if not GameState.ui_reduced_motion:
        _anim_t += delta
        if _open_left > 0.0:
            _open_left = maxf(0.0, _open_left - delta)
            _content.modulate.a = 1.0 - _open_left / OPEN_FADE
        _reticle.rotation_degrees = _anim_t * 42.0
        _sweep.position.x = _bar_bg.position.x + absf(sin(_anim_t * 1.7)) * (BAR_W - SWEEP_W)

    # 自动收：门开着、没被 hold、current_scene 已换人 → 新场景已在画面上了
    if not _held and _begin_age >= MIN_SHOW:
        var current_id := _current_scene_id()
        if current_id != 0 and current_id != _scene_id_at_begin:
            finish()


# ============================================================
#  构建（全部 ui_kit 的料，与主菜单同一套风格）
# ============================================================

func _build() -> void:
    _root = Control.new()
    _root.name = "加载门"
    _root.set_anchors_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)

    var bg := ColorRect.new()
    bg.color = Color(Ui.SCRIM, 1.0)
    bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(bg)
    # 内容层：整页同尺寸、零偏移，所以下面这些绝对坐标一个都不用改；
    # 它只负责开门那 0.22s 的淡入，底色（bg）始终不透明。
    _content = Control.new()
    _content.name = "内容"
    _content.set_anchors_preset(Control.PRESET_FULL_RECT)
    _content.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(_content)
    # 风格层（2026-12-07 方向 C）：一块纯深色 + 抬头一行琥珀小字。
    # 暗角 / 扫描线 / 取景括号 / 「LOADING」机位栏那一套（2026-10-22）撤了 ——
    # 加载门和主菜单得是同一套界面，不是在上面再套一层取景器。
    Ui.tlabel(_content, "场景部署 · LOADING", &"HeaderLabel", Vector2(640.0 - 400.0, 44.0),
        Vector2(800.0, 22.0), HORIZONTAL_ALIGNMENT_CENTER, 640.0)

    _title = Ui.tlabel(_content, "", &"TitleLabel", Vector2(640.0 - 320.0, 300.0),
        Vector2(640.0, 40.0), HORIZONTAL_ALIGNMENT_CENTER, 640.0)
    _status = Ui.tlabel(_content, "", &"MutedLabel", Vector2(640.0 - 320.0, 452.0),
        Vector2(640.0, 28.0), HORIZONTAL_ALIGNMENT_CENTER, 640.0)

    # 四臂准星：HUD 命中标记的同款臂，绕屏心慢转——「在干活」的心跳
    _reticle = Control.new()
    _reticle.position = Vector2(Ui.FRAME.x * 0.5 - 40.0, 340.0)
    _reticle.size = Vector2(80.0, 80.0)
    _reticle.pivot_offset = Vector2(40.0, 40.0)
    _reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _content.add_child(_reticle)
    for i in 4:
        var arm := ColorRect.new()
        arm.color = Color(Ui.AMBER, 0.85)
        arm.size = Vector2(2.5, 14.0)
        arm.pivot_offset = Vector2(1.25, 7.0)
        arm.rotation_degrees = 45.0 + float(i) * 90.0
        arm.position = Vector2(40.0, 40.0) + Vector2(0.0, -26.0).rotated(deg_to_rad(arm.rotation_degrees)) - arm.pivot_offset
        arm.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _reticle.add_child(arm)
        _arms.append(arm)

    # 不定进度槽：暗槽 + 来回扫的琥珀段（y 跟槽走，_process 只推 x）
    _bar_bg = ColorRect.new()
    _bar_bg.color = Color(1.0, 1.0, 1.0, 0.10)
    _bar_bg.position = Vector2(Ui.FRAME.x * 0.5 - BAR_W * 0.5, 498.0)
    _bar_bg.size = Vector2(BAR_W, 3.0)
    _bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _content.add_child(_bar_bg)
    _sweep = ColorRect.new()
    _sweep.color = Ui.AMBER
    _sweep.size = Vector2(SWEEP_W, 3.0)
    _sweep.position = _bar_bg.position
    _sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _content.add_child(_sweep)
