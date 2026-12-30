extends CanvasLayer
## Gallery controls are deliberately separate from the historical rig/debug UI.
const Ui:=preload("res://scripts/ui/ui_kit.gd")
const Keyboard:=preload("res://scripts/ui/graphics_focus.gd")
var status:Label
var frame:Button
var blink:Button
var smile:Button
var glance:Button
var wave:Button
var rest:Button
var freeze:Button
var leave:Button
var lighting:Button
const Nod := preload("res://scripts/characters/v2/portrait_nod.gd")
var _nod:Nod
var light_caption:Label
var orbit_readout:Label
# Two per-visit camera bookmarks. Do not keep a stale face-space pivot, alter
# the lens, or change pose/lighting when recalling the inspection angle.
var _marks:Dictionary={}
var _save_mark:Button
var _load_mark:Button
var _panels: Array[Control] = []
const Compact:=preload("res://scripts/characters/v2/portrait_compact_controls.gd")
var _compact:Compact
var _restore: Button
var _focus_before_hide: Control
# Exhibition-only: no processing until the visitor opts in to moving eyelids.
const BLINK_DELAYS := [3.7, 4.8, 3.1, 5.4, 4.2]
var _cadence_button: Button
var _cadence_timer: Timer
var _cadence_step := 0
var _view:Node
var _camera_sync_pending:=false
const TURN_STEP:=PI/12.0
const ELEVATION_STEP:=.10
const Lighting:=preload("res://scripts/characters/v2/portrait_studio_lights.gd")

func _label(parent:Node,id:String,value:String,size:int,color:Color)->Label:
    var l:=Label.new()
    l.name=id;l.text=value;l.mouse_filter=Control.MOUSE_FILTER_IGNORE
    Ui.ink(l,size,color)
    parent.add_child(l)
    return l

func _button(parent:Node,id:String,value:String,tip:String,action:Callable)->Button:
    var b:=Ui.button(parent,value,Ui.S_BODY)
    b.name=id;b.tooltip_text=tip;b.custom_minimum_size=Vector2(230,40)
    b.alignment=HORIZONTAL_ALIGNMENT_LEFT
    Keyboard.enable(b);b.pressed.connect(action)
    b.pressed.connect(_queue_camera_sync)
    return b

