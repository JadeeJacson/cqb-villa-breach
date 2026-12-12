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
## 展示层的拉丁与数字：Barlow Condensed SemiBold（OFL 1.1，许可证随字体入库）。
## 它字库里没有中文，**必须**带 fallback —— 中文与缺字落回 Noto；行的上下高度取
## 两层里高的那个（实测与纯 Noto 逐字相同，版式不会因为换字面而上下抖）。
const FONT_LATIN := preload("res://fonts/BarlowCondensed-SemiBold.ttf")
## 关掉就是「全 Noto」：出对照图、以及制作人觉得不好看时一条常量退回。
static var latin_enabled := true
static var _latin_reg: FontVariation = null
static var _latin_bold: FontVariation = null
## 装饰层（边角括号 / 档案卡抬头 / 机位栏…）。纯绘制，不进 audit，见该文件头注释
const Deco := preload("res://scripts/ui/ui_deco.gd")

## 设计帧：所有绝对坐标都按这一帧摆，窗口拉伸走 project.godot 的 canvas_items + keep
const FRAME := Vector2(1280, 720)
const MARGIN := 24.0    # 四边同一个数（HUD 与菜单共用一条边距）

## 游戏名（2026-12-07 制作人改名）。窗口标题在 loading_gate 里按这个设，
## 主菜单那一行也读这里 —— 名字只存一处，改名不会漏掉某个界面。
const GAME_TITLE := "夜入"
const GAME_TITLE_LATIN := "NIGHT ENTRY"
const GAME_TITLE_FULL := "夜入 · NIGHT ENTRY"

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

# ---- 风格化（2026-10-22）：「夜间机位 / 行动档案」----
# 一个强调色（琥珀）+ 一个状态色（REC 红），其余全是冷灰黑。琥珀只给「当前焦点」与框线，
# 不拿它表达任何战术语义（战术语义仍只走上面的 OK / WARN / DANGER / GOLD）。
const AMBER := Color(0.95, 0.78, 0.36)
const AMBER_DIM := Color(0.95, 0.78, 0.36, 0.55)
const REC_RED := Color(0.88, 0.20, 0.18)
const PANEL_BG := Color(0.035, 0.045, 0.065, 0.97)
const PANEL_EDGE := Color(0.26, 0.29, 0.34)

# ---- 方向 C（2026-12-07 拍板）：电影感 ----
# 抽屉/面板的整块深色底（不靠描边和圆角分开层级），以及「这条现在不能选」的灰。
const SCRIM := Color(0.02, 0.03, 0.04)
const DIM := Color(0.44, 0.47, 0.51)

# ============================================================
#  控件工厂
# ============================================================

## 展示层字体：窄体管拉丁与数字，中文落回 Noto（bold 决定回退到哪一份）。
static func latin(bold := false) -> Font:
    if bold:
        if _latin_bold == null:
            _latin_bold = FontVariation.new()
            _latin_bold.base_font = FONT_LATIN
            _latin_bold.fallbacks = [FONT_BOLD]
        return _latin_bold
    if _latin_reg == null:
        _latin_reg = FontVariation.new()
        _latin_reg.base_font = FONT_LATIN
        _latin_reg.fallbacks = [FONT_REG]
    return _latin_reg


## 给任意文本控件上字体、字号、颜色与描边。描边是 HUD 的命：
## 体检帧里 26px 的简报字压过亮灰地面就糊，纯靠这层黑边救回来。
##
## 展示档（S_NUM 46px 起）走窄体拉丁：弹药数、评级字母这类「一眼要认出来」的字。
## 正文档不动 —— 正文里中文占绝大多数，换字面只会让同一屏出现两种数字。
static func ink(c: Control, sz: int, col: Color, bold := false, outline := 0) -> void:
    var face: Font = FONT_BOLD if bold else FONT_REG
    if latin_enabled and sz >= S_NUM:
        face = latin(bold)
    c.add_theme_font_override("font", face)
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
    sb.set_border_width_all(1)
    sb.set_corner_radius_all(mini(radius, 3))
    sb.content_margin_left = pad
    sb.content_margin_right = pad
    sb.content_margin_top = pad * 0.6
    sb.content_margin_bottom = pad * 0.6
    return sb


## 抽屉底：整块不透明深色 + 只留一条极淡的左边线。
## 与 panel_style 的区别在语义上：面板是"浮在画面上的一块"，抽屉是"从右边推出来盖住画面"，
## 所以它不透明、不圆角、不描四边。
static func drawer_style() -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = Color(SCRIM, 1.0)
    sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
    sb.border_width_left = 1
    sb.set_corner_radius_all(0)
    sb.content_margin_left = 34.0
    sb.content_margin_right = 34.0
    sb.content_margin_top = 28.0
    sb.content_margin_bottom = 28.0
    return sb


