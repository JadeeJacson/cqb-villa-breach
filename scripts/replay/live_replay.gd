extends Node
## Actual mission observer. Never emits combat signals or writes live actor state.
## Session-local prototypes only: no claim of standalone replay-file portability.
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Playback = preload("res://scripts/replay/replay_player.gd")
const Track = preload("res://scripts/replay/live_visual_track.gd")
const ViewCamera = preload("res://scripts/replay/replay_camera.gd")
const Ui = preload("res://scripts/ui/ui_kit.gd")
var recorder = Recorder.new()
var playback = Playback.new()
var view_camera = ViewCamera.new()
var camera_button: Button
var speed_button: Button
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _free_look := false
var _playback_error := ""
var tracks: Dictionary = {}
var tape: Dictionary = {}
var last_error := ""
var recording := false
var clock_us := 0
var view: CanvasLayer
var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var slider: HSlider
var status: Label
var _updating := false
var _was_paused := false
var _time_remainder := 0.0
var capture_count := 0
var capture_total_us := 0
var capture_peak_us := 0

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    # Sampling at end of ordinary actor processing preserves final IK/bone poses.
    process_priority = 1000
    EventBus.run_started.connect(begin)
    EventBus.player_died.connect(freeze)
    EventBus.run_finished.connect(_finished)

func begin() -> void:
    close()
    _clear_tracks()
    tape = {}
    clock_us = 0
    capture_count = 0
    capture_total_us = 0
    capture_peak_us = 0
    _time_remainder = 0.0
    last_error = ""
    recorder.begin({"source":"production.mission", "pose":"live.skeleton.v1"})
    recording = true
    _capture()

func _process(delta: float) -> void:
    if view != null:
        _move_camera(delta)
        _show_sample(playback.advance_us(roundi(delta * 1000000.0)))
    if not recording or get_tree().paused:
        return
    # Simulation clock, including actual death slow motion, never wall-clock jumps.
    _time_remainder += delta * 1000000.0
    var step := floori(_time_remainder)
    _time_remainder -= step
    clock_us += step
    if recorder.should_sample(clock_us):
        _capture()

func _actors() -> Array[Node3D]:
    var result: Array[Node3D] = []
    for group in ["enemies", "buddies", "hostages", "doors", "evidence"]:
        for actor in get_tree().get_nodes_in_group(group):
            if actor is Node3D and get_parent().is_ancestor_of(actor) and not actor.is_queued_for_deletion():
                result.append(actor)
    return result

func _capture() -> void:
    var began := Time.get_ticks_usec()
    _collect_frame()
    var elapsed := Time.get_ticks_usec() - began
    capture_count += 1
    capture_total_us += elapsed
    capture_peak_us = maxi(capture_peak_us, elapsed)

func _collect_frame() -> void:
    var rows: Array = []
    for actor in _actors():
        var id := "live.%d" % actor.get_instance_id()
        if not tracks.has(id):
            if tracks.size() >= 128:
                _fail("session visual prototype budget")
                return
            var track = Track.new()
            track.build(actor)
            tracks[id] = track
        var payload: PackedByteArray = tracks[id].capture()
        if payload.is_empty():
            _fail(tracks[id].last_error)
            return
        rows.append({"id":id,"position":actor.global_position,"rotation":actor.global_basis.get_rotation_quaternion(),"payload":payload})
    var p: Node3D = get_parent().get("player")
    if is_instance_valid(p):
        var cam := p.get_viewport().get_camera_3d()
        if cam != null:
            rows.append({"id":"view.camera", "position":cam.global_position,"rotation":cam.global_basis.get_rotation_quaternion(),"payload":ViewCamera.pack_fov(cam.fov)})
    if not recorder.record_frame(clock_us, rows):
        _fail(recorder.last_error)

func _fail(reason: String) -> void:
    recording = false
    tape = {}
    last_error = reason
    # Explicit state, not a fake successful replay or silent partial frame.
    print("[LIVE-REPLAY] unavailable: ", reason)

func freeze() -> void:
    if not recording:
        return
    # Final legal sample includes the actual death pose. No transient events are emitted.
    clock_us = maxi(clock_us, int(recorder.snapshot().get("end_us", 0)) + 33333)
    _capture()
    recording = false
    if last_error.is_empty():
        tape = recorder.snapshot()

func _finished(_result: Dictionary) -> void:
    if recording:
        freeze()
    var results: Node = get_parent().get("results")
    if results != null:
        results.set_replay_available(not tape.is_empty())

