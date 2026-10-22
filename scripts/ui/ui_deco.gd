extends Control
## 纯装饰层：边角括号、档案卡抬头、取景器标尺、机位栏、血条刻度。
##
## 三条纪律（这个文件存在的前提）：
## 1. 里面没有 Label / Button / RichTextLabel —— 所以不进 `ui_kit.audit()`，
##    也永远不吞鼠标（mouse_filter 恒为 IGNORE）；
## 2. 文字一律 draw_string、字号 ≤ 13，只落在版面留白里（调用方负责挑留白，
##    audit 量不到它，所以这里的字不许承载任何玩家必须读的信息）；
## 3. 不 preload ui_kit —— ui_kit 反过来 preload 本文件，互相引用会让整条 UI 链解析失败。
##
## 用法：不要直接 new，走 `ui_kit.gd` 的 `Ui.deco(parent, kind, pos, size, opts, full)`。

const FONT_REG := preload("res://fonts/NotoSansSC-Regular.ttf")
const FONT_BOLD := preload("res://fonts/NotoSansSC-Bold.ttf")

const K_BRACKETS := 0     # 四角 L 形括号（取景框）
const K_DOSSIER := 1      # 档案卡：顶部琥珀条 + 斜纹 + 外角括号 + 框外抬头
const K_RULER := 2        # 左右两侧的取景器刻度
const K_TOPBAR := 3       # 机位栏：REC/PAUSED/PLAYBACK + 实时时钟 + 电量
const K_SIDE_RULES := 4   # 文字两侧的细线（挂在 Label 的子节点上）
const K_TICKS := 5        # 血条上的 10% 刻度
const K_REC_DOT := 6      # 闪烁的红点
const K_TEXT := 7         # 一行小字（抬头标签）

const M_REC := 0
const M_PAUSE := 1
const M_PLAY := 2

const MUTED := Color(0.60, 0.64, 0.70)
const INK := Color(0.92, 0.90, 0.87)
const REC_RED := Color(0.88, 0.20, 0.18)

var kind := K_BRACKETS
var col := Color(0.95, 0.78, 0.36, 0.55)
var arm := 22.0
var thick := 2.0
## BRACKETS：向内缩多少；DOSSIER：向外扩多少（挂在 PanelContainer 里时，等于面板的内边距）
var pad := Vector2.ZERO
var tag := ""
var tag2 := ""
var fill := Color(0.0, 0.0, 0.0, 0.0)
var text_w := 0.0
var mode := M_REC
var _beat := 0


func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _beat = _now_beat()
    set_process(kind == K_TOPBAR or kind == K_REC_DOT)


static func _now_beat() -> int:
    return floori(Time.get_ticks_msec() / 500.0)


func _process(_delta: float) -> void:
    if not is_visible_in_tree():
        return
    var b := _now_beat()
    if b != _beat:
        _beat = b
        queue_redraw()


func _draw() -> void:
    match kind:
        K_BRACKETS:
            _brackets(Rect2(pad, size - pad * 2.0), col, arm, thick)
        K_DOSSIER:
            _dossier()
        K_RULER:
            _ruler()
        K_TOPBAR:
            _topbar()
        K_SIDE_RULES:
            _side_rules()
        K_TICKS:
            _ticks()
        K_REC_DOT:
            draw_circle(size * 0.5, maxf(size.x * 0.5 - 1.0, 1.0),
                Color(REC_RED, 1.0 if _beat % 2 == 0 else 0.30))
        K_TEXT:
            _spaced(FONT_BOLD, Vector2(0.0, size.y - 2.0), tag, 12, col, 1.5)


# ---------------------------------------------------------------- 各种形状

func _brackets(r: Rect2, c: Color, a: float, t: float) -> void:
    var tl := r.position
    var br := r.end
    var tr := Vector2(br.x, tl.y)
    var bl := Vector2(tl.x, br.y)
    draw_rect(Rect2(tl, Vector2(a, t)), c)
    draw_rect(Rect2(tl, Vector2(t, a)), c)
    draw_rect(Rect2(tr - Vector2(a, 0.0), Vector2(a, t)), c)
    draw_rect(Rect2(tr - Vector2(t, 0.0), Vector2(t, a)), c)
    draw_rect(Rect2(bl - Vector2(0.0, t), Vector2(a, t)), c)
    draw_rect(Rect2(bl - Vector2(0.0, a), Vector2(t, a)), c)
    draw_rect(Rect2(br - Vector2(a, t), Vector2(a, t)), c)
    draw_rect(Rect2(br - Vector2(t, a), Vector2(t, a)), c)


