extends Node3D
## Standalone synthetic replay viewer. Explicit scene; no default game/autoload edits.
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Player = preload("res://scripts/replay/replay_player.gd")
const Store = preload("res://scripts/replay/replay_file.gd")
const Puppet = preload("res://scripts/replay/replay_puppet.gd")
var player := Player.new()
var store := Store.new()
var tape: Dictionary = {}
var storage_dir := "user://replays"
var puppets: Dictionary = {}
var markers: Dictionary = {}
var transient_count := 0
var ready_ok := false
var timeline: HSlider
var play_button: Button
var restart_button: Button
var previous_button: Button
var next_button: Button
var save_button: Button
var load_button: Button
var recover_button: Button
var speed_menu: OptionButton
var status_label: Label
var time_label: Label
var canvas: Control

func _ready() -> void:
    get_window().min_size = Vector2i(960, 640)
    _world()
    _ui()
    if not _make_tape() or not player.load_tape(tape):
        status_label.text = "Replay setup failed: " + player.last_error
        return
    timeline.min_value = float(tape["start_us"]) / 1000000
    timeline.max_value = float(tape["end_us"]) / 1000000
    timeline.step = 0.000001
    ready_ok = true
    _present(player.seek_us(tape["start_us"]))
    status_label.text = "Synthetic fixture only. No live AI / gameplay events. Production integration pending."

func _world() -> void:
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color("101822")
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color("b9cde0")
    environment.environment.ambient_light_energy = 0.65
    add_child(environment)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55, -30, 0)
    light.light_energy = 1.2
    add_child(light)
    var camera := Camera3D.new()
    camera.position = Vector3(9, 8, 11)
    camera.fov = 54
    add_child(camera)
    camera.look_at(Vector3(0, 0.5, 0))
    camera.current = true
    var floor_mesh := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(13, 0.1, 9)
    floor_mesh.mesh = mesh
    floor_mesh.position.y = -0.08
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("293746")
    floor_mesh.material_override = material
    add_child(floor_mesh)
    # Visual tiles/lanes only: no colliders, navigation or gameplay scripts.
    for i in range(7):
        var line := MeshInstance3D.new()
        var strip := BoxMesh.new()
        strip.size = Vector3(0.015, 0.01, 8)
        line.mesh = strip
        line.position = Vector3(i * 2 - 6, -0.02, 0)
        var lane := StandardMaterial3D.new()
        lane.albedo_color = Color("425367")
        line.material_override = lane
        add_child(line)

func _button(row: HBoxContainer, title: String) -> Button:
    var button := Button.new()
    button.text = title
    button.custom_minimum_size = Vector2(100, 40)
    row.add_child(button)
    return button

