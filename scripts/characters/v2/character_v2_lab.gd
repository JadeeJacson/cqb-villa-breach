extends Node3D
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
signal exhibit_close_requested
@export var portrait_exhibit:=false
const ExhibitUi:=preload("res://scripts/characters/v2/portrait_exhibit_ui.gd")
const StudioLamps:=preload("res://scripts/characters/v2/portrait_studio_lights.gd")
var _exhibit_lamps:StudioLamps
var _exhibit_ui:ExhibitUi
var _exhibit_return_still:=false
const Glance:=preload("res://scripts/characters/v2/portrait_glance.gd")
var _glance:Glance
const Smile := preload("res://scripts/characters/v2/portrait_smile_study.gd")
const Greeting := preload("res://scripts/characters/v2/greeting_study.gd")
const NeutralIdle := preload("res://scripts/characters/v2/neutral_idle_study.gd")
const CLIPS := ["ready_idle","aim_idle","walk_ready","crouch_ready","crouch_walk","kneel_hands_up","cuffed_idle","look_scan","finger_articulation"]
const LABELS := ["1 Ready","2 Aim study","3 Walk","4 Crouch","5 Crouch walk","6 Hands up","7 Cuffed","8 Scan","9 Fingers"]
var actor: Node3D
var camera: Camera3D
var _studio_sweep: MeshInstance3D
var status: Label
var yaw := 0.45
var elevation := 0.24
var distance := 4.0
var focus := Vector3(0,0.90,0)
var lines := ImmediateMesh.new()
var overlay: MeshInstance3D
var paused := false
# This is a camera view of the neutral face, not a pose or a bone modifier.
var portrait_view := false
var _framing_button: Button
var _smile:=Smile.new()
var _smile_button:Button
var _blink_button: Button
var _blink_head: MeshInstance3D
var _blink_shape := -1
var _blink_time := -1.0
const BLINK_CLOSE := .090
const BLINK_HOLD := .035
const BLINK_OPEN := .145
var _eye_left := -1
var _eye_right := -1
var _body_view: Dictionary = {}
const FACE_NEAR := .40
const FACE_FAR := .95

func _ready() -> void:
    get_viewport().msaa_3d = Viewport.MSAA_4X
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color(0.035,0.046,0.052)
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color(0.70,0.77,0.82)
    environment.environment.ambient_light_energy = 0.85
    add_child(environment)
    var floor := MeshInstance3D.new()
    floor.mesh = _studio_backdrop()
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.11,0.13,0.14)
    material.roughness = 0.96
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    floor.material_override = material
    floor.position.y = -0.002
    if portrait_exhibit:
        # The decorative sweep moves with the viewing azimuth. It still
        # receives the figure's floor shadow but must not become a moving
        # shadow-casting wall between the three fixed studio lights.
        floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _studio_sweep = floor
    add_child(floor)
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-48,155,0)
    key.light_color = Color(1.0,0.91,0.82)
    key.light_energy = 1.15
    key.shadow_enabled = true
    key.directional_shadow_max_distance = 12.0
    add_child(key)
    var fill := OmniLight3D.new()
    fill.position = Vector3(-2.5,2.5,-1.5)
    fill.omni_range = 8.0
    fill.light_energy = 1.4
    fill.light_color = Color(0.75,0.84,1.0)
    add_child(fill)
    var rim := OmniLight3D.new()
    rim.position = Vector3(1,3,2)
    rim.omni_range = 7.0
    rim.light_energy = 1.3
    rim.light_color = Color(0.84,0.93,1.0)
    add_child(rim)
    camera = Camera3D.new()
    camera.fov = 40.0
    camera.current = true
    add_child(camera)
    _place_camera()
    actor = Actor.new()
    actor.enable_greeting_study = true
    add_child(actor)
    overlay = MeshInstance3D.new()
    overlay.mesh = lines
    var bone_material := StandardMaterial3D.new()
    bone_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    bone_material.albedo_color = Color(0.24,0.87,0.67)
    bone_material.no_depth_test = true
    overlay.material_override = bone_material
    overlay.visible = false
    add_child(overlay)
    _resolve_portrait_model()
    if portrait_exhibit:
        _exhibit_lamps=StudioLamps.new()
        _exhibit_lamps.configure(environment.environment,key,fill,rim)
        _make_exhibit()
    else:
        _make_ui()
    if not actor.load_failure.is_empty():
        status.text = "FAILED: " + actor.load_failure
        return
    actor.animation_player.animation_finished.connect(_clip_finished)
    if portrait_exhibit:
        # Display the actual neutral frame immediately, without a crossfade
        # from the asset's old technical-viewer startup pose.
        if actor.play_study_clip(str(NeutralIdle.CLIP),0.0):
            actor.animation_player.advance(0.0)
            # The historical viewer is also used from standalone --script
            # studies, which resolve preloads before autoloads are registered.
            var settings:=get_node_or_null("/root/GameState")
            if settings!=null and bool(settings.get("ui_reduced_motion")):
                _exhibit_toggle_pause()
            else:
                _exhibit_status()
        else:
            status.text="当前安装缺少自然站姿。"
    else:
        _select("ready_idle")
    if not portrait_exhibit and not OS.get_environment("CQB_CAPTURE_PATH").is_empty():
        _capture()