func setup(view:Node)->void:
    _view=view
    name="PortraitExhibition"
    var root:=Control.new();root.name="Overlay";root.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(root);root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var panel:=PanelContainer.new();panel.name="Guide";root.add_child(panel)
    panel.position=Vector2(24,24);panel.custom_minimum_size=Vector2(270,0)
    panel.add_theme_stylebox_override("panel",Ui.panel_style(Color(.059,.072,.079,.94),Color(.38,.41,.40),2,15))
    var stack:=VBoxContainer.new();stack.name="GuideRows";stack.add_theme_constant_override("separation",7);panel.add_child(stack)
    _label(stack,"Edition","FIGURE STUDIES     /     01",14,Color(.75,.66,.47))
    _label(stack,"ExhibitTitle","人物小像",30,Ui.INK)
    _label(stack,"Intro","看一眼站姿，再走近看表情。",16,Ui.MUTED)
    var rule:=HSeparator.new();stack.add_child(rule)
    rest=_button(stack,"GalleryRest","自然站姿     N","放下手臂，恢复自然呼吸。",view._exhibit_rest)
    wave=_button(stack,"GalleryWave","挥手问好     H","回到全身机位，挥一次手，随后自然放下。",view._exhibit_wave)
    frame=_button(stack,"GalleryFraming","近看面部     F","在原来的全身机位与眼部定位的肖像机位之间切换。",view._exhibit_frame)
    blink=_button(stack,"GalleryBlink","眨眼一次     V","演示一次眼睑闭合与张开，不改变身体姿态。",view._start_blink)
    smile=_button(stack,"GallerySmile","轻轻一笑     M","轻抬嘴角后恢复，也可以同时眨眼。",view._start_smile)
    glance=_button(stack,"GalleryGlance","看向一侧     G","双眼一起看向一侧，再回到正中。下次向另一侧看。",view._exhibit_glance)
    freeze=_button(stack,"GalleryPause","暂停身体     P","只暂停身体动作，仍可检查脸部表情。",view._exhibit_toggle_pause)
    status=_label(stack,"GalleryStatus","",15,Ui.GOLD)
    var bottom:=PanelContainer.new();bottom.name="Navigation";root.add_child(bottom)
    bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT);bottom.offset_left=24;bottom.offset_top=-177;bottom.offset_right=294;bottom.offset_bottom=-24
    bottom.add_theme_stylebox_override("panel",Ui.panel_style(Color(.059,.072,.079,.94),Color(.38,.41,.40),2,12))
    var rows:=VBoxContainer.new();bottom.add_child(rows);rows.add_theme_constant_override("separation",3)
    _label(rows,"CameraGuide","拖动转视角 · 滚轮缩放",14,Ui.MUTED)
    _button(rows,"GalleryRecenter","视角复位     R","只复位当前机位，保留正在展示的动作。",view._exhibit_recenter)
    leave=_button(rows,"GalleryClose","关闭展厅     Esc","只关闭这个独立展厅窗口。",view._exhibit_close)
    # Keep extra studio controls clear of the face and the full-height
    # actions on the left. The button is still in the ordinary Tab chain.
    var studio:=PanelContainer.new();studio.name="Studio";root.add_child(studio)
    studio.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    studio.offset_left=-265;studio.offset_right=-24;studio.offset_top=24
    studio.add_theme_stylebox_override("panel",Ui.panel_style(Color(.059,.072,.079,.94),Color(.38,.41,.40),2,12))
    var light_rows:=VBoxContainer.new();light_rows.add_theme_constant_override("separation",4);studio.add_child(light_rows)
    light_caption=_label(light_rows,"GalleryLightCaption","",15,Ui.GOLD)
    lighting=_button(light_rows,"GalleryLight","切换灯光     L","",view._exhibit_next_light)
    lighting.custom_minimum_size=Vector2(198,38)
    # Install only on the neutral artwork visible in this exhibition.
    var candidate:=Nod.new()
    if candidate.configure(view.actor.skeleton):
        _nod=candidate
        _nod.name="VoluntaryPortraitNod"
        view.actor.skeleton.add_child(_nod)
    else:
        candidate.free()
    var nod_button:=_button(light_rows,"GalleryNod","轻轻点头     J","低头示意一次，再自然抬起；不会让身体恢复播放。",_start_nod)
    nod_button.custom_minimum_size=Vector2(198,40)
    nod_button.accessibility_name="轻轻点头一次，J 键"
    nod_button.disabled=_nod==null
    _build_blink_cadence(light_rows)
    show_light(0)
    _build_orbit_controls(root)
    _panels.assign([panel,bottom,studio,root.get_node("OrbitControls")])
    var hide_button := Ui.button(light_rows,"收起面板     F2",Ui.S_BODY)
    hide_button.name="HideGalleryPanels"
    hide_button.custom_minimum_size=Vector2(198,40)
    _restore=Ui.button(root,"显示面板     F2",Ui.S_BODY)
    _restore.name="RestoreGalleryPanels"
    _restore.position=Vector2(24,24)
    _restore.custom_minimum_size=Vector2(144,40)
    _restore.hide()
    for button: Button in [hide_button,_restore]:
        Keyboard.enable(button)
        button.accessibility_name=button.text.strip_edges().replace("     ","，")
        button.tooltip_text="切换展厅面板，不改变动作、灯光或机位。"
        button.pressed.connect(_toggle_panels)
    _compact=Compact.new()
    _compact.install(root,_panels)
    _sync_camera_status()
    # Queue focus only after real layout. An unopened study has no controls in
    # the main menu and cannot steal its focus.
    rest.call_deferred("grab_focus")

# Preserve where the visitor was in the keyboard sequence without rebuilding
# any controls. The small restore button stays reachable with mouse and Tab.
func _toggle_panels()->void:
    var hiding := not _restore.visible
    if hiding:
        _focus_before_hide=get_viewport().gui_get_focus_owner()
    _restore.visible=hiding
    for panel in _panels: panel.visible=not hiding
    _compact.set_panels_shown(not hiding)
    if hiding:
        _restore.grab_focus()
    elif is_instance_valid(_focus_before_hide) and _focus_before_hide.is_visible_in_tree() and _focus_before_hide.focus_mode!=Control.FOCUS_NONE:
        _focus_before_hide.grab_focus()
    else:
        rest.grab_focus()

