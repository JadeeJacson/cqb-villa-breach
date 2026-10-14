extends Node3D
## Run scenes/dev/level_sample_lab.tscn with F6 or the documented command.
## Reuses the current real Player; capture mode is static visual QA, not a playtest.
const Builder = preload("res://scripts/world/level_sample_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
var sample: Dictionary
var player: Player
var status: Label
var capture_directory := ""

func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--capture-dir="):
            capture_directory = arg.trim_prefix("--capture-dir=")
    _start.call_deferred()

func _start() -> void:
    sample = Builder.create(self)
    if not sample.ok:
        push_error("M0 build failed: " + sample.error)
        get_tree().quit(1)
        return
    _overlay()
    var ready: Dictionary = await Builder.bake(sample.root)
    if not ready.ready:
        push_error("M0 navigation failed: " + ready.reason)
        get_tree().quit(1)
        return
    status.text = "NAV: queryable · doors still need physical checks"
    if not capture_directory.is_empty():
        await _captures()
        return
    player = Player.new()
    add_child(player)
    player.position = Definition.vec3(sample.definition.anchors["start.player"].position) + Vector3.UP * .05
    player._yaw = -PI * .5
    player.rotation.y = player._yaw
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _overlay() -> void:
    var canvas := CanvasLayer.new()
    canvas.layer = 20
    add_child(canvas)
    var panel := PanelContainer.new()
    panel.position = Vector2(24, 24)
    panel.custom_minimum_size = Vector2(470, 0)
    var style := StyleBoxFlat.new()
    style.bg_color = Color(.025, .035, .048, .92)
    style.border_color = Color(.20, .28, .35)
    style.set_border_width_all(1)
    style.set_corner_radius_all(6)
    style.content_margin_left = 16
    style.content_margin_right = 16
    style.content_margin_top = 12
    style.content_margin_bottom = 12
    panel.add_theme_stylebox_override("panel", style)
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    canvas.add_child(panel)
    var lines := VBoxContainer.new()
    lines.add_theme_constant_override("separation", 6)
    panel.add_child(lines)
    for text in ["M0 / ROOM · DOOR · STAIR", "Engineering sample — not final environment art", "WASD + Mouse · F door · T flashlight · Esc cursor"]:
        var label := Label.new()
        label.text = text
        label.add_theme_font_size_override("font_size", 18 if text.begins_with("M0") else 14)
        lines.add_child(label)
    status = Label.new()
    status.add_theme_font_size_override("font_size", 14)
    status.text = "NAV: building"
    lines.add_child(status)
    if capture_directory.is_empty():
        var cross := Label.new()
        cross.text = "+"
        cross.add_theme_font_size_override("font_size", 18)
        canvas.add_child(cross)
        cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
        cross.position -= Vector2(5, 12)

func _process(_delta: float) -> void:
    if player != null and is_instance_valid(player):
        var location: Dictionary = sample.definition.locate(sample.root.to_local(player.global_position))
        var label: String = location.get("room_id", "")
        if location.status == "connector":
            label = location.portal_id
        elif label.is_empty():
            label = location.status
        status.text = "NAV: queryable · SPACE: " + label

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED)
        get_viewport().set_input_as_handled()

func _captures() -> void:
    if DisplayServer.get_name() == "headless":
        push_error("Visual capture requires a real rendering display, not headless dummy rendering")
        get_tree().quit(1)
        return
    var error := DirAccess.make_dir_recursive_absolute(capture_directory)
    if error != OK:
        push_error("Cannot create visual capture directory")
        get_tree().quit(1)
        return
    sample.door.restore_to(sample.door.global_position, Door.FULL_ANGLE, 1)
    var camera := Camera3D.new()
    camera.near = .04
    camera.fov = 75
    camera.current = true
    add_child(camera)
    var views := [
        {"name": "room", "position": Vector3(-2.7, 1.62, 5.2), "look": Vector3(1.4, 1.4, 2.8)},
        {"name": "corridor", "position": Vector3(3.3, 1.62, 6.8), "look": Vector3(2.2, 1.4, 1.2)},
        {"name": "stair", "position": Vector3(5.35, 1.62, 6.8), "look": Vector3(5.35, 3.8, -.8)},
    ]
    for view in views:
        camera.position = view.position
        camera.look_at(view.look)
        for _frame in 5:
            await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        var path := capture_directory.path_join(view.name + ".png")
        if image == null or image.is_empty() or image.save_png(path) != OK:
            push_error("Visual capture failed: " + view.name)
            get_tree().quit(1)
            return
        print("[M0-CAPTURE] ", view.name, " ", image.get_size())
    get_tree().quit(0)
