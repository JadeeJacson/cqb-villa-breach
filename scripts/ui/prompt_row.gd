extends Control
## 交互提示：主行 =「按住/点按」+ 键帽 + 动词，其余按法降成下面一行灰字；长按类多一条 2px 进度条。
##
## HUD 与恐怖模式共用这一份 —— 键帽长什么样、柔光多宽只在这里定义。抄一份就等于样式有两处，
## 改一处另一处不会跟着动。
##
## 为什么不是一整句：旧版把「点按 F 开一条缝 · Ctrl+F 拉向自己 · 贴门按住 F 前后走推拉 ·
## 点按 F 关门 · V 踹门 · C+F 低姿观察」同一种字重塞进一块琥珀边底板，玩家得读完全句才知道
## 现在该按哪个；底板还在画面上挖出一块硬边深色。现在只有**当下该按的那一个**上主行，
## 底板换成径向柔光，四边都是渐隐的。

const Ui := preload("res://scripts/ui/ui_kit.gd")

const ROW_H := 30.0
const BAR_Y := 35.0
const HINT_TOP := 42.0
const GAP := 8.0
const CAP_PAD := 10.0
const SCRIM_W := 860.0
const SCRIM_H := 150.0

var cx := 640.0        # 整块中心钉在哪
var top := 498.0       # 主行顶
var text := ""         # 拼好的整句（调试 / 截图工具打印用）

var prefix_label: Label
var cap: Panel
var key_label: Label
var verb_label: Label
var hints_label: Label
var bar_bg: ColorRect
var bar: ColorRect
var _scrim: TextureRect
var _shown := false
var _tween: Tween
var _last_hints: Array = []
var _progress := -1.0


func _init() -> void:
    name = "交互提示"
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    # 藏起来的时候量到的也是这块"家"，而不是 (0,0) 的空矩形 ——
    # 训练场的排版门禁要拿它和练习提示比，量到空矩形那条判据就恒真了。
    position = Vector2(cx - 320.0, top)
    size = Vector2(640.0, ROW_H)
    visible = false

    _scrim = TextureRect.new()
    _scrim.name = "提示柔光"
    _scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var g := Gradient.new()
    g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
    g.colors = PackedColorArray([Color(Ui.SCRIM, 0.62), Color(Ui.SCRIM, 0.34), Color(Ui.SCRIM, 0.0)])
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill = GradientTexture2D.FILL_RADIAL
    gt.fill_from = Vector2(0.5, 0.5)
    gt.fill_to = Vector2(1.0, 0.5)
    gt.width = 256
    gt.height = 128
    _scrim.texture = gt
    _scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    _scrim.stretch_mode = TextureRect.STRETCH_SCALE
    _scrim.position = Vector2(320.0 - SCRIM_W * 0.5, -46.0)
    _scrim.size = Vector2(SCRIM_W, SCRIM_H)
    add_child(_scrim)

    bar_bg = ColorRect.new()
    bar_bg.name = "进度条底"
    bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    bar_bg.color = Color(0.0, 0.0, 0.0, 0.55)
    bar_bg.visible = false
    add_child(bar_bg)
    bar = ColorRect.new()
    bar.name = "进度条"
    bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    bar.color = Ui.AMBER
    bar.visible = false
    add_child(bar)

    prefix_label = _make_label("提示前缀", Ui.S_BODY, Ui.MUTED)
    cap = Panel.new()
    cap.name = "键帽"
    cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var cap_sb := StyleBoxFlat.new()
    cap_sb.bg_color = Color(Ui.SCRIM, 0.82)
    cap_sb.border_color = Color(Ui.AMBER, 0.95)
    cap_sb.set_border_width_all(1)
    cap_sb.set_corner_radius_all(0)
    cap.add_theme_stylebox_override("panel", cap_sb)
    add_child(cap)
    key_label = _make_label("键名", Ui.S_BODY, Ui.AMBER, true, cap)
    verb_label = _make_label("提示动词", Ui.S_LEAD, Ui.INK, true)
    hints_label = _make_label("提示次行", Ui.S_TINY, Ui.MUTED)


## 提示里的一个字：左对齐（位置由 _layout 量出来摆），压在 3D 上必须带描边。
func _make_label(name_tag: String, sz: int, col: Color, bold := false, parent: Node = null) -> Label:
    var l := Label.new()
    l.name = name_tag
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    Ui.ink(l, sz, col, bold, 3)
    (parent if parent != null else self).add_child(l)
    return l


