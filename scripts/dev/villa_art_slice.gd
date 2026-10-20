extends Node3D
## Actual imported game environment and real Player. Capture mode is explicitly
## a static visual inspection, not simulated manual play or hardware acceptance.
const Builder = preload("res://scripts/world/villa_living_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
const Perf = preload("res://scripts/ui/perf_probe.gd")
const Ui = preload("res://scripts/ui/ui_kit.gd")
var sample: Dictionary
var player: Player
var status: Label
var low := false
var practicals := true
var capture_directory := ""
var capture_views: PackedStringArray = []
var old_occlusion := false
var startup_state := "loading"
var startup_failure: Dictionary = {}

func _ready() -> void:
    old_occlusion = get_viewport().use_occlusion_culling
    get_viewport().use_occlusion_culling = true
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--capture-dir="):
            capture_directory = arg.trim_prefix("--capture-dir=")
        elif arg.begins_with("--capture-views="):
            capture_views = arg.trim_prefix("--capture-views=").split(",")
    _start.call_deferred()

func _exit_tree() -> void:
    if is_instance_valid(Effects.level_root) and is_ancestor_of(Effects.level_root):
        Effects.level_root = null
    if is_instance_valid(get_viewport()):
        get_viewport().use_occlusion_culling = old_occlusion
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _start() -> void:
    if startup_state != "loading":
        return
    sample = Builder.create(self)
    if not sample.ok:
        _startup_failed({"ready": false, "reason": sample.error}, "assets")
        return
    var ready: Dictionary = await Builder.bake(sample.root)
    if not is_inside_tree() or startup_state != "loading":
        return
    if not ready.ready:
        _startup_failed(ready, "navigation")
        return
    startup_state = "ready"
    print("[VILLA-NAV-READY] ", JSON.stringify(ready))
    print("[VILLA-STRUCTURE] ", JSON.stringify(sample.stats))
    if not capture_directory.is_empty():
        await _captures()
        return
    _overlay()
    player = Player.new()
    add_child(player)
    player.position = Definition.vec3(sample.definition.anchors["start.player"].position) + Vector3.UP * .03
    var look := Vector3(-4.6, 0, 1.30) - player.position
    player._yaw = atan2(-look.x, -look.z)
    player.rotation.y = player._yaw
    player.flashlight_on = false
    player.flashlight.visible = false
    Perf.reset_window()
    add_child(Perf.new())
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _overlay() -> void:
    var canvas := CanvasLayer.new()
    canvas.layer = 20
    add_child(canvas)
    var panel := PanelContainer.new()
    panel.name = "PreviewHelp"
    panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    # Bottom anchors already include viewport height. Use relative offsets,
    # not viewport height again (which put the panel at y=1324 on a 720px view).
    panel.offset_left = 22
    panel.offset_right = 572
    panel.offset_top = -132
    panel.offset_bottom = -16
    panel.custom_minimum_size = Vector2(550, 116)
    var style := Ui.panel_style(Color(.025,.032,.040,.88), Color(.28,.30,.25), 3, 12.0)
    panel.add_theme_stylebox_override("panel", style)
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    canvas.add_child(panel)
    var lines := VBoxContainer.new()
    lines.add_theme_constant_override("separation", 4)
    panel.add_child(lines)
    var title := Label.new()
    title.text = "新别墅 · 起居翼 / 制作中"
    Ui.ink(title, 17, Color(.91,.88,.78), true, 0)
    lines.add_child(title)
    var help := Label.new()
    help.text = "WASD 移动 · F 门 · T 手电 · F8 室内灯 · F9 画质 · F3 统计"
    Ui.ink(help, 13, Color(.74,.78,.79), false, 0)
    lines.add_child(help)
    status = Label.new()
    Ui.ink(status, 13, Color(.60,.66,.64), false, 0)
    lines.add_child(status)
    var note := Label.new()
    note.text = "尚未接入完整任务与敌人布点 · Esc 放开鼠标 · Shift+Esc 主菜单"
    Ui.ink(note, 12, Color(.56,.59,.59), false, 0)
    lines.add_child(note)
    var cross := Label.new()
    cross.text = "+"
    cross.add_theme_font_size_override("font_size", 16)
    canvas.add_child(cross)
    cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    cross.position -= Vector2(4,11)

func _process(_delta: float) -> void:
    if player == null or status == null:
        return
    var location: Dictionary = sample.definition.locate(sample.root.to_local(player.global_position))
    var room_id: String = location.get("room_id", "")
    var room: Dictionary = sample.definition.rooms.get(room_id, {})
    status.text = "%s · %s · 室内灯 %s" % [room.get("label", location.status), "Low" if low else "Balanced", "开" if practicals else "关"]

func _return_to_menu() -> void:
    get_tree().paused = false
    GameState.auto_start = false
    var error: Error = get_tree().change_scene_to_file("res://scenes/main.tscn")
    if error != OK:
        push_error("Cannot return to main menu")

func _startup_failed(result: Dictionary, phase: String) -> void:
    startup_state = "failed"
    startup_failure = {"phase": phase, "result": result}
    if not capture_directory.is_empty():
        push_error("Villa art capture startup failed: " + JSON.stringify(startup_failure))
        get_tree().quit(1)
        return
    # An optional art preview must not terminate the entire game. This is an
    # explicit application failure, with raw diagnostics, not a silent retry.
    printerr("[VILLA-ART-STARTUP-FAILED] ", JSON.stringify(startup_failure))
    if is_instance_valid(player):
        player.queue_free()
    player = null
    status = null
    if is_instance_valid(sample.get("root")):
        if Effects.level_root == sample.root:
            Effects.level_root = null
        sample.root.queue_free()
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    var canvas := CanvasLayer.new()
    canvas.layer = 40
    add_child(canvas)
    var panel := PanelContainer.new()
    panel.name = "PreviewFailure"
    panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    panel.offset_left = -260
    panel.offset_right = 260
    panel.offset_top = -108
    panel.offset_bottom = 108
    panel.custom_minimum_size = Vector2(520, 216)
    panel.add_theme_stylebox_override("panel", Ui.panel_style(Color(.025,.032,.040,.96), Color(.49,.34,.22), 3, 20.0))
    canvas.add_child(panel)
    var lines := VBoxContainer.new()
    lines.add_theme_constant_override("separation", 12)
    panel.add_child(lines)
    for text in ["环境预览未能载入", "原因：" + str(result.get("reason", "unknown")), "原游戏未被替换。可以返回主菜单，完整诊断已记录。"]:
        var label := Label.new()
        label.text = text
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        Ui.ink(label, 18 if lines.get_child_count() == 0 else 14, Color(.88,.85,.78), lines.get_child_count() == 0, 0)
        lines.add_child(label)
    var button := Button.new()
    button.name = "ReturnMain"
    button.text = "返回主菜单  ·  Shift+Esc"
    button.custom_minimum_size.y = 44
    button.pressed.connect(_return_to_menu)
    lines.add_child(button)
    button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    if event.keycode == KEY_ESCAPE:
        if event.shift_pressed:
            get_viewport().set_input_as_handled()
            _return_to_menu()
            return  # Current scene is removed immediately; do not use its viewport.
        if startup_state == "ready":
            Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED)
        else:
            Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
        get_viewport().set_input_as_handled()
        return
    if startup_state != "ready":
        return
    if event.keycode == KEY_F8:
        practicals = not practicals
        Builder.set_practicals(sample, practicals)
        get_viewport().set_input_as_handled()
    elif event.keycode == KEY_F9:
        low = not low
        Builder.apply_quality(sample.environment, sample.lights, low)
        Perf.reset_window()
        get_viewport().set_input_as_handled()