func _studio_backdrop() -> ArrayMesh:
    var profile := [Vector2(-80,0),Vector2(1.8,0),Vector2(2.8,0.15),
        Vector2(3.5,0.65),Vector2(3.95,1.4),Vector2(4.15,2.3),
        Vector2(4.2,6.0),Vector2(4.2,12.0)]
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in profile.size()-1:
        var a: Vector2 = profile[i]
        var b: Vector2 = profile[i+1]
        var corners := [Vector3(-80,a.y,a.x),Vector3(-80,b.y,b.x),
            Vector3(80,b.y,b.x),Vector3(80,a.y,a.x)]
        for j in [0,1,2,0,2,3]:
            surface.add_vertex(corners[j])
    surface.index()
    surface.generate_normals()
    return surface.commit()

func _place_camera() -> void:
    if portrait_view:
        # Preserve radius even when looking down from above the brow.
        var horizontal := cos(elevation) * distance
        camera.position = focus + Vector3(sin(yaw)*horizontal, sin(elevation)*distance, -cos(yaw)*horizontal)
    else:
        camera.position = focus + Vector3(sin(yaw)*distance,sin(elevation)*distance,-cos(yaw)*distance)
    camera.look_at(focus,Vector3.UP)
    if is_instance_valid(_studio_sweep):
        # Camera is on the (sin(yaw), -cos(yaw)) side of the actor. Keep the
        # +Z curved wall on the opposite side, including at the 7 m zoom limit.
        var heading:=wrapf(-yaw,-PI,PI)
        if not is_equal_approx(_studio_sweep.rotation.y,heading):
            _studio_sweep.rotation.y=heading

func _face_pivot() -> Vector3:
    var sk: Skeleton3D = actor.skeleton
    var left := sk.get_bone_global_pose(_eye_left).origin
    var right := sk.get_bone_global_pose(_eye_right).origin
    # Bone transforms live in skeleton space. Bias below the eyes to include
    # the chin and brows instead of centering a cropped pair of eyes.
    return to_local(sk.to_global((left + right) * .5)) - Vector3.UP * .035