func open() -> bool:
    if tape.is_empty() or view != null or not playback.load_tape(tape):
        return false
    _was_paused = get_tree().paused
    _mouse_mode_before = Input.mouse_mode
    _free_look = false
    _playback_error = ""
    view_camera = ViewCamera.new()
    get_tree().paused = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    view = CanvasLayer.new()
    view.layer = 90
    add_child(view)
    var panel := Control.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    view.add_child(panel)
    var background := ColorRect.new()
    background.color = Color(0.015,0.02,0.03)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    panel.add_child(background)
    var container := SubViewportContainer.new()
    container.position = Vector2(24, 70)
    container.size = Vector2(1232, 520)
    container.stretch = true
    container.mouse_filter = Control.MOUSE_FILTER_STOP
    container.gui_input.connect(_camera_input)
    panel.add_child(container)
    viewport = SubViewport.new()
    viewport.size = Vector2i(1232, 520)
    viewport.own_world_3d = true
    viewport.gui_disable_input = true
    container.add_child(viewport)
    world = Node3D.new()
    viewport.add_child(world)
    # Snapshot only static visuals on opening. Dynamic characters/doors/evidence
    # are excluded here and supplied exclusively by the recorded tracks below.
    var excluded := {}
    for track in tracks.values():
        if is_instance_valid(track.source):
            excluded[track.source.get_instance_id()] = true
    var live_player: Node = get_parent().get("player")
    if is_instance_valid(live_player):
        excluded[live_player.get_instance_id()] = true
    _static_visuals(get_parent(), world, excluded)
    for track in tracks.values():
        world.add_child(track.puppet)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55,-25,0)
    light.light_energy = 1.5
    world.add_child(light)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.06,0.08,0.11)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.7,0.75,0.85)
    env.environment.ambient_light_energy = 0.7
    world.add_child(env)
    camera = Camera3D.new()
    world.add_child(camera)
    camera.make_current()
    Ui.label(panel,"战局死亡回放 · 真实角色骨骼快照 · 仅视觉，不重放伤害/AI/计分",20,Ui.INK,Vector2(24,20),Vector2(1200,36))
    slider = HSlider.new()
    slider.position = Vector2(24,605)
    slider.size = Vector2(1232,24)
    slider.focus_mode = Control.FOCUS_NONE
    slider.min_value = playback.bounds().start_us
    slider.max_value = playback.bounds().end_us
    slider.step = 1
    panel.add_child(slider)
    slider.value_changed.connect(func(value: float) -> void:
        if not _updating:
            playback.pause()
            _show_sample(playback.seek_us(roundi(value))))
    var controls := HBoxContainer.new()
    controls.position = Vector2(24,636)
    controls.add_theme_constant_override("separation",8)
    panel.add_child(controls)
    _button(controls,"播放/暂停",toggle_playback)
    _button(controls,"上一帧",func() -> void: step_playback(-1))
    _button(controls,"下一帧",func() -> void: step_playback(1))
    _button(controls,"从头",restart_playback)
    speed_button = _button(controls,"1× 速度",cycle_speed)
    camera_button = _button(controls,"录制视角",toggle_camera)
    _button(controls,"返回结算",close)
    status = Ui.label(panel,"",15,Ui.MUTED,Vector2(24,686),Vector2(1232,26))
    _show_sample(playback.seek_us(playback.bounds().start_us))
    if _playback_error.is_empty():
        playback.play()
    return true

func _button(parent: Control, text: String, action: Callable) -> Button:
    var button := Ui.button(parent,text,17)
    button.custom_minimum_size = Vector2(158,40)
    button.pressed.connect(action)
    return button

func _static_visuals(n: Node, parent: Node3D, excluded: Dictionary) -> void:
    for child in n.get_children():
        if excluded.has(child.get_instance_id()) or child == self or not child is Node3D:
            continue
        if child is Camera3D or child is Light3D or child is AudioStreamPlayer3D or child is GPUParticles3D or child is CPUParticles3D:
            continue
        var copy: Node3D
        if child is MeshInstance3D:
            var mesh := MeshInstance3D.new()
            mesh.mesh = child.mesh
            mesh.material_override = child.material_override
            for i in child.get_surface_override_material_count():
                mesh.set_surface_override_material(i, child.get_surface_override_material(i))
            copy = mesh
        elif child is MultiMeshInstance3D:
            var multimesh := MultiMeshInstance3D.new()
            multimesh.multimesh = child.multimesh
            multimesh.material_override = child.material_override
            copy = multimesh
        else:
            copy = Node3D.new()
        if child is GeometryInstance3D and copy is GeometryInstance3D:
            copy.layers = child.layers
            copy.cast_shadow = child.cast_shadow
        copy.name = child.name
        copy.transform = child.transform
        copy.visible = child.visible
        parent.add_child(copy)
        _static_visuals(child,copy,excluded)