func _captures() -> void:
    if DisplayServer.get_name() == "headless":
        push_error("Visual inspection requires a real rendering display")
        get_tree().quit(1)
        return
    if DirAccess.make_dir_recursive_absolute(capture_directory) != OK:
        push_error("Cannot create capture directory")
        get_tree().quit(1)
        return
    var camera := Camera3D.new()
    camera.near = .04
    camera.fov = 70
    camera.current = true
    add_child(camera)
    var views := [
        {"name":"living", "position":Vector3(-1.15,1.62,4.25), "look":Vector3(-4.65,1.16,1.35)},
        {"name":"living_reverse", "position":Vector3(-6.9,1.62,-.72), "look":Vector3(-.10,1.30,3.25)},
        {"name":"dining", "position":Vector3(.78,1.62,3.5), "look":Vector3(3.52,1.32,-.6)},
        {"name":"gallery", "position":Vector3(5.25,1.62,5.05), "look":Vector3(.15,1.40,6.6)},
        {"name":"stair", "position":Vector3(7.5,1.62,6.25), "look":Vector3(7.5,3.55,-1.7)},
        {"name":"upper", "position":Vector3(6.85,5.02,-4.42), "look":Vector3(1.7,4.62,-3.75)},
        {"name":"entry", "position":Vector3(-.75,1.62,7.48), "look":Vector3(-2.45,1.30,4.95)}]
    var measurements: Array = []
    for view in views:
        if not capture_views.is_empty() and view.name not in capture_views:
            continue
        sample.door.restore_to(sample.door.global_position, Door.FULL_ANGLE if view.name == "entry" else 0.0, 1)
        camera.position = view.position
        camera.look_at(view.look)
        for frame in 5:
            await RenderingServer.frame_post_draw
        var image: Image = get_viewport().get_texture().get_image()
        var path: String = capture_directory.path_join(String(view.name) + ".png")
        if image == null or image.is_empty() or image.save_png(path) != OK:
            push_error("Actual engine capture failed: " + String(view.name))
            get_tree().quit(1)
            return
        var row := {"view":view.name, "size":[image.get_width(),image.get_height()],
            "renderer":RenderingServer.get_current_rendering_method(),
            "engine_draw_calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
            "engine_primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
            "static_inspection_not_manual_play":true, "target_hardware_fps":"not_measured"}
        measurements.append(row)
        print("[VILLA-CAPTURE] ", JSON.stringify(row))
    if measurements.is_empty():
        push_error("Capture selection matched no view; no false empty success")
        get_tree().quit(1)
        return
    var file := FileAccess.open(capture_directory.path_join("render-counters.json"), FileAccess.WRITE)
    file.store_string(JSON.stringify({"structure":sample.stats, "views":measurements}, "  ") + "\n")
    get_tree().quit(0)
