extends Node3D
## 菜单背景机位：室内慢推镜头串，镜头之间压黑转场 —— 绝不飞过墙。
##
## 旧版是一条外圈环绕（半径 21 m、高 7.5 m 俯视）：拍到的是屋顶和院子，而且外圈那条
## 圆弧有一截直接从楼体里穿过去。2026-12-07 制作人要求「主要展示室内情况」且「不要穿墙」，
## 所以改成镜头串：机位表与体检全在 menu_cam_path.gd，这里只管走时序、缓动与压黑。
##
## 一张图一个可用镜头都挑不出来时退回外圈环绕（那一圈至少不穿墙，只是不好看），
## 并在控制台留一条提示 —— 那种情况是要人去补镜头的，不是能靠猜的。

const Path := preload("res://scripts/ui/menu_cam_path.gd")

const FADE := 0.55            # 镜头两端压黑/放亮各这么久（秒）
const FALLBACK_R := 21.0

var cam: Camera3D
var _shots: Array = []
var _index := 0
var _t := 0.0
var _orbit := 0.0
var _fade: ColorRect
var _fallback := false
var _window_focused := true
var _skip_resume_delta := false


func setup(root: Node3D, map_key: String) -> void:
    cam = Camera3D.new()
    cam.fov = 66.0
    add_child(cam)
    cam.make_current()
    # 压黑层压在主菜单（layer 20）之下、3D 之上：转场时字还在，只把背景吃掉。
    var layer := CanvasLayer.new()
    layer.layer = 19
    add_child(layer)
    _fade = ColorRect.new()
    _fade.color = Color(0.0, 0.0, 0.0, 1.0)
    _fade.set_anchors_preset(Control.PRESET_FULL_RECT)
    _fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(_fade)
    _shots = Path.shots(root, map_key)
    _fallback = _shots.is_empty()
    if _fallback:
        push_warning("[菜单机位] %s 没有可用室内镜头，退回外圈环绕" % map_key)
    _t = 0.0
    if _fallback:
        _apply_orbit()
    else:
        _apply()
    if not GameState.menu_motion_changed.is_connected(_sync_motion):
        GameState.menu_motion_changed.connect(_sync_motion)
    var window := get_window()
    if not window.focus_entered.is_connected(_on_window_focus_entered):
        window.focus_entered.connect(_on_window_focus_entered)
        window.focus_exited.connect(_on_window_focus_exited)
    # A headless viewport has no OS window to ask. Signals still control it.
    _window_focused = DisplayServer.get_name() == "headless" or window.has_focus()
    _sync_motion(GameState.menu_motion_enabled())


func _sync_motion(enabled: bool) -> void:
    # Settle the current fade once, then don't dispatch idle callbacks while
    # the background is static. Resuming keeps this camera and its shot clock.
    if not enabled:
        _hold_still()
    set_process(enabled and _window_focused)


func _on_window_focus_exited() -> void:
    _window_focused = false
    set_process(false)


func _on_window_focus_entered() -> void:
    if not _window_focused:
        # Don't consume time accumulated while the window was in the background.
        _skip_resume_delta = true
        _window_focused = true
        set_process(GameState.menu_motion_enabled())


func _hold_still() -> void:
    # Keep the exact currently composed view. If paused during a fade, the time
    # already corresponds to a fixed start/end pose; keep it at that endpoint.
    if not _fallback:
        var dur := float(_shots[_index].get("seconds", 9.0))
        _t = clampf(_t, FADE, FADE + dur)
    _fade.color.a = 0.0


func _apply_orbit() -> void:
    cam.position = Vector3(cos(_orbit) * FALLBACK_R,
        7.5 + sin(_orbit * 0.7) * 1.5, sin(_orbit) * FALLBACK_R + 3.0)
    cam.look_at(Vector3(0.0, 2.0, 0.0))
    _fade.color.a = 0.0


func _process(delta: float) -> void:
    if cam == null or not _window_focused:
        return
    if not GameState.menu_motion_enabled():
        _hold_still()
        return
    if _skip_resume_delta:
        _skip_resume_delta = false
        return
    if _fallback:
        _orbit += delta * 0.06
        _apply_orbit()
        return
    _t += delta
    var dur := float(_shots[_index].get("seconds", 9.0))
    if _t >= dur + FADE * 2.0:
        _t = 0.0
        _index = (_index + 1) % _shots.size()
        dur = float(_shots[_index].get("seconds", 9.0))
    _apply()
    _fade.color.a = clampf(_fade_alpha(dur), 0.0, 1.0)


func _apply() -> void:
    if _fallback or _shots.is_empty():
        return
    var shot: Dictionary = _shots[_index]
    var dur := float(shot.get("seconds", 9.0))
    var k := clampf((_t - FADE) / dur, 0.0, 1.0)
    k = k * k * (3.0 - 2.0 * k)      # 两端缓入缓出，镜头才不像匀速传送带
    var p: Array = Path.pose(shot, k)
    cam.position = p[0]
    cam.look_at(p[1])
    cam.fov = float(shot.get("fov", 66.0))


func _fade_alpha(dur: float) -> float:
    if _t < FADE:
        return 1.0 - _t / FADE
    if _t > FADE + dur:
        return (_t - FADE - dur) / FADE
    return 0.0


## 当前镜头名（探针与截图工具用，游戏本身不读）
func current_name() -> String:
    return "外圈环绕（无室内镜头）" if _fallback else String(_shots[_index].get("name", ""))


func shot_count() -> int:
    return _shots.size()