func _show_sample(sample: Dictionary) -> void:
    if sample.is_empty() or world == null or not _playback_error.is_empty():
        return
    for track in tracks.values():
        track.puppet.visible = false
    for actor in sample.actors:
        if actor.id == "view.camera":
            if not view_camera.observe(actor.position, actor.rotation, actor.payload):
                _playback_failed(view_camera.last_error)
                return
        elif tracks.has(actor.id):
            var track = tracks[actor.id]
            if track.apply(actor.payload):
                track.puppet.position = actor.position
                track.puppet.quaternion = actor.rotation
            else:
                _playback_failed(track.last_error)
                return
    camera.transform = view_camera.pose
    camera.fov = view_camera.fov
    _updating = true
    slider.value = sample.time_us
    _updating = false
    var entities := 0
    for actor in sample.actors:
        if actor.id != "view.camera": entities += 1
    status.text = "%.2f / %.2f 秒 · %d 实体 · %.2f× · 空格播放 / ←→逐帧 / Tab视角 / 右键拖动+WASD/QE飞行" % [float(sample.time_us - playback.bounds().start_us)/1000000.0,float(playback.bounds().end_us - playback.bounds().start_us)/1000000.0, entities, playback.speed]

func _playback_failed(reason: String) -> void:
    playback.pause()
    _playback_error = reason
    _free_look = false
    for track in tracks.values():
        if is_instance_valid(track.puppet): track.puppet.visible = false
    status.text = "回放不可用：" + reason + " · 返回结算后可重开"

func toggle_playback() -> void:
    if view == null or not _playback_error.is_empty(): return
    if playback.playing: playback.pause()
    else: playback.play()

func step_playback(direction: int) -> void:
    if view != null and _playback_error.is_empty():
        _show_sample(playback.step_frame(direction))

func restart_playback() -> void:
    if view == null or not _playback_error.is_empty(): return
    _show_sample(playback.seek_us(playback.bounds().start_us))
    if _playback_error.is_empty():
        playback.play()

func cycle_speed() -> void:
    if view == null or not _playback_error.is_empty(): return
    var rates := [0.25,0.5,1.0,2.0,4.0]
    var index := rates.find(playback.speed)
    playback.set_speed(rates[(index + 1) % rates.size()])
    speed_button.text = "%.2f× 速度" % playback.speed

func toggle_camera() -> void:
    if view == null or not _playback_error.is_empty(): return
    view_camera.set_free(not view_camera.free_mode)
    _free_look = false
    camera_button.text = "自由视角" if view_camera.free_mode else "录制视角"
    camera.transform = view_camera.pose
    camera.fov = view_camera.fov

func _camera_input(event: InputEvent) -> void:
    if view == null or not view_camera.free_mode or not _playback_error.is_empty(): return
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
        _free_look = event.pressed
    elif event is InputEventMouseMotion and _free_look:
        view_camera.turn(event.relative)

func _move_camera(delta: float) -> void:
    if not _free_look or not view_camera.free_mode or not _playback_error.is_empty(): return
    if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _free_look = false
        return
    var direction := Vector3(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
    view_camera.move_local(direction, minf(delta, 1.0), Input.is_physical_key_pressed(KEY_SHIFT))

func handle_shortcut(keycode: int) -> bool:
    if view == null: return false
    match keycode:
        KEY_ESCAPE: close()
        KEY_SPACE: toggle_playback()
        KEY_LEFT: step_playback(-1)
        KEY_RIGHT: step_playback(1)
        KEY_HOME: restart_playback()
        KEY_TAB: toggle_camera()
        KEY_MINUS: cycle_speed()
        _: return false
    return true

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
        _free_look = false
    if event is InputEventKey and event.pressed and not event.echo:
        var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
        if handle_shortcut(key):
            get_viewport().set_input_as_handled()

func close() -> void:
    if view == null:
        return
    for track in tracks.values():
        if track.puppet.get_parent() != null:
            track.puppet.get_parent().remove_child(track.puppet)
    playback.pause()
    _free_look = false
    camera_button = null
    speed_button = null
    camera = null
    slider = null
    status = null
    view.queue_free()
    view = null
    viewport = null
    world = null
    get_tree().paused = _was_paused
    Input.set_mouse_mode(_mouse_mode_before)

func _clear_tracks() -> void:
    for track in tracks.values():
        track.dispose()
    tracks.clear()

func _exit_tree() -> void:
    close()
    _clear_tracks()