func _ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    canvas = Control.new()
    canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(canvas)
    var top := VBoxContainer.new()
    top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    top.offset_left = 28
    top.offset_right = -28
    top.offset_top = 20
    canvas.add_child(top)
    var title := Label.new()
    title.text = "CQB / SNAPSHOT REPLAY LAB"
    title.add_theme_font_size_override("font_size", 26)
    top.add_child(title)
    var description := Label.new()
    description.text = "8-second death buffer + keyframe anchor | 30 Hz | six visual-only actors"
    description.add_theme_font_size_override("font_size", 16)
    top.add_child(description)
    status_label = Label.new()
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_color_override("font_color", Color("8fddc0"))
    top.add_child(status_label)
    var shortcuts := Label.new()
    shortcuts.text = "Space: play/pause | Left/Right: frame | Home: restart | Ctrl+S/O: save/load"
    shortcuts.add_theme_font_size_override("font_size", 14)
    top.add_child(shortcuts)
    var utilities := HBoxContainer.new()
    top.add_child(utilities)
    recover_button = _button(utilities, "RECOVER INTERRUPTED SAVE")
    recover_button.custom_minimum_size.x = 250
    recover_button.tooltip_text = "Explicitly validate .tmp; never replace a valid recording. Corrupt originals are preserved."
    recover_button.pressed.connect(_recover)
    var panel := PanelContainer.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    panel.offset_left = 24
    panel.offset_right = -24
    panel.offset_top = -176
    panel.offset_bottom = -20
    canvas.add_child(panel)
    var style := StyleBoxFlat.new()
    style.bg_color = Color("182330")
    style.content_margin_left = 16
    style.content_margin_right = 16
    style.content_margin_top = 10
    style.content_margin_bottom = 10
    panel.add_theme_stylebox_override("panel", style)
    var controls := VBoxContainer.new()
    controls.add_theme_constant_override("separation", 8)
    panel.add_child(controls)
    time_label = Label.new()
    controls.add_child(time_label)
    timeline = HSlider.new()
    timeline.custom_minimum_size.y = 24
    timeline.value_changed.connect(_scrub)
    timeline.tooltip_text = "Drag to seek and pause. Persistent markers are restored; sounds/shots are not replayed while scrubbing."
    controls.add_child(timeline)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 8)
    controls.add_child(row)
    play_button = _button(row, "PLAY")
    play_button.pressed.connect(_toggle)
    play_button.tooltip_text = "Space: play/pause. At the end, play restarts the visible eight-second window."
    restart_button = _button(row, "RESTART")
    restart_button.pressed.connect(_restart)
    previous_button = _button(row, "- FRAME")
    previous_button.pressed.connect(_step.bind(-1))
    next_button = _button(row, "+ FRAME")
    next_button.pressed.connect(_step.bind(1))
    speed_menu = OptionButton.new()
    speed_menu.custom_minimum_size = Vector2(90, 40)
    for text in ["0.25x", "0.5x", "1x", "2x", "4x"]:
        speed_menu.add_item(text)
    speed_menu.select(2)
    speed_menu.item_selected.connect(_speed)
    row.add_child(speed_menu)
    save_button = _button(row, "SAVE")
    save_button.pressed.connect(_save)
    load_button = _button(row, "LOAD")
    load_button.pressed.connect(_load_saved)

func _make_tape() -> bool:
    var recorder := Recorder.new()
    if not recorder.begin({"commit": "synthetic-lab-v1", "map": "replay-lab", "seed": "20261023"}):
        return false
    for tick in range(361):
        var time_us := roundi(tick * 1000000.0 / 30)
        if tick > 0 and tick % 30 == 0:
            var index := (tick / 30) as int % 6
            var spot := Vector3(index % 3 * 3 - 3, 0.03, floori(index / 3.0) * 3 - 1.5)
            var remove := tick % 90 == 0
            var marker_bytes := PackedByteArray()
            marker_bytes.resize(12)
            marker_bytes.encode_float(0, spot.x)
            marker_bytes.encode_float(4, spot.y)
            marker_bytes.encode_float(8, spot.z)
            if not recorder.record_event(time_us, "remove" if remove else "impact", "world", marker_bytes, "impact:" + str(index), remove):
                return false
        var actors: Array = []
        for i in range(6):
            var at := Vector3(i % 3 * 3 - 3 + sin(tick * 0.02 + i) * 0.65, 0, floori(i / 3.0) * 3 - 1.5 + cos(tick * 0.02 + i) * 0.4)
            actors.append({"id": "actor:" + str(i), "position": at, "rotation": Quaternion(Vector3.UP, tick * 0.01 + i), "payload": PackedByteArray()})
        if not recorder.record_frame(time_us, actors):
            return false
    tape = recorder.snapshot()
    return not tape.is_empty()

func _input(event: InputEvent) -> void:
    # Scene-local shortcuts run before focused buttons can treat Space as Save.
    # This scene has no text-entry controls and never edits the game's InputMap.
    if not ready_ok or not event is InputEventKey or not event.pressed or event.echo:
        return
    var handled := true
    if event.ctrl_pressed or event.meta_pressed:
        if event.keycode == KEY_S:
            _save()
        elif event.keycode == KEY_O:
            _load_saved()
        else:
            handled = false
    elif not event.alt_pressed:
        match event.keycode:
            KEY_SPACE: _toggle()
            KEY_LEFT: _step(-1)
            KEY_RIGHT: _step(1)
            KEY_HOME: _restart()
            _: handled = false
    else:
        handled = false
    if handled:
        get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
    if ready_ok:
        _present(player.advance_us(mini(roundi(delta * 1000000), 10000000)))