## 按钮工厂。宽度由**调用方给的容器**决定，绝不让文字把按钮撑大 ——
## 主菜单那列按钮中心量出来是 642/700/663/640…，就是文字撑破了 `pos-(w/2,0)` 的居中假设。
##
## 2026-12-07（方向 C 拍板）：颜色与五种状态的底板全部出自 res://ui/theme.tres，
## 这里不再各抄一份 StyleBox —— 抄一份就等于样式有两处，改一处另一处不会跟着动。
## `variation` 填 theme.tres 里的类型变体名（MenuItem / PrimaryButton / LinkItem /
## PanelButton / ConfigArrow）；留空就是基础 Button。`sz` 传 -1 表示字号也交给变体。
static func button(parent: Node, text: String, sz := S_LEAD,
        variation := &"") -> Button:
    var b := Button.new()
    b.name = "B:" + text.left(10)
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    if variation != &"":
        b.theme_type_variation = variation
    if sz > 0:
        b.add_theme_font_size_override("font_size", sz)
    parent.add_child(b)
    return b


## 只挂主题变体的 Label：字号 / 颜色 / 字距 / 阴影全由 theme.tres 决定。
## 与 `label()` 的分工：label() 是"这一处我要指定的颜色和字号"，tlabel 是"这一处我要那套样式"。
## 居中时必须把 cx 传进来 —— audit 的偏心判据靠这个 meta 才量得出"到底正不正"。
##
## 唯一的例外是**字体**：抬头 / 副标题 / 大标题这三个变体的拉丁部分换成窄体
## （见 `_pair_font`），所以这三个变体上会有一条 font override。
static func tlabel(parent: Node, text: String, variation: StringName, pos: Vector2,
        box: Vector2, align := HORIZONTAL_ALIGNMENT_LEFT, cx := -1.0) -> Label:
    var l := Label.new()
    l.name = "L:" + text.left(12).replace("\n", "⏎")
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    l.text = text
    l.theme_type_variation = variation
    l.position = pos
    l.size = box
    l.horizontal_alignment = align
    if cx >= 0.0:
        l.set_meta("cx", cx)
    parent.add_child(l)
    pair_font(l, variation)
    return l


## 展示层变体（抬头 / 副标题 / 大标题）的字体配对：拉丁与数字走窄体，中文落回变体自己那份。
## `tlabel()` 内部已经调过；**自己 new Label 再挂变体**的页面（旅馆选择页、主菜单容器里的字）
## 调这一句，否则同一屏里会出现两种拉丁字面。
## 标签必须已经在树上 —— `get_theme_font()` 要沿树往上找主题。
static func pair_font(l: Label, variation: StringName) -> void:
    if not latin_enabled:
        return
    if variation != &"HeaderLabel" and variation != &"SubtitleLabel" \
            and variation != &"HeroLabel":
        return
    var base := l.get_theme_font("font")
    if base == null:
        return
    var fv := FontVariation.new()
    fv.base_font = FONT_LATIN
    fv.fallbacks = [base]
    if base is FontVariation:
        fv.spacing_glyph = (base as FontVariation).spacing_glyph
    l.add_theme_font_override("font", fv)


