extends ScrollContainer
## Existing exhibition panels become one scrollable column in a short/narrow
## window. No duplicate controls, alternate actions, or frame polling.
var _overlay:Control
var _panels:Array[Control]
var _column:=VBoxContainer.new()
var _compact:=false
var _saved:Array[Dictionary]=[]
var _shown:=true

func install(overlay:Control, panels:Array[Control])->void:
    name="CompactControls"
    _overlay=overlay;_panels=panels
    overlay.add_child(self)
    horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    follow_focus=true
    mouse_filter=Control.MOUSE_FILTER_STOP
    focus_mode=Control.FOCUS_NONE
    set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
    offset_left=10;offset_top=10;offset_right=306;offset_bottom=-10
    _column.name="ExhibitPanelColumn"
    _column.add_theme_constant_override("separation",6)
    _column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    add_child(_column);hide()
    overlay.resized.connect(_sync)
    _sync()

func set_panels_shown(shown:bool)->void:
    _shown=shown;visible=_compact and _shown
    if visible:call_deferred("_reveal_focus")

func _reveal_focus()->void:
    var current:=get_viewport().gui_get_focus_owner()
    if not visible or current==null or not is_ancestor_of(current):return
    # Scroll is integral but DPI-scaled control coordinates may be fractional.
    # Keep the focus rectangle safely inside the viewport after resizing.
    var button:=current.get_global_rect()
    var viewport_rect:=get_global_rect().grow(-2)
    if button.end.y>viewport_rect.end.y:
        scroll_vertical+=ceili(button.end.y-viewport_rect.end.y)
    elif button.position.y<viewport_rect.position.y:
        scroll_vertical-=ceili(viewport_rect.position.y-button.position.y)

func _sync()->void:
    var small:=_overlay.size.x<860 or _overlay.size.y<690
    if _compact==small:
        if small:call_deferred("_reveal_focus")
        return
    _compact=small
    var focus:=get_viewport().gui_get_focus_owner()
    var restore_focus:=false
    for p in _panels:
        if focus!=null and p.is_ancestor_of(focus):restore_focus=true
    if small:
        _saved.clear()
        for p in _panels:
            var data:={"index":p.get_index(),"anchors":[],"offsets":[]}
            for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
                data.anchors.append(p.get_anchor(side));data.offsets.append(p.get_offset(side))
            _saved.append(data)
        for p in _panels:p.reparent(_column,false)
    else:
        for i in _panels.size():
            var p:=_panels[i];var data:=_saved[i]
            p.reparent(_overlay,false);_overlay.move_child(p,data.index)
            for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:p.set_anchor(side,data.anchors[side])
            for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:p.set_offset(side,data.offsets[side])
    visible=small and _shown
    if restore_focus and focus.is_visible_in_tree():
        focus.grab_focus()
        if small:call_deferred("_reveal_focus")