func set_portrait_view(activate: bool) -> void:
    if activate == portrait_view or _framing_button == null or _framing_button.disabled:
        return
    if activate:
        _body_view = {"focus": focus, "yaw": yaw, "elevation": elevation,
            "distance": distance, "fov": camera.fov}
        portrait_view = true
        focus = _face_pivot()
        yaw = .12
        elevation = .06
        distance = .62
        camera.fov = 32.0
    else:
        portrait_view = false
        focus = _body_view.focus
        yaw = _body_view.yaw
        elevation = _body_view.elevation
        distance = _body_view.distance
        camera.fov = _body_view.fov
        _body_view.clear()
    if not portrait_view:
        # A hidden face-only button must not leave a keyboard visitor stranded.
        if portrait_exhibit and get_viewport().gui_get_focus_owner() in [_blink_button,_smile_button,_exhibit_ui.glance]:
            _framing_button.grab_focus()
        if _glance!=null:_glance.cancel()
        _cancel_blink()
        _smile.cancel()
    _smile_button.visible=portrait_view
    _smile_button.disabled=not portrait_view or _smile.head==null
    _blink_button.visible = portrait_view
    _blink_button.disabled = not portrait_view or _blink_shape < 0
    if portrait_exhibit:
        _exhibit_ui.glance.visible=portrait_view
        _exhibit_ui.glance.disabled=not portrait_view or _glance==null
        _framing_button.text="返回全身     F" if portrait_view else "近看面部     F"
    else:
        _framing_button.text = "Full figure  [F]" if portrait_view else "Frame face  [F]"
    _place_camera()

func _resolve_portrait_model()->void:
    if actor != null and actor.skeleton != null and actor.load_failure.is_empty():
        _eye_left = actor.skeleton.find_bone("eye.L")
        _eye_right = actor.skeleton.find_bone("eye.R")
    if actor != null and actor.load_failure.is_empty():
        for item in actor.meshes:
            var part := item as MeshInstance3D
            if part == null or part.get_blend_shape_count() == 0:
                continue
            var index := part.find_blend_shape_by_name("NeutralBlink")
            if index >= 0:
                _blink_head = part
                _blink_shape = index
                break
    for entry:Dictionary in actor.manifest.get("modules",[]):
        if entry.get("primary",false):
            _smile.attach(_blink_head,String(entry.get("sha256","")))
            break


func _make_exhibit()->void:
    _exhibit_ui=ExhibitUi.new();add_child(_exhibit_ui);_exhibit_ui.setup(self)
    status=_exhibit_ui.status;_framing_button=_exhibit_ui.frame
    _blink_button=_exhibit_ui.blink;_smile_button=_exhibit_ui.smile
    _framing_button.disabled=_eye_left<0 or _eye_right<0
    _blink_button.hide();_blink_button.disabled=true
    _smile_button.hide();_smile_button.disabled=true
    _exhibit_ui.glance.hide();_exhibit_ui.glance.disabled=true
    if actor.skeleton!=null:
        var gesture:=Glance.new()
        if gesture.configure(actor.skeleton):
            gesture.name="VoluntaryPortraitGlance";actor.skeleton.add_child(gesture);_glance=gesture
        else:gesture.free()
    _exhibit_ui.wave.disabled=actor.animation_player==null or not actor.animation_player.has_animation(Greeting.CLIP)
    _exhibit_ui.rest.disabled=actor.animation_player==null or not actor.animation_player.has_animation(NeutralIdle.CLIP)

func _exhibit_rest()->void:
    _exhibit_return_still=false
    _select(str(NeutralIdle.CLIP))

func _exhibit_wave()->void:
    if actor.current_clip!=str(Greeting.CLIP):_exhibit_return_still=paused
    if portrait_view:set_portrait_view(false)
    _select(str(Greeting.CLIP))

func _exhibit_glance()->void:
    if portrait_view and _glance!=null:_glance.begin()

func _exhibit_frame()->void:
    set_portrait_view(not portrait_view)

func _exhibit_toggle_pause()->void:
    if actor.animation_player==null:return
    paused=not paused
    if paused:actor.animation_player.pause()
    else:actor.animation_player.play()
    _exhibit_status()

func _exhibit_status()->void:
    if _exhibit_ui==null:return
    var current:="挥手问好" if actor.current_clip==str(Greeting.CLIP) else "自然站姿"
    status.text=("已暂停 · " if paused else "正在展示 · ")+current
    _exhibit_ui.freeze.text="继续身体     P" if paused else "暂停身体     P"