func _build_blink_cadence(parent: Control) -> void:
    _cadence_timer = Timer.new()
    _cadence_timer.name = "PortraitBlinkInterval"
    _cadence_timer.one_shot = true
    add_child(_cadence_timer)
    _cadence_timer.timeout.connect(_on_cadence_tick)
    _cadence_button = Ui.button(parent, "近景自动眨眼：关", Ui.S_BODY)
    _cadence_button.name = "PortraitAutoBlink"
    _cadence_button.toggle_mode = true
    _cadence_button.accessibility_name = "近景自动眨眼"
    _cadence_button.tooltip_text = "仅在面部近景中偶尔眨眼。默认关闭，不影响身体姿态。"
    _cadence_button.accessibility_description = _cadence_button.tooltip_text
    _cadence_button.custom_minimum_size = Vector2(198, 40)
    Keyboard.enable(_cadence_button)
    _cadence_button.toggled.connect(_toggle_cadence)
    # The viewer sets local visibility before updating the disabled flag.
    # Defer reconciliation until both have been applied.
    blink.visibility_changed.connect(_sync_cadence, CONNECT_DEFERRED)
    # A manual demonstration starts a fresh quiet interval.
    blink.pressed.connect(_restart_cadence)

func _toggle_cadence(enabled: bool) -> void:
    _cadence_button.text = "近景自动眨眼：开" if enabled else "近景自动眨眼：关"
    _cadence_step = 0
    _restart_cadence()

func _cadence_allowed() -> bool:
    # Local visible tracks the viewer's framing, unlike is_visible_in_tree()
    # which would stop the animation when the visitor hides the F2 overlay.
    return _cadence_button.button_pressed and blink.visible and not blink.disabled

func _sync_cadence() -> void:
    if not _cadence_allowed():
        _cadence_timer.stop()
    elif _cadence_timer.is_stopped():
        _cadence_timer.start(BLINK_DELAYS[_cadence_step])

func _restart_cadence() -> void:
    _cadence_timer.stop()
    _sync_cadence()

func _on_cadence_tick() -> void:
    if not _cadence_allowed():
        return
    _view._start_blink()
    _cadence_step = (_cadence_step + 1) % BLINK_DELAYS.size()
    _cadence_timer.start(BLINK_DELAYS[_cadence_step])

func _start_nod()->void:
    if _nod!=null:_nod.begin()

func show_light(index:int)->void:
    light_caption.text="灯光  %d / %d　%s"%[index+1,Lighting.LABELS.size(),Lighting.LABELS[index]]
    var next:int=(index+1)%Lighting.LABELS.size()
    lighting.tooltip_text=Lighting.NOTES[index]+" 下一种："+Lighting.LABELS[next]+"。"
    lighting.accessibility_name="当前"+Lighting.LABELS[index]+"，切换至"+Lighting.LABELS[next]


# Digital equivalents for every existing pointer-only camera axis, only in the
# independent neutral exhibition. Keep the old studio and exit focus order.
func _build_orbit_controls(root:Control)->void:
    var panel:=PanelContainer.new();panel.name="OrbitControls";root.add_child(panel)
    panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
    panel.offset_left=-265;panel.offset_right=-24;panel.offset_top=-283;panel.offset_bottom=-24
    panel.add_theme_stylebox_override("panel",Ui.panel_style(Color(.059,.072,.079,.94),Color(.38,.41,.40),2,12))
    var stack:=VBoxContainer.new();stack.add_theme_constant_override("separation",6);panel.add_child(stack)
    _label(stack,"OrbitTitle","观察机位",17,Ui.INK)
    orbit_readout=_label(stack,"OrbitReadout","",14,Ui.GOLD)
    var grid:=GridContainer.new();grid.columns=2
    grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",6)
    stack.add_child(grid)
    _orbit_button(grid,"OrbitLeft","左转  A","向左转动观察机位，A 键",func():_orbit(-TURN_STEP,0.0))
    _orbit_button(grid,"OrbitRight","右转  D","向右转动观察机位，D 键",func():_orbit(TURN_STEP,0.0))
    _orbit_button(grid,"OrbitUp","抬高  W","抬高观察机位，W 键",func():_orbit(0.0,ELEVATION_STEP))
    _orbit_button(grid,"OrbitDown","压低  S","压低观察机位，S 键",func():_orbit(0.0,-ELEVATION_STEP))
    _orbit_button(grid,"OrbitNear","靠近  +","靠近观察，等号或加号键",func():_zoom(-1.0))
    _orbit_button(grid,"OrbitFar","远离  −","远离观察，减号键",func():_zoom(1.0))

    _save_mark=_orbit_button(grid,"SaveAngle","记住  F3","记住当前机位的角度和距离，F3 键",_remember_angle)
    _load_mark=_orbit_button(grid,"LoadAngle","返回  F4","返回当前机位记住的角度和距离，F4 键",_recall_angle)
    # Framing updates this face-only button even when the F2 overlay is hidden.
    blink.visibility_changed.connect(_queue_camera_sync)
    _sync_marks()