func _present(sample: Dictionary) -> void:
    if sample.is_empty():
        return
    for puppet in puppets.values():
        puppet.visible = false
    for data in sample["actors"]:
        var id: String = data["id"]
        if not puppets.has(id):
            var puppet := Puppet.new()
            add_child(puppet)
            puppet.configure(id, Color("7be0ba") if puppets.size() < 3 else Color("f0b073"))
            puppets[id] = puppet
        puppets[id].apply_sample(data)
        puppets[id].visible = true
    for marker in markers.values():
        marker.visible = false
    for id in sample["effects"]:
        var data: PackedByteArray = sample["effects"][id]
        if data.size() != 12:
            continue
        var at := Vector3(data.decode_float(0), data.decode_float(4), data.decode_float(8))
        if not at.is_finite():
            continue
        if not markers.has(id):
            var marker := MeshInstance3D.new()
            var mesh := SphereMesh.new()
            mesh.radius = 0.14
            mesh.height = 0.05
            marker.mesh = mesh
            var material := StandardMaterial3D.new()
            material.albedo_color = Color("f56363")
            marker.material_override = material
            add_child(marker)
            markers[id] = marker
        markers[id].position = at
        markers[id].visible = true
    transient_count += sample["events"].size()
    timeline.set_value_no_signal(float(sample["time_us"]) / 1000000)
    time_label.text = "%.2f / %.2f s    |    Actors: %d    Persistent: %d    Crossed events: %d" % [float(sample["time_us"]) / 1000000, timeline.max_value, sample["actors"].size(), sample["effects"].size(), transient_count]
    play_button.text = "PAUSE" if player.playing else "PLAY"

func _toggle() -> void:
    if not ready_ok:
        return
    if player.playing:
        player.pause()
    else:
        if timeline.value >= timeline.max_value:
            _present(player.seek_us(player.bounds()["start_us"]))
        player.play()
    _present(player.advance_us(0))

func _restart() -> void:
    if ready_ok:
        transient_count = 0
        player.pause()
        _present(player.seek_us(player.bounds()["start_us"]))

func _scrub(value: float) -> void:
    if ready_ok:
        player.pause()
        transient_count = 0
        _present(player.seek_us(roundi(value * 1000000)))

func _step(direction: int) -> void:
    if ready_ok:
        player.pause()
        var current := roundi(timeline.value * 1000000)
        var target := current
        # Step real recorded samples, not an accumulated 33333-us approximation.
        if direction > 0:
            for frame in tape["frames"]:
                if frame[0] > current:
                    target = frame[0]
                    break
        else:
            for frame in tape["frames"]:
                if frame[0] < current:
                    target = frame[0]
                else:
                    break
        _present(player.seek_us(target))

func _speed(index: int) -> void:
    if index >= 0 and index < 5:
        player.set_speed([0.25, 0.5, 1.0, 2.0, 4.0][index])

func _save() -> void:
    if not ready_ok:
        return
    var error := DirAccess.make_dir_recursive_absolute(storage_dir)
    if error != OK:
        status_label.text = "Save directory failed: " + str(error)
        return
    var path := storage_dir.path_join("lab.vbreplay")
    status_label.text = "Saved synthetic lab replay." if store.save_tape(path, tape) else "Save failed: " + store.last_error

func _load_saved() -> bool:
    var loaded := store.load_tape(storage_dir.path_join("lab.vbreplay"))
    if not loaded.is_empty() and loaded["metadata"].get("map") != "replay-lab":
        status_label.text = "Load refused; this viewer accepts synthetic replay-lab recordings only."
        return false
    if loaded.is_empty() or not player.load_tape(loaded):
        status_label.text = "Load refused; current replay retained: " + store.last_error + " " + player.last_error
        return false
    tape = loaded
    timeline.min_value = float(tape["start_us"]) / 1000000
    timeline.max_value = float(tape["end_us"]) / 1000000
    speed_menu.select(2)
    transient_count = 0
    ready_ok = true
    _present(player.seek_us(player.bounds()["start_us"]))
    status_label.text = "Loaded synthetic replay. Seeking restores persistent markers without gameplay side effects."
    return true

func _recover() -> void:
    if not store.recover_tape(storage_dir.path_join("lab.vbreplay")):
        status_label.text = "Recovery refused: " + store.last_error
        return
    if _load_saved():
        status_label.text = "Recovered interrupted save. Any corrupt original was preserved as .corrupt."