## 一侧压暗：横向线性渐变，左浓右淡（或反过来），用来把 3D 背景让给文字那一侧。
## offsets 必须显式给 —— Gradient 只写 colors 时 offsets 退化成 [0,1]，
## 第三个色标会被静默丢掉，整块渐变变成"几乎均匀的深色 + 一条硬边"（2026-12-07 实测）。
static func scrim(parent: Node, from_left := true, strength := 0.92,
        reach := 0.72) -> TextureRect:
    var g := Gradient.new()
    g.offsets = PackedFloat32Array([0.0, reach * 0.55, reach, 1.0])
    g.colors = PackedColorArray([
        Color(SCRIM, strength), Color(SCRIM, strength * 0.80),
        Color(SCRIM, strength * 0.22), Color(SCRIM, 0.0)])
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill_from = Vector2(0.0, 0.0)
    gt.fill_to = Vector2(1.0, 0.0) if from_left else Vector2(0.0, 0.0)
    gt.width = 512
    gt.height = 4
    var t := TextureRect.new()
    t.name = "压暗"
    t.texture = gt
    t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    t.stretch_mode = TextureRect.STRETCH_SCALE
    t.mouse_filter = Control.MOUSE_FILTER_IGNORE
    t.set_anchors_preset(Control.PRESET_FULL_RECT)
    parent.add_child(t)
    return t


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
        if (c is CanvasItem or c is CanvasLayer or c is Node3D) and not c.visible:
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
        or (c is Button and (c as Button).autowrap_mode != TextServer.AUTOWRAP_OFF) \
        or (c is RichTextLabel)
    var w: float = box.size.x if wraps else maxf(mins.x, 0.0)
    var h: float = maxf(mins.y, 0.0)
    var align := HORIZONTAL_ALIGNMENT_LEFT
    # 按钮的字画在**内容区**里（底板内边距以内），不是画在整块框里：
    # 左对齐的条目字在框左缘往里 18px，量错了会把压叠判成"没交叠"；
    # 竖向同理 —— 键位表那排按钮行距 32px 而最小高度 40px，按整块框量会报相邻两行压叠 9px，
    # 可字只有 24px 高、上下各留 8px，实际一个字都没碰到。
    # Label 不动：它的竖向对齐有顶/中/底三档，旧的量法已经在四块界面上验过了。
    var ml := 0.0
    var mr := 0.0
    var mt := 0.0
    var mb := 0.0
    var is_btn := false
    if c is Label:
        align = (c as Label).horizontal_alignment
    elif c is Button:
        is_btn = true
        var b := c as Button
        align = b.alignment
        var sb := b.get_theme_stylebox("normal")
        if sb != null:
            ml = sb.get_margin(SIDE_LEFT)
            mr = sb.get_margin(SIDE_RIGHT)
            mt = sb.get_margin(SIDE_TOP)
            mb = sb.get_margin(SIDE_BOTTOM)
        w = maxf(w - ml - mr, 0.0)
        h = maxf(h - mt - mb, 0.0)
    elif c is RichTextLabel:
        align = HORIZONTAL_ALIGNMENT_CENTER
    var avail := box.size.x - ml - mr
    var x0 := box.position.x + ml
    if align == HORIZONTAL_ALIGNMENT_CENTER:
        x0 += (avail - w) * 0.5
    elif align == HORIZONTAL_ALIGNMENT_RIGHT:
        x0 += avail - w
    var y0 := box.position.y
    if is_btn:
        y0 += mt + (box.size.y - mt - mb - h) * 0.5
    var dr := Rect2(x0, y0, w, h)
    # 装在滚动容器里的东西按**滚动口**裁一刀：成就目录的 RichTextLabel 自己就是 1050 高
    # （fit_content + ScrollContainer 就是这么商量的），可玩家一次只看得见那 400。
    var host := _scroll_host(c)
    if host != null:
        var win := Rect2(host.global_position, host.size)
        # Fully clipped rows draw no text. Preserve the viewport origin for bounds checks.
        dr = win.intersection(dr) if win.intersects(dr) else Rect2(win.position, Vector2.ZERO)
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


# ============================================================
#  风格化工厂（2026-10-22）
#  这一段全是「画」，不产生任何要读的字：audit 的四条判据一条都不受影响。
# ============================================================

## 字距。Label 本身没有字距，只能靠 FontVariation；量宽度时（text_width）会一并算进去。
static func font_spaced(bold: bool, spacing: int) -> FontVariation:
    var fv := FontVariation.new()
    fv.base_font = FONT_BOLD if bold else FONT_REG
    fv.spacing_glyph = spacing
    return fv


## 装饰节点工厂。opts 里的键必须是 ui_deco.gd 里的成员（kind 以外的：col / arm / thick /
## pad / tag / tag2 / fill / text_w / mode）。full=true 时铺满父节点（锚点 FULL_RECT）。
## 返回 Control（成员请用 `d.set("tag", ...)` 改，别直接点属性 —— 静态类型上它只是 Control）。
static func deco(parent: Node, kind: int, pos := Vector2.ZERO, sz := Vector2.ZERO,
        opts := {}, full := false) -> Control:
    var d = Deco.new()
    d.set("kind", kind)
    d.set("col", AMBER_DIM)
    for k in opts:
        d.set(String(k), opts[k])
    d.name = "装饰"
    d.mouse_filter = Control.MOUSE_FILTER_IGNORE
    if full:
        d.set_anchors_preset(Control.PRESET_FULL_RECT)
    else:
        d.position = pos
        d.size = sz
    parent.add_child(d)
    return d


static var _scan_tex: ImageTexture
static var _grab_tex: ImageTexture
static var _grab_tex_hi: ImageTexture


