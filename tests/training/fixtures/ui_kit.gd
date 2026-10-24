extends RefCounted
## Test-only native factories, not official fonts or full UI acceptance.
static var FONT_REG: Font = SystemFont.new()
const INK := Color.WHITE
const GOLD := Color.YELLOW
static func label(parent: Node,text: String,size: int,color: Color,at: Vector2,box: Vector2,align := HORIZONTAL_ALIGNMENT_LEFT,_bold := false,_outline := 0) -> Label:
    var widget := Label.new()
    widget.text = text
    widget.position = at
    widget.size = box
    widget.horizontal_alignment = align
    widget.add_theme_font_size_override("font_size",size)
    widget.add_theme_color_override("font_color",color)
    parent.add_child(widget)
    return widget
static func button(parent: Node,text: String,size: int) -> Button:
    var widget := Button.new()
    widget.text = text
    widget.add_theme_font_size_override("font_size",size)
    parent.add_child(widget)
    return widget