func _exhibit_next_light()->void:
    if not portrait_exhibit or _exhibit_lamps==null:return
    _exhibit_lamps.next()
    _exhibit_ui.show_light(_exhibit_lamps.current)

func _exhibit_recenter()->void:
    if portrait_view:
        focus=_face_pivot();yaw=.12;elevation=.06;distance=.62
    else:
        focus=Vector3(0,.90,0);yaw=.45;elevation=.24;distance=4.0
    _place_camera()

func _exhibit_zoom(direction:float)->void:
    var step:=.045 if portrait_view else .25
    distance=clampf(distance+direction*step,FACE_NEAR if portrait_view else 2.0,FACE_FAR if portrait_view else 7.0)
    _place_camera()

func _exhibit_close()->void:
    exhibit_close_requested.emit()
    if get_tree().current_scene==self:get_tree().quit()

func _make_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "CHARACTER V2 / SKIN & MOTION STUDY"
    title.position = Vector2(28,24)
    title.add_theme_font_size_override("font_size",24)
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "164 deform bones | 9 baked clips + optional art studies | CC0 human foundation | not gameplay-integrated"
    subtitle.position = Vector2(28,60)
    subtitle.add_theme_font_size_override("font_size",15)
    layer.add_child(subtitle)
    _framing_button = Button.new()
    _framing_button.name = "PortraitFraming"
    _framing_button.text = "Frame face  [F]"
    _framing_button.tooltip_text = "F: compare facial details / restore the previous full-figure view"
    _framing_button.focus_mode = Control.FOCUS_ALL
    _framing_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    _framing_button.offset_left = -192
    _framing_button.offset_right = -26
    _framing_button.offset_top = 25
    _framing_button.offset_bottom = 66
    _framing_button.disabled = _eye_left < 0 or _eye_right < 0
    _framing_button.pressed.connect(func() -> void: set_portrait_view(not portrait_view))
    layer.add_child(_framing_button)
    _blink_button = Button.new()
    _blink_button.name = "BlinkOnce"
    _blink_button.text = "Blink once  [V]"
    _blink_button.tooltip_text = "Preview one eyelid movement; the body pose is unchanged."
    _blink_button.focus_mode = Control.FOCUS_ALL
    _blink_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    _blink_button.offset_left = -192
    _blink_button.offset_right = -26
    _blink_button.offset_top = 72
    _blink_button.offset_bottom = 113
    _blink_button.visible = false
    _blink_button.disabled = true
    _blink_button.pressed.connect(_start_blink)
    layer.add_child(_blink_button)
    var panel := VBoxContainer.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    panel.offset_left = 24
    panel.offset_right = -24
    panel.offset_top = -108
    panel.offset_bottom = -20
    layer.add_child(panel)
    status = Label.new()
    status.add_theme_font_size_override("font_size",18)
    panel.add_child(status)
    var buttons := HBoxContainer.new()
    buttons.add_theme_constant_override("separation",5)
    panel.add_child(buttons)
    for i in CLIPS.size():
        var button := Button.new()
        button.text = LABELS[i]
        button.custom_minimum_size = Vector2(90,42)
        button.pressed.connect(_select.bind(CLIPS[i]))
        buttons.add_child(button)
    var neutral := Button.new()
    neutral.name = "NeutralRest"
    neutral.text = "Neutral rest [N]"
    neutral.tooltip_text = "Relaxed standing and gentle breathing (independent art study)"
    neutral.focus_mode = Control.FOCUS_ALL
    # The nine existing pose buttons already use nearly the full bottom row.
    # Keep the new unarmed study alongside the portrait controls instead of
    # pushing another button off the visible canvas.
    neutral.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    neutral.offset_left = -212
    neutral.offset_right = -26
    neutral.offset_top = 119
    neutral.offset_bottom = 160
    neutral.disabled = actor == null or actor.animation_player == null or not actor.animation_player.has_animation(NeutralIdle.CLIP)
    neutral.pressed.connect(_select.bind(str(NeutralIdle.CLIP)))
    layer.add_child(neutral)
    var hello := Button.new()
    hello.name = "FriendlyGreeting"
    hello.text = "Say hello  [H]"
    hello.tooltip_text = "Wave once with an open hand, then return to neutral rest."
    hello.focus_mode = Control.FOCUS_ALL
    hello.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    hello.offset_left = -212
    hello.offset_right = -26
    hello.offset_top = 166
    hello.offset_bottom = 207
    hello.disabled = actor == null or actor.animation_player == null or not actor.animation_player.has_animation(Greeting.CLIP)
    hello.pressed.connect(_select.bind(str(Greeting.CLIP)))
    layer.add_child(hello)
    _smile_button=Button.new()
    _smile_button.name="SmileOnce"
    _smile_button.text="Smile once  [M]"
    _smile_button.tooltip_text="A brief, closed-mouth smile. Does not change the body pose."
    _smile_button.focus_mode=Control.FOCUS_ALL
    _smile_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    _smile_button.offset_left=-212
    _smile_button.offset_right=-26
    _smile_button.offset_top=213
    _smile_button.offset_bottom=254
    _smile_button.visible=false
    _smile_button.disabled=true
    _smile_button.pressed.connect(_start_smile)
    layer.add_child(_smile_button)
    var help := Label.new()
    help.text = "Drag: orbit  |  Wheel: zoom  |  Space: pause  |  B: bones  |  F: face / figure  |  1-9: pose  |  N: rest  |  H: hello"
    help.add_theme_font_size_override("font_size",14)
    panel.add_child(help)

