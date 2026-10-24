extends RefCounted
# Native UI constructor seam. No production fonts/decor/layout acceptance claimed.
const INK := Color.WHITE
const MUTED := Color.GRAY
static func label(parent: Node, text: String, size: int, color: Color, at: Vector2, box: Vector2) -> Label:
    var widget := Label.new()
    widget.text = text
    widget.position = at
    widget.size = box
    widget.add_theme_font_size_override("font_size",size)
    widget.add_theme_color_override("font_color",color)
    parent.add_child(widget)
    return widget
static func button(parent: Node, text: String, size: int) -> Button:
    var widget := Button.new()
    widget.text = text
    widget.focus_mode = Control.FOCUS_NONE
    widget.add_theme_font_size_override("font_size",size)
    parent.add_child(widget)
    return widget