## 唯一入口。prefix「按住/点按」、key「F」、verb「上铐」、hints 其余按法、
## progress 长按进度（<0 = 这条提示没有进度条）。
func show_prompt(prefix: String, key: String, verb: String, hints: Array,
        progress := -1.0) -> void:
    if verb == "" and hints.is_empty():
        hide_prompt()
        return
    # 长按期间只有进度变化。复用已量好的宽度，也不重拼文本或格式化整组参数。
    if _shown and prefix_label.text == prefix and key_label.text == key and verb_label.text == verb \
            and _last_hints == hints and bar.visible == (progress >= 0.0):
        if bar.visible and progress != _progress:
            _progress = progress
            bar.size.x = bar_bg.size.x * clampf(progress, 0.0, 1.0)
        return
    _last_hints = hints.duplicate()
    _progress = progress
    text = _compose(prefix, key, verb, hints)
    prefix_label.text = prefix
    prefix_label.visible = prefix != ""
    key_label.text = key
    cap.visible = key != ""
    verb_label.text = verb
    verb_label.visible = verb != ""
    hints_label.text = "  ·  ".join(PackedStringArray(hints))
    hints_label.visible = not hints.is_empty()
    bar_bg.visible = progress >= 0.0
    bar.visible = progress >= 0.0
    _layout(progress)
    visible = true
    if not _shown:
        _shown = true
        if _tween != null and _tween.is_valid():
            _tween.kill()
        modulate.a = 0.0
        _tween = create_tween()
        _tween.tween_property(self, "modulate:a", 1.0, 0.14)


func hide_prompt() -> void:
    if not _shown:
        return
    text = ""
    visible = false
    _shown = false


func _compose(prefix: String, key: String, verb: String, hints: Array) -> String:
    var head := verb
    if key != "":
        head = (prefix + " " if prefix != "" else "") + key + " " + verb
    elif prefix != "":
        head = prefix + " " + verb
    var parts: Array = [head] if head != "" else []
    for h in hints:
        parts.append(String(h))
    return " · ".join(parts)


## 量出主行三段的总宽，整体居中到 cx；进度条与次行各自居中。
## 尺寸一律用「字的实际宽」而不是猜的常量 —— 键帽是三个字（Ctrl+F）还是一个字（F）差一倍。
func _layout(progress: float) -> void:
    var w_prefix := _fit(prefix_label)
    var w_key := _fit(key_label)
    var w_verb := _fit(verb_label)
    var row := 0.0
    if prefix_label.visible:
        row += w_prefix + GAP
    if cap.visible:
        row += w_key + CAP_PAD * 2.0 + GAP
    if verb_label.visible:
        row += w_verb
    var hints_w := _fit(hints_label) if hints_label.visible else 0.0
    var block_w := maxf(row, hints_w)
    var block_h := ROW_H
    if bar.visible:
        block_h = BAR_Y + 3.0
    if hints_label.visible:
        block_h = HINT_TOP + hints_label.size.y
    position = Vector2(cx - block_w * 0.5, top)
    size = Vector2(block_w, block_h)
    pivot_offset = Vector2(block_w * 0.5, block_h * 0.5)

    var x := (block_w - row) * 0.5
    if prefix_label.visible:
        prefix_label.position = Vector2(x, (ROW_H - prefix_label.size.y) * 0.5)
        x += w_prefix + GAP
    if cap.visible:
        var cap_w := w_key + CAP_PAD * 2.0
        cap.position = Vector2(x, 0.0)
        cap.size = Vector2(cap_w, ROW_H)
        key_label.position = Vector2(CAP_PAD, (ROW_H - key_label.size.y) * 0.5)
        x += cap_w + GAP
    if verb_label.visible:
        verb_label.position = Vector2(x, (ROW_H - verb_label.size.y) * 0.5)

    var bar_w := maxf(row, 160.0)
    bar_bg.position = Vector2((block_w - bar_w) * 0.5, BAR_Y)
    bar_bg.size = Vector2(bar_w, 2.0)
    bar.position = bar_bg.position
    bar.size = Vector2(bar_w * clampf(progress, 0.0, 1.0), 2.0)
    if hints_label.visible:
        hints_label.position = Vector2((block_w - hints_w) * 0.5, HINT_TOP)


## 文字实际的宽高回填给控件（audit 的「撑破」判据量的就是这个）。
func _fit(l: Label) -> float:
    l.size = l.get_combined_minimum_size()
    return l.size.x
