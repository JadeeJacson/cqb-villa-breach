extends RefCounted
## UI 排版基座：字体、字号、颜色、描边、摆位，以及**量排版的那把尺**。
##
## 为什么要有它：2026-10-10 那轮体检量出来，全项目散着 18 种字号、每块面板各抄一份
## StyleBox、"居中"有三种写法（其中两种把左上角当成了中心，交互提示因此偏右 250px）。
## 这里把这几样收成一处，并且把判据写成能跑的 `audit()` —— 排版这种事，
## 没有尺子就会一直"看着还行"。
##
## 不注册 class_name：与 scenarios.gd / achievements.gd 同一条约定 ——
## headless 跑回归时全局类表可能没刷新，引用方一律 preload。

const FONT_REG := preload("res://fonts/NotoSansSC-Regular.ttf")
const FONT_BOLD := preload("res://fonts/NotoSansSC-Bold.ttf")

## 设计帧：所有绝对坐标都按这一帧摆，窗口拉伸走 project.godot 的 canvas_items + keep
const FRAME := Vector2(1280, 720)
const MARGIN := 24.0    # 四边同一个数（HUD 与菜单共用一条边距）

# ============================================================
#  字号：五档正文 + 一档展示（原来满屏是 13~150 共 18 种）
# ============================================================

const S_TINY := 15      # 键位表、面板里的说明性小字
const S_BODY := 17      # 正文：feed、面板行、投掷物计数
const S_LEAD := 20      # 每个分区的主行：目标、武器名、交互提示
const S_TITLE := 26     # 面板标题、简报抬头
const S_NUM := 46       # 要一眼看见的数：弹药
const S_HERO := 64      # 游戏标题（主菜单那一行）
const S_DISPLAY := 110  # 结算屏那个评级大字母

# ============================================================
#  颜色：语义化，一个色一个意思（原来同一份琥珀色既给击毙也给剧情电台）
# ============================================================

const INK := Color(0.92, 0.90, 0.87)        # 主文本
const MUTED := Color(0.60, 0.64, 0.70)      # 次级：不需要现在反应的说明
const OK := Color(0.47, 0.76, 0.52)         # 友军/办成了
const WARN := Color(0.91, 0.71, 0.29)       # 要你动手
const DANGER := Color(0.85, 0.33, 0.29)     # 要出事
const GOLD := Color(0.85, 0.76, 0.55)       # 荣誉：成就、解锁、评级

const SHADOW := Color(0.0, 0.0, 0.0, 0.78)  # 描边色：HUD 压在 3D 场景上靠它

# ============================================================
#  控件工厂
# ============================================================

## 给任意文本控件上字体、字号、颜色与描边。描边是 HUD 的命：
## 体检帧里 26px 的简报字压过亮灰地面就糊，纯靠这层黑边救回来。
static func ink(c: Control, sz: int, col: Color, bold := false, outline := 0) -> void:
    c.add_theme_font_override("font", FONT_BOLD if bold else FONT_REG)
    c.add_theme_font_size_override("font_size", sz)
    c.add_theme_color_override("font_color", col)
    if outline > 0:
        c.add_theme_constant_override("outline_size", outline)
        c.add_theme_color_override("font_outline_color", SHADOW)
    else:
        c.add_theme_constant_override("outline_size", 0)


## 绝对摆位的 Label（pos 是**左上角**）。要居中请用 `label_c`。
static func label(parent: Node, text: String, sz: int, col: Color, pos: Vector2,
        box: Vector2, align := HORIZONTAL_ALIGNMENT_LEFT,
        bold := false, outline := 0) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(12).replace("\n", "⏎")
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.text = text
    ink(l, sz, col, bold, outline)
    l.position = pos
    l.size = box
    l.horizontal_alignment = align
    parent.add_child(l)
    return l


## 真·居中：cx 是**中心**，框对称地架在 cx 上，并把这个事实记进 meta 让 `audit()` 钉住。
## 之前"640 当左上角"那类错位（交互提示偏右 250px、倒计时行出屏 160px）从此没有第二次机会。
static func label_c(parent: Node, text: String, sz: int, col: Color, cx: float, y: float,
        w: float, h := 0.0, bold := false, outline := 0) -> Label:
    var hh := h if h > 0.0 else sz + 10.0
    var l := label(parent, text, sz, col, Vector2(cx - w * 0.5, y), Vector2(w, hh),
        HORIZONTAL_ALIGNMENT_CENTER, bold, outline)
    l.set_meta("cx", cx)
    return l


## 面板底：一处定义，五块面板共用（原来每块各抄一份 StyleBoxFlat）
static func panel_style(bg := Color(0.04, 0.05, 0.08, 0.97),
        border := Color(0.40, 0.42, 0.45), radius := 6, pad := 24.0) -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = bg
    sb.border_color = border
    sb.set_border_width_all(2)
    sb.set_corner_radius_all(radius)
    sb.content_margin_left = pad
    sb.content_margin_right = pad
    sb.content_margin_top = pad * 0.6
    sb.content_margin_bottom = pad * 0.6
    return sb