## 扫描线：1×4 的贴图平铺，每 4 行一条暗线。alpha 要压低，0.10 左右只是「有」。
static func scanlines(parent: Node, alpha := 0.12) -> TextureRect:
    if _scan_tex == null:
        var img := Image.create(1, 4, false, Image.FORMAT_RGBA8)
        img.fill(Color(0, 0, 0, 0))
        img.set_pixel(0, 0, Color(0, 0, 0, 1))
        _scan_tex = ImageTexture.create_from_image(img)
    var t := TextureRect.new()
    t.name = "扫描线"
    t.texture = _scan_tex
    t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    t.stretch_mode = TextureRect.STRETCH_TILE
    t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    t.mouse_filter = Control.MOUSE_FILTER_IGNORE
    t.set_anchors_preset(Control.PRESET_FULL_RECT)
    t.modulate = Color(1, 1, 1, alpha)
    parent.add_child(t)
    return t


## 暗角：径向渐变，中心透明、四角压暗。
static func vignette(parent: Node, strength := 0.5) -> TextureRect:
    var g := Gradient.new()
    g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
    g.colors = PackedColorArray([
        Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.0, 0.0, 0.02, strength)])
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill = GradientTexture2D.FILL_RADIAL
    gt.fill_from = Vector2(0.5, 0.5)
    gt.fill_to = Vector2(1.0, 1.0)
    gt.width = 256
    gt.height = 144
    var t := TextureRect.new()
    t.name = "暗角"
    t.texture = gt
    t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    t.stretch_mode = TextureRect.STRETCH_SCALE
    t.mouse_filter = Control.MOUSE_FILTER_IGNORE
    t.set_anchors_preset(Control.PRESET_FULL_RECT)
    parent.add_child(t)
    return t


## 扫描光带：一条很淡的琥珀色横带自上而下慢慢划过（取景器的「刷新」感）。
## 动画挂在 parent 的 Tween 上：parent 被暂停（暂停菜单以外的场景）它就停，不会泄漏。
static func sweep(parent: Control, period := 9.0) -> TextureRect:
    var g := Gradient.new()
    g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
    g.colors = PackedColorArray([
        Color(AMBER, 0.0), Color(AMBER, 0.06), Color(AMBER, 0.0)])
    var gt := GradientTexture2D.new()
    gt.gradient = g
    gt.fill_from = Vector2(0.0, 0.0)
    gt.fill_to = Vector2(0.0, 1.0)
    gt.width = 4
    gt.height = 128
    var t := TextureRect.new()
    t.name = "扫描光带"
    t.texture = gt
    t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    t.stretch_mode = TextureRect.STRETCH_SCALE
    t.mouse_filter = Control.MOUSE_FILTER_IGNORE
    t.position = Vector2(0.0, -160.0)
    t.size = Vector2(FRAME.x, 160.0)
    parent.add_child(t)
    var tw := parent.create_tween()
    tw.set_loops()
    tw.tween_property(t, "position:y", FRAME.y + 20.0, period).from(-160.0)
    return t


## 滑条：细槽 + 琥珀已填段 + 菱形滑块（默认主题那根灰条跟整套风格对不上）。
static func style_slider(s: HSlider) -> void:
    var groove := StyleBoxFlat.new()
    groove.bg_color = Color(0.12, 0.14, 0.18, 0.95)
    groove.set_corner_radius_all(1)
    groove.content_margin_top = 2.0
    groove.content_margin_bottom = 2.0
    var filled := groove.duplicate() as StyleBoxFlat
    filled.bg_color = Color(AMBER, 0.80)
    var filled_hi := groove.duplicate() as StyleBoxFlat
    filled_hi.bg_color = AMBER
    s.add_theme_stylebox_override("slider", groove)
    s.add_theme_stylebox_override("grabber_area", filled)
    s.add_theme_stylebox_override("grabber_area_highlight", filled_hi)
    if _grab_tex == null:
        _grab_tex = _diamond(Color(0.92, 0.90, 0.87))
        _grab_tex_hi = _diamond(AMBER)
    s.add_theme_icon_override("grabber", _grab_tex)
    s.add_theme_icon_override("grabber_highlight", _grab_tex_hi)
    s.add_theme_icon_override("grabber_disabled", _grab_tex)


static func _diamond(c: Color) -> ImageTexture:
    var n := 13
    var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
    img.fill(Color(0, 0, 0, 0))
    var mid := n >> 1
    for y in n:
        for x in n:
            if absi(x - mid) + absi(y - mid) <= mid:
                img.set_pixel(x, y, c)
    return ImageTexture.create_from_image(img)
