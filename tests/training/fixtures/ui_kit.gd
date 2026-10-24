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
# Explicit native style seam matching the production factory signature.
# These colors/fonts do not certify production rendering or UI layout.
const PANEL_BG := Color(0.035,0.045,0.065,0.97)
const PANEL_EDGE := Color(0.26,0.29,0.34)
static func panel_style(bg := Color(0.04,0.05,0.08,0.97),border := Color(0.4,0.42,0.45),radius := 6,pad := 24.0) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color=bg
    style.border_color=border
    style.set_border_width_all(1)
    style.set_corner_radius_all(mini(radius,3))
    style.content_margin_left=pad
    style.content_margin_right=pad
    style.content_margin_top=pad*0.6
    style.content_margin_bottom=pad*0.6
    return style

static func ink(control: Control,size: int,color: Color,_bold := false,_outline := 0) -> void:
    control.add_theme_font_size_override("font_size",size)
    control.add_theme_color_override("font_color",color)