func _sync_marks()->void:
    if _load_mark==null:return
    var saved:=_marks.has(blink.visible)
    var framing:="近景" if blink.visible else "全身"
    _load_mark.disabled=not saved
    _save_mark.text="更新  F3" if saved else "记住  F3"
    _save_mark.tooltip_text=("%s已记住角度。F3 更新，F4 返回。" % framing) if saved else ("%s尚未记住角度，按 F3 保存。" % framing)
    _save_mark.accessibility_description=_save_mark.tooltip_text

func _remember_angle()->void:
    _marks[blink.visible]=Vector3(_view.yaw,_view.elevation,_view.distance)
    _sync_marks()

func _recall_angle()->void:
    if not _marks.has(blink.visible):return
    var saved:Vector3=_marks[blink.visible]
    _view.yaw=saved.x
    _view.elevation=saved.y
    _view.distance=saved.z
    _view._place_camera()
    _sync_camera_status()

func _orbit_button(parent:Control,id:String,label:String,accessible:String,action:Callable)->Button:
    var button:=Ui.button(parent,label,Ui.S_BODY)
    button.name=id;button.custom_minimum_size=Vector2(100,40)
    button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    button.accessibility_name=accessible;button.tooltip_text=accessible+"。仅调整摄影机。"
    Keyboard.enable(button);button.pressed.connect(action)
    return button

func _orbit(yaw:float,elevation:float)->void:
    if not is_instance_valid(_view):return
    _view.yaw+=yaw
    # Exactly the existing pointer-drag interval; no new camera range.
    _view.elevation=clampf(_view.elevation+elevation,-.05,.60)
    _view._place_camera()
    _sync_camera_status()

func _zoom(direction:float)->void:
    if not is_instance_valid(_view):return
    _view._exhibit_zoom(direction)
    _sync_camera_status()

func _queue_camera_sync()->void:
    if not _camera_sync_pending:
        _camera_sync_pending=true
        _sync_camera_status.call_deferred()

func _sync_camera_status()->void:
    _camera_sync_pending=false
    _sync_marks()
    if orbit_readout==null or not is_instance_valid(_view):return
    var angle:=roundi(rad_to_deg(wrapf(_view.yaw,0.0,TAU)))%360
    var tilt:=roundi(rad_to_deg(_view.elevation))
    var text:="方位 %d°　俯仰 %d°　%.2fm"%[angle,tilt,_view.distance]
    if orbit_readout.text!=text:orbit_readout.text=text

# Observe real pointer and any existing recenter/frame shortcut, then update the
# camera readout after normal input dispatch. No idle/per-frame polling.
func _input(event:InputEvent)->void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
        if _cadence_allowed():
            _restart_cadence()
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        _queue_camera_sync()
    elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
        _queue_camera_sync()
    elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_F,KEY_R,KEY_H]:
        _queue_camera_sync()

# Identical digital and on-screen button callbacks. This is a gallery-only
# handler before the historical viewer's fallback unhandled-input dispatch.
func _unhandled_key_input(event:InputEvent)->void:
    if not (event is InputEventKey and event.pressed and not event.echo):return
    match event.keycode:
        KEY_F2:
            if event.is_command_or_control_pressed() or event.alt_pressed or event.shift_pressed or event.meta_pressed:return
            _toggle_panels()
        KEY_F3,KEY_F4:
            if event.is_command_or_control_pressed() or event.alt_pressed or event.shift_pressed or event.meta_pressed:return
            if event.keycode==KEY_F3:_remember_angle()
            else:_recall_angle()
        KEY_J:_start_nod()
        KEY_A:_orbit(-TURN_STEP,0.0)
        KEY_D:_orbit(TURN_STEP,0.0)
        KEY_W:_orbit(0.0,ELEVATION_STEP)
        KEY_S:_orbit(0.0,-ELEVATION_STEP)
        KEY_EQUAL,KEY_PLUS,KEY_KP_ADD:_zoom(-1.0)
        KEY_MINUS,KEY_KP_SUBTRACT:_zoom(1.0)
        KEY_R:_view._exhibit_recenter();_sync_camera_status()
        _:return
    get_viewport().set_input_as_handled()