func _clip_finished(clip: StringName) -> void:
    if clip == Greeting.CLIP and actor.current_clip == str(clip):
        if portrait_exhibit and _exhibit_return_still:
            _exhibit_return_still=false
            actor.play_study_clip(str(NeutralIdle.CLIP),0.0)
            actor.animation_player.seek(0,true)
            actor.animation_player.advance(0)
            paused=false
            _exhibit_toggle_pause()
        else:
            _select(str(NeutralIdle.CLIP))

func _select(clip: String) -> void:
    if portrait_exhibit and clip not in [str(NeutralIdle.CLIP),str(Greeting.CLIP)]:return
    if actor.play_study_clip(clip):
        paused = false
        if portrait_exhibit:
            _exhibit_status()
            return
        if clip == str(NeutralIdle.CLIP):
            status.text = "Neutral rest / slow breathing"
        elif clip == str(Greeting.CLIP):
            status.text = "Say hello / open-hand wave, then rest"
        else:
            status.text = clip + "  /  training rifle hidden in unarmed states"

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        yaw -= event.relative.x*0.006
        elevation = clampf(elevation+event.relative.y*0.004,-0.05,0.60)
        _place_camera()
    if event is InputEventMouseButton and event.pressed:
        var step := .045 if portrait_view else .25
        if event.button_index == MOUSE_BUTTON_WHEEL_UP:
            distance = maxf(FACE_NEAR if portrait_view else 2.0, distance - step)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            distance = minf(FACE_FAR if portrait_view else 7.0, distance + step)
        _place_camera()
    if event is InputEventKey and event.pressed and not event.echo:
        if portrait_exhibit:
            match event.keycode:
                KEY_F: _exhibit_frame()
                KEY_M: _start_smile()
                KEY_G: _exhibit_glance()
                KEY_L: _exhibit_next_light()
                KEY_V: _start_blink()
                KEY_H: _exhibit_wave()
                KEY_N: _exhibit_rest()
                KEY_P: _exhibit_toggle_pause()
                KEY_A: yaw-=PI/12.0;_place_camera()
                KEY_D: yaw+=PI/12.0;_place_camera()
                KEY_MINUS,KEY_KP_SUBTRACT: _exhibit_zoom(1.0)
                KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: _exhibit_zoom(-1.0)
                KEY_R: _exhibit_recenter()
                KEY_ESCAPE: _exhibit_close()
                _: return
            get_viewport().set_input_as_handled()
            return
        if event.keycode>=KEY_1 and event.keycode<=KEY_9: _select(CLIPS[event.keycode-KEY_1])
        elif event.keycode == KEY_F: set_portrait_view(not portrait_view)
        elif event.keycode == KEY_M: _start_smile()
        elif event.keycode == KEY_V: _start_blink()
        elif event.keycode == KEY_H: _select(str(Greeting.CLIP))
        elif event.keycode == KEY_N: _select(str(NeutralIdle.CLIP))
        elif event.keycode == KEY_B: overlay.visible = not overlay.visible
        elif event.keycode == KEY_SPACE:
            paused = not paused
            if paused: actor.animation_player.pause()
            else: actor.animation_player.play()

