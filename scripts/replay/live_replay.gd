extends Node
## Actual mission observer. Never emits combat signals or writes live actor state.
## Session-local prototypes only: no claim of standalone replay-file portability.
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Playback = preload("res://scripts/replay/replay_player.gd")
const Track = preload("res://scripts/replay/live_visual_track.gd")
const Ui = preload("res://scripts/ui/ui_kit.gd")
var recorder = Recorder.new()
var playback = Playback.new()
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
            rows.append({"id":"view.camera", "position":cam.global_position,"rotation":cam.global_basis.get_rotation_quaternion(),"payload":PackedByteArray()})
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
    panel.add_child(container)
    viewport = SubViewport.new()
    viewport.size = Vector2i(1232, 520)
    viewport.own_world_3d = true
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
    slider.min_value = playback.bounds().start_us
    slider.max_value = playback.bounds().end_us
    slider.step = 1
    panel.add_child(slider)
    slider.value_changed.connect(func(value: float) -> void:
        if not _updating:
            playback.pause()
            _show_sample(playback.seek_us(roundi(value))))
    var controls := HBoxContainer.new()
    controls.position = Vector2(24,650)
    controls.add_theme_constant_override("separation",12)
    panel.add_child(controls)
    _button(controls,"播放/暂停",func() -> void:
        if playback.playing: playback.pause()
        else: playback.play())
    _button(controls,"从头播放",func() -> void:
        _show_sample(playback.seek_us(playback.bounds().start_us))
        playback.play())
    _button(controls,"返回结算",close)
    status = Ui.label(panel,"",17,Ui.MUTED,Vector2(620,650),Vector2(620,36))
    _show_sample(playback.seek_us(playback.bounds().start_us))
    playback.play()
    return true

func _button(parent: Control, text: String, action: Callable) -> void:
    var button := Ui.button(parent,text,17)
    button.custom_minimum_size = Vector2(170,44)
    button.pressed.connect(action)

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
        else:
            copy = Node3D.new()
        copy.name = child.name
        copy.transform = child.transform
        copy.visible = child.visible
        parent.add_child(copy)
        _static_visuals(child,copy,excluded)

func _show_sample(sample: Dictionary) -> void:
    if sample.is_empty() or world == null:
        return
    for track in tracks.values():
        track.puppet.visible = false
    for actor in sample.actors:
        if actor.id == "view.camera":
            camera.position = actor.position
            camera.quaternion = actor.rotation
        elif tracks.has(actor.id):
            var track = tracks[actor.id]
            if track.apply(actor.payload):
                track.puppet.position = actor.position
                track.puppet.quaternion = actor.rotation
    _updating = true
    slider.value = sample.time_us
    _updating = false
    status.text = "%.2f / %.2f 秒 · %d 个真实实体" % [float(sample.time_us - playback.bounds().start_us)/1000000.0,float(playback.bounds().end_us - playback.bounds().start_us)/1000000.0, sample.actors.size()-1]

func _unhandled_input(event: InputEvent) -> void:
    if view != null and event.is_action_pressed("ui_cancel"):
        close()
        get_viewport().set_input_as_handled()

func close() -> void:
    if view == null:
        return
    for track in tracks.values():
        if track.puppet.get_parent() != null:
            track.puppet.get_parent().remove_child(track.puppet)
    view.queue_free()
    view = null
    viewport = null
    world = null
    get_tree().paused = _was_paused

func _clear_tracks() -> void:
    for track in tracks.values():
        track.dispose()
    tracks.clear()

func _exit_tree() -> void:
    close()
    _clear_tracks()
