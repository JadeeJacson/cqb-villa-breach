extends Node3D
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
const CLIPS := ["stand_to_crouch","crouch_to_stand"]
const LABELS := ["1 Stand to crouch","2 Crouch to stand"]
var actor: Node3D
var camera: Camera3D
var status: Label
var yaw := 0.45
var elevation := 0.24
var distance := 4.0
var focus := Vector3(0,0.90,0)
var lines := ImmediateMesh.new()
var overlay: MeshInstance3D
var paused := false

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
    floor.position.y = 0.0
    add_child(floor)
    # Fixed world-space 10 cm floor references; never follows the shoes.
    var grid_mesh := ImmediateMesh.new()
    grid_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
    for i in range(-10,11):
        var coordinate := i*0.1
        grid_mesh.surface_add_vertex(Vector3(coordinate,0.0001,-1))
        grid_mesh.surface_add_vertex(Vector3(coordinate,0.0001,1))
        grid_mesh.surface_add_vertex(Vector3(-1,0.0001,coordinate))
        grid_mesh.surface_add_vertex(Vector3(1,0.0001,coordinate))
    grid_mesh.surface_end()
    var grid := MeshInstance3D.new()
    grid.mesh = grid_mesh
    var grid_material := StandardMaterial3D.new()
    grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    grid_material.albedo_color = Color(0.22,0.25,0.26)
    grid.material_override = grid_material
    add_child(grid)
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
    actor.asset_root = "res://assets/characters/v2_stand_crouch/"
    actor.initial_clip = CLIPS[0]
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
    _make_ui()
    if not actor.load_failure.is_empty():
        status.text = "FAILED: " + actor.load_failure
        return
    for name in CLIPS:actor.animation_player.get_animation(name).loop_mode=Animation.LOOP_NONE
    actor.animation_player.animation_finished.connect(_transition_finished)
    _select(CLIPS[0])
    if not OS.get_environment("CQB_CROUCH_MOTION_DIR").is_empty():
        _capture_motion()
    elif not OS.get_environment("CQB_CAPTURE_PATH").is_empty():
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
    camera.position = focus + Vector3(sin(yaw)*distance,sin(elevation)*distance,-cos(yaw)*distance)
    camera.look_at(focus,Vector3.UP)

func _make_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "CHARACTER V2 / STAND - CROUCH TRANSITIONS"
    title.position = Vector2(28,24)
    title.add_theme_font_size_override("font_size",24)
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "164 bones | authored descent + ascent | isolated sample, no weapon / gameplay integration"
    subtitle.position = Vector2(28,60)
    subtitle.add_theme_font_size_override("font_size",15)
    layer.add_child(subtitle)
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
    var help := Label.new()
    help.text = "Drag: orbit  |  Wheel: zoom  |  Space: pause  |  B: bones  |  1 / 2: choose transition"
    help.add_theme_font_size_override("font_size",14)
    panel.add_child(help)

func _select(clip: String) -> void:
    if actor.play_study_clip(clip,0.0):
        paused = false
        status.text = clip + "  /  two feet planted / automatic paired playback / engineering art only"

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        yaw -= event.relative.x*0.006
        elevation = clampf(elevation+event.relative.y*0.004,-0.05,0.60)
        _place_camera()
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP: distance = maxf(2.0,distance-0.25)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: distance = minf(7.0,distance+0.25)
        _place_camera()
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode>=KEY_1 and event.keycode<=KEY_2: _select(CLIPS[event.keycode-KEY_1])
        elif event.keycode == KEY_B: overlay.visible = not overlay.visible
        elif event.keycode == KEY_SPACE:
            paused = not paused
            if paused: actor.animation_player.pause()
            else: actor.animation_player.play()

func _process(_delta: float) -> void:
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
    if view in ["feet","feet_side","feet_back"]:
        focus = Vector3(0,0.22,0)
        yaw = 0.9 if view=="feet" else PI/2.0 if view=="feet_side" else PI
        distance = 1.7
        elevation = 0.2
        camera.fov = 34.0
        _place_camera()
    if view in ["hands","knees"]:
        focus=Vector3(0,1.02,-0.28) if view=="hands" else Vector3(0,0.49,0.02)
        distance=1.8
        yaw=0.8
        elevation=0.1
        camera.fov=34.0
        _place_camera()
    if view=="side":
        yaw = PI/2.0
        _place_camera()
    if view=="back":
        yaw = PI
        _place_camera()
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

func _capture_motion() -> void:
    # Two uninterrupted fixed-step cycles at 60 Hz through AnimationPlayer.
    # Every rendered frame is retained, not just individually posed keyframes.
    var directory := OS.get_environment("CQB_CROUCH_MOTION_DIR")
    if not actor.load_failure.is_empty():
        push_error("Cannot capture failed contact actor")
        get_tree().quit(1)
        return
    if OS.get_environment("CQB_CROUCH_MOTION_VIEW")=="feet":
        focus = Vector3(0,0.22,0)
        yaw = 0.9
        distance = 1.7
        elevation = 0.2
        camera.fov = 34.0
        _place_camera()
    actor.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    actor.animation_player.play(CLIPS[0],0.0)
    actor.animation_player.seek(0.0,true)
    for i in 8: await get_tree().process_frame
    for frame in 481:
        if frame>0:
            # Explicit authored clip boundary, not cross-fading a loop reset.
            if frame%120==0:
                actor.animation_player.play(CLIPS[(frame/120)%2],0.0)
                actor.animation_player.seek(0.0,true)
            else:actor.animation_player.advance(1.0/60.0)
        actor.skeleton.force_update_all_bone_transforms()
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var error := get_viewport().get_texture().get_image().save_png(directory.path_join("%04d.png" % frame))
        if error!=OK:
            push_error("Motion frame save failed: %d" % frame)
            get_tree().quit(1)
            return
    print("STAND_CROUCH_MOTION_CAPTURE_DONE frames=481 cycles=2 fps=60")
    get_tree().quit(0)

func _transition_finished(name:StringName)->void:
    if actor.animation_player.callback_mode_process==AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:return
    _select("crouch_to_stand" if name=="stand_to_crouch" else "stand_to_crouch")