const BTN_BG := Color(0.08, 0.10, 0.14, 0.80)
const BTN_EDGE := Color(0.35, 0.38, 0.42)
const BTN_EDGE_HI := Color(0.95, 0.80, 0.40)


## 按钮工厂。宽度由**调用方给的容器**决定，绝不让文字把按钮撑大 ——
## 主菜单那列按钮中心量出来是 642/700/663/640…，就是文字撑破了 `pos-(w/2,0)` 的居中假设。
static func button(parent: Node, text: String, sz := S_LEAD, pad := 8.0) -> Button:
    var b := Button.new()
    b.name = "B:" + text.left(10)
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    b.add_theme_font_override("font", FONT_REG)
    b.add_theme_font_size_override("font_size", sz)
    b.add_theme_color_override("font_color", Color(0.88, 0.90, 0.92))
    b.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.55))
    b.add_theme_color_override("font_pressed_color", Color(1.0, 0.82, 0.40))
    b.add_theme_color_override("font_disabled_color", Color(0.46, 0.48, 0.52))
    var sb := StyleBoxFlat.new()
    sb.bg_color = BTN_BG
    sb.border_color = BTN_EDGE
    sb.set_border_width_all(1)
    sb.set_corner_radius_all(3)
    sb.content_margin_left = 22.0
    sb.content_margin_right = 22.0
    sb.content_margin_top = pad
    sb.content_margin_bottom = pad
    b.add_theme_stylebox_override("normal", sb)
    b.add_theme_stylebox_override("hover", _btn_state(sb, BTN_EDGE_HI))
    b.add_theme_stylebox_override("pressed", _btn_state(sb, BTN_EDGE_HI, Color(0.14, 0.13, 0.10, 0.85)))
    b.add_theme_stylebox_override("disabled", _btn_state(sb, Color(0.22, 0.24, 0.27)))
    parent.add_child(b)
    return b


static func _btn_state(base: StyleBoxFlat, edge: Color, bg := Color()) -> StyleBoxFlat:
    var s := base.duplicate()
    s.border_color = edge
    if bg.a > 0.0:
        s.bg_color = bg
    return s


# ============================================================
#  那把尺
# ============================================================
#
# 判据四条，全部可跑：
#   撑破 —— 控件的最小尺寸大过它被给的框（文字挤出按钮、多行挤出框都算）；
#   出屏 —— 文字实际画到的横向区间越出 [0, FRAME.x]；
#   偏心 —— 用 `label_c` 立的居中框，中心必须还在 cx 上（±1px）；
#   压叠 —— 两个都带文字、且都可见的框相交（右上角那块地四家抢，就是这么抓的）。
#
# 返回的是给人看的句子，`verify.gd` 断言它是空的，`shot_ui.gd` 把它打进日志。

static func audit(root: Node, frame := FRAME, check_overlap := true) -> Array[String]:
    var out: Array[String] = []
    var boxes: Array = []
    _audit_walk(root, out, boxes, frame)
    if check_overlap:
        _audit_overlap(out, boxes)
    return out


static func _audit_walk(n: Node, out: Array[String], boxes: Array, frame: Vector2) -> void:
    for c in n.get_children():
        # 藏起来的子树整个跳过：没打开的面板不该跟当前屏幕上的字算压叠。
        # 每块面板由调用方在**它显示出来的那一刻**单独量一次（见 tests/shot_ui.gd）。
        if not c.visible:
            continue
        if c is Label or c is Button or c is RichTextLabel:
            _audit_one(c, out, boxes, frame)
        _audit_walk(c, out, boxes, frame)


static func _audit_one(c: Control, out: Array[String], boxes: Array, frame: Vector2) -> void:
    var txt := ""
    if c is RichTextLabel:
        # 报给人看的是字，不是标签：[b][font_size=26]… 这种整串贴上去没法读
        txt = _plain((c as RichTextLabel).text)
    else:
        txt = (c as Button).text if c is Button else (c as Label).text
    if txt.strip_edges() == "":
        return
    var box := Rect2(c.global_position, c.size)
    var mins := c.get_combined_minimum_size()
    var what := ("按钮" if c is Button else ("富文本" if c is RichTextLabel else "文本"))
    var tag := "%s「%s」" % [what, txt.left(18).replace("\n", "⏎")]
    if mins.x > box.size.x + 0.5 or mins.y > box.size.y + 0.5:
        out.append("%s被内容撑破：框 %.0f×%.0f，至少要 %.0f×%.0f" % [
            tag, box.size.x, box.size.y, mins.x, mins.y])
    var dr := drawn_rect(c, txt)
    if dr.position.x < -0.5 or dr.position.y < -0.5 \
            or dr.end.x > frame.x + 0.5 or dr.end.y > frame.y + 0.5:
        out.append("%s画出屏幕：字占 [%d,%d]→[%d,%d]（帧 %.0f×%.0f）" % [
            tag, dr.position.x, dr.position.y, dr.end.x, dr.end.y, frame.x, frame.y])
    if c.has_meta("cx"):
        var cx := float(c.get_meta("cx"))
        if absf(box.position.x + box.size.x * 0.5 - cx) > 1.0:
            out.append("%s说好的中心 %.0f，实际中心 %.0f" % [tag, cx, box.position.x + box.size.x * 0.5])
    elif _centered(c) and c is Label:
        # 居中对齐却不声明居中于谁 —— 「position=640 当成中心」那类错位就是这么来的。
        # 要求走 label_c：它把 cx 记进 meta，于是"居中"变成可判定的。
        out.append("%s是居中文本但没声明中心（改用 label_c，把 cx 写清楚）" % tag)
    boxes.append([dr, txt.left(14).replace("\n", "⏎")])