func _dossier() -> void:
    var r := Rect2(-pad, size + pad * 2.0)
    if fill.a > 0.0:
        draw_rect(r, fill)
        draw_rect(r, Color(col.r, col.g, col.b, 0.30), false, 1.0)
    var strip := minf(96.0, r.size.x)
    draw_rect(Rect2(r.position, Vector2(strip, 3.0)), Color(col.r, col.g, col.b, 0.95))
    if r.size.x > strip:
        draw_rect(Rect2(r.position + Vector2(strip, 0.0), Vector2(r.size.x - strip, 1.0)),
            Color(col.r, col.g, col.b, 0.28))
    # 右上角的斜纹：落在面板顶部 15px 内边距里，不压任何内容
    var x := r.end.x - 70.0
    while x < r.end.x - 8.0:
        draw_line(Vector2(x, r.position.y + 8.0), Vector2(x + 6.0, r.position.y + 2.0),
            Color(col.r, col.g, col.b, 0.35), 1.0)
        x += 7.0
    _brackets(r.grow(5.0), Color(col.r, col.g, col.b, 0.85), 14.0, 2.0)
    if tag != "":
        _spaced(FONT_BOLD, Vector2(r.position.x + 2.0, r.position.y - 11.0), tag, 12,
            Color(col.r, col.g, col.b, 0.95), 2.0)
    if tag2 != "":
        draw_string(FONT_REG, Vector2(r.end.x - 302.0, r.position.y - 11.0), tag2,
            HORIZONTAL_ALIGNMENT_RIGHT, 300.0, 12, Color(MUTED, 0.9))


func _ruler() -> void:
    var y := 150.0
    var i := 0
    while y <= size.y - 150.0:
        var major := i % 5 == 0
        var l := 9.0 if major else 4.0
        var c := Color(col.r, col.g, col.b, 0.30 if major else 0.14)
        draw_line(Vector2(10.0, y), Vector2(10.0 + l, y), c, 1.0)
        draw_line(Vector2(size.x - 10.0, y), Vector2(size.x - 10.0 - l, y), c, 1.0)
        y += 14.0
        i += 1


func _topbar() -> void:
    var y := 15.0
    var x := 0.0
    var on := _beat % 2 == 0
    if mode == M_PAUSE:
        draw_rect(Rect2(x, y - 11.0, 3.5, 12.0), col)
        draw_rect(Rect2(x + 7.0, y - 11.0, 3.5, 12.0), col)
    elif mode == M_PLAY:
        draw_colored_polygon(PackedVector2Array([
            Vector2(x, y - 11.0), Vector2(x + 11.0, y - 5.0), Vector2(x, y + 1.0)]), col)
    else:
        draw_circle(Vector2(x + 5.0, y - 5.0), 4.5, Color(REC_RED, 1.0 if on else 0.28))
    x += 20.0
    var head := "REC"
    if mode == M_PAUSE:
        head = "PAUSED"
    elif mode == M_PLAY:
        head = "PLAYBACK"
    x = _spaced(FONT_BOLD, Vector2(x, y), head, 13, Color(INK, 0.95), 2.0) + 12.0
    x = _spaced(FONT_REG, Vector2(x, y), Time.get_time_string_from_system(), 13,
        Color(INK, 0.70), 1.0) + 14.0
    if tag != "":
        draw_string(FONT_REG, Vector2(x, y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13,
            Color(MUTED, 0.9))
    # 右侧：电量格 + 一句状态
    var bx := size.x - 30.0
    draw_rect(Rect2(bx, y - 11.0, 24.0, 11.0), Color(INK, 0.55), false, 1.0)
    draw_rect(Rect2(bx + 24.0, y - 8.0, 2.5, 5.0), Color(INK, 0.55))
    for i in 3:
        draw_rect(Rect2(bx + 2.0 + i * 7.0, y - 9.0, 5.0, 7.0), Color(INK, 0.60))
    if tag2 != "":
        draw_string(FONT_REG, Vector2(bx - 312.0, y), tag2, HORIZONTAL_ALIGNMENT_RIGHT,
            300.0, 13, Color(MUTED, 0.9))


func _side_rules() -> void:
    var cx := size.x * 0.5
    var cy := size.y * 0.5
    var half := text_w * 0.5 + 18.0
    var run := 84.0
    var c := Color(col.r, col.g, col.b, 0.60)
    draw_line(Vector2(cx - half - run, cy), Vector2(cx - half, cy), c, 1.0)
    draw_line(Vector2(cx + half, cy), Vector2(cx + half + run, cy), c, 1.0)
    for s in [-1.0, 1.0]:
        var ex: float = cx + float(s) * half
        draw_colored_polygon(PackedVector2Array([
            Vector2(ex, cy - 3.0), Vector2(ex - float(s) * 5.0, cy), Vector2(ex, cy + 3.0)]), c)


func _ticks() -> void:
    for i in range(1, 10):
        var x := size.x * float(i) / 10.0
        draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0.0, 0.0, 0.0, 0.55), 1.0)


## 带字距的 draw_string（Godot 的 draw_string 没有字距参数）；返回写完后的 x
func _spaced(font: Font, pos: Vector2, text: String, fs: int, c: Color, sp: float) -> float:
    var x := pos.x
    for ch in text:
        draw_string(font, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, c)
        x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x + sp
    return x