# Lab only. No looping, no writes to skeletal tracks or to other mesh instances.
func _start_smile()->void:
    if portrait_view:_smile.start()

func _start_blink() -> void:
    if portrait_view and _blink_shape >= 0 and _blink_time < 0.0:
        _blink_time = 0.0

func _cancel_blink() -> void:
    if _blink_time >= 0.0:
        _blink_head.set_blend_shape_value(_blink_shape, 0.0)
        _blink_time = -1.0

func _advance_blink(delta: float) -> void:
    if _blink_time < 0.0:
        return
    _blink_time += delta
    var opening := BLINK_CLOSE + BLINK_HOLD
    if _blink_time >= opening + BLINK_OPEN:
        _cancel_blink()
        return
    var amount := 1.0
    if _blink_time < BLINK_CLOSE:
        amount = smoothstep(0.0, BLINK_CLOSE, _blink_time)
    elif _blink_time > opening:
        amount = 1.0 - smoothstep(opening, opening + BLINK_OPEN, _blink_time)
    _blink_head.set_blend_shape_value(_blink_shape, amount)

func _process(delta: float) -> void:
    _advance_blink(delta)
    _smile.advance(delta)
    if portrait_view:
        var next_pivot := _face_pivot()
        if not next_pivot.is_equal_approx(focus):
            focus = next_pivot
            _place_camera()
    if overlay == null or not overlay.visible or actor.skeleton == null: return
    lines.clear_surfaces()
    lines.surface_begin(Mesh.PRIMITIVE_LINES)
    var sk: Skeleton3D = actor.skeleton
    for i in sk.get_bone_count():
        var parent := sk.get_bone_parent(i)
        if parent<0: continue
        lines.surface_add_vertex(sk.global_transform*sk.get_bone_global_pose(parent).origin)
        lines.surface_add_vertex(sk.global_transform*sk.get_bone_global_pose(i).origin)
    lines.surface_end()

func _capture() -> void:
    var view := OS.get_environment("CQB_CAPTURE_VIEW")
    if view in ["aim_close","grip_left"]:
        focus = Vector3(0,1.43,-0.15)
        yaw = -0.72 if view=="grip_left" else 0.72
        elevation = 0.08
        distance = 1.85
        camera.fov = 34.0
        _place_camera()
    if view == "portrait":
        set_portrait_view(true)
    var clip := OS.get_environment("CQB_CAPTURE_CLIP")
    if not clip.is_empty(): _select(clip)
    for i in 8: await get_tree().process_frame
    actor.animation_player.seek(float(OS.get_environment("CQB_CAPTURE_TIME")),true)
    actor.animation_player.pause()
    if OS.get_environment("CQB_CAPTURE_BONES")=="1": overlay.visible=true
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var error := get_viewport().get_texture().get_image().save_png(OS.get_environment("CQB_CAPTURE_PATH"))
    print("CHARACTER_V2_CAPTURE_DONE error=%d" % error)
    get_tree().quit(0 if error==OK else 1)