## 文字**真的画出来**那块矩形：框相交不等于字相交（标题框 1000 宽而字只有 465 宽），
## 压叠与出屏两条判据必须用它，否则满屏假警报。
static func drawn_rect(c: Control, txt: String) -> Rect2:
    var box := Rect2(c.global_position, c.size)
    var mins := c.get_combined_minimum_size()
    var wraps := (c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF) \
        or (c is RichTextLabel)
    var w: float = box.size.x if wraps else maxf(mins.x, 0.0)
    var h: float = maxf(mins.y, 0.0)
    var align := HORIZONTAL_ALIGNMENT_LEFT
    if c is Label:
        align = (c as Label).horizontal_alignment
    elif c is Button or c is RichTextLabel:
        align = HORIZONTAL_ALIGNMENT_CENTER
    var x0 := box.position.x
    if align == HORIZONTAL_ALIGNMENT_CENTER:
        x0 += (box.size.x - w) * 0.5
    elif align == HORIZONTAL_ALIGNMENT_RIGHT:
        x0 += box.size.x - w
    var dr := Rect2(x0, box.position.y, w, h)
    # 装在滚动容器里的东西按**滚动口**裁一刀：成就目录的 RichTextLabel 自己就是 1050 高
    # （fit_content + ScrollContainer 就是这么商量的），可玩家一次只看得见那 400。
    var host := _scroll_host(c)
    if host != null:
        var win := Rect2(host.global_position, host.size)
        if win.intersects(dr):
            dr = win.intersection(dr)
    return dr


static func _scroll_host(c: Node) -> Control:
    var p := c.get_parent()
    while p != null:
        if p is ScrollContainer:
            return p as Control
        p = p.get_parent()
    return null


static func _centered(c: Control) -> bool:
    return c is Label and (c as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER


## 去掉 bbcode 标签，只留给人读的那段字（量宽度不用它，只有报表用）
static func _plain(s: String) -> String:
    var out := ""
    var in_tag := false
    for ch in s:
        if ch == "[":
            in_tag = true
        elif ch == "]":
            in_tag = false
        elif not in_tag:
            out += ch
    return out


## 压叠：只报"两个都有字、且真的相交"的对，装饰件（准星、底框）不参与。
static func _audit_overlap(out: Array[String], boxes: Array) -> void:
    for i in boxes.size():
        for j in range(i + 1, boxes.size()):
            var a: Rect2 = boxes[i][0]
            var b: Rect2 = boxes[j][0]
            if a.size.x <= 0.0 or b.size.x <= 0.0:
                continue
            var ov := a.intersection(b)
            if ov.size.x > 6.0 and ov.size.y > 6.0:
                out.append("文字块压叠：「%s」[%d,%d] × 「%s」[%d,%d]，相交 %.0f×%.0f" % [
                    boxes[i][1], a.position.x, a.position.y,
                    boxes[j][1], b.position.x, b.position.y, ov.size.x, ov.size.y])


## 文字真实宽度（多行取最宽那行）。autowrap 的控件按框宽折，所以这里一律按不折行量。
static func text_width(c: Control, txt: String) -> float:
    var f := c.get_theme_font("font")
    var fs := c.get_theme_font_size("font_size")
    if f == null:
        return 0.0
    var w := 0.0
    for ln in txt.split("\n"):
        w = maxf(w, f.get_string_size(String(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
    if c is Button:
        var sb := c.get_theme_stylebox("normal") as StyleBoxFlat
        if sb != null:
            w += sb.content_margin_left + sb.content_margin_right
    return w


## 一行两列的表（结算统计、键位表都靠它，不再用空格堆假表格）
static func grid(cols := 2, sep := Vector2(18, 6)) -> GridContainer:
    var g := GridContainer.new()
    g.columns = cols
    g.add_theme_constant_override("h_separation", int(sep.x))
    g.add_theme_constant_override("v_separation", int(sep.y))
    return g


## 往表里塞一行：第一列右对齐（标签），第二列左对齐（值）——中文表格唯一能对齐的办法
static func grid_row(g: GridContainer, key: String, val: String,
        sz := S_BODY, col := INK, val_col := INK) -> void:
    var a := Label.new()
    a.text = key
    a.mouse_filter = Control.MOUSE_FILTER_IGNORE
    a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    ink(a, sz, MUTED)
    var b := Label.new()
    b.text = val
    b.mouse_filter = Control.MOUSE_FILTER_IGNORE
    ink(b, sz, val_col)
    g.add_child(a)
    g.add_child(b)
