extends Node3D
## Pure art lab: no shooting, ammo, gameplay events or character bone writers.
const Asset = preload("res://scripts/weapons/labs/carbine_asset.gd")
var model: Node3D
var magazine: Node3D
var seated: Transform3D
var camera: Camera3D
var status: Label
var view_name := "hero"
var show_out := false
var animate_pull := false
var clock := 0.0
var capture_path := ""
var studio: Node3D
var studio_viewport: SubViewport

func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--view="):
            view_name = arg.trim_prefix("--view=")
        elif arg == "--out":
            show_out = true
        elif arg.begins_with("--capture="):
            capture_path = arg.trim_prefix("--capture=")
    var panel := SubViewportContainer.new()
    panel.position = Vector2(32,112)
    panel.size = Vector2(1216,480)
    panel.stretch = true
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(panel)
    studio_viewport = SubViewport.new()
    studio_viewport.size = Vector2i(1216,480)
    studio_viewport.own_world_3d = true
    studio_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    panel.add_child(studio_viewport)
    studio = Node3D.new()
    studio_viewport.add_child(studio)
    var loaded := Asset.instantiate_checked()
    if loaded["root"] == null:
        push_error("CARBINE_LAB rejected required asset: " + str(loaded["failures"]))
        get_tree().quit(1)
        return
    model = loaded["root"]
    studio.add_child(model)
    magazine = Asset.find_named(model,"WPN_Magazine")
    seated = magazine.transform
    var world := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color(0.055,0.067,0.081)
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.78,0.84,0.92)
    environment.ambient_light_energy = 0.30
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = environment
    studio.add_child(world)
    for setup in [[Vector3(0.7,1.0,0.4),0.75],[Vector3(-0.6,0.4,-0.5),0.50],[Vector3(-0.3,-0.5,0.3),0.22]]:
        var light := DirectionalLight3D.new()
        light.light_energy = setup[1]
        light.shadow_enabled = true
        studio.add_child(light)
        light.position = setup[0]
        light.look_at(Vector3(0,0,-0.16))
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.near = 0.01
    camera.far = 10
    studio.add_child(camera)
    camera.current = true
    build_ui()
    select_view(view_name)
    set_out(show_out)
    if not capture_path.is_empty():
        for i in range(8):
            await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        var error := image.save_png(capture_path)
        print("CARBINE_CAPTURE_DONE view=%s out=%s path=%s status=%d renderer=%s" % [view_name,show_out,capture_path,error,RenderingServer.get_video_adapter_name()])
        get_tree().quit(0 if error == OK else 1)

func build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.position = Vector2(32,24)
    title.text = "WEAPON STUDY  /  CARBINE V1.0"
    title.add_theme_font_size_override("font_size",24)
    layer.add_child(title)
    var note := Label.new()
    note.position = Vector2(32,60)
    note.text = "AR-pattern exterior  |  Metres  |  No production weapon replacement"
    note.add_theme_font_size_override("font_size",16)
    note.modulate = Color(0.70,0.79,0.87)
    layer.add_child(note)
    status = Label.new()
    status.position = Vector2(32,620)
    status.add_theme_font_size_override("font_size",18)
    layer.add_child(status)
    var keys := Label.new()
    keys.position = Vector2(32,670)
    keys.text = "1 Side   2 Top   3 Grip   4 Well   5 Hero   6 Sight   |   M Remove / insert   Space Pull demo   R Reset"
    keys.add_theme_font_size_override("font_size",16)
    keys.modulate = Color(0.7,0.79,0.87)
    layer.add_child(keys)

func select_view(label: String) -> void:
    view_name = label
    var target := Vector3(0,0.02,-0.155)
    var position_ := Vector3(1.2,0.02,-0.155)
    var up := Vector3.UP
    camera.size = 0.52
    match label:
        "side":
            if show_out or animate_pull:
                target.y -= 0.11
                position_.y -= 0.11
                camera.size = 0.68
        "top":
            position_ = Vector3(0,1.2,-0.155)
            up = Vector3.RIGHT
        "grip":
            target = Vector3(0,-0.008,-0.028)
            position_ = target + Vector3(0.65,0.07,0.22)
            camera.size = 0.33
        "well":
            target = Vector3(0,-0.025,-0.101)
            position_ = target + Vector3(0.32,-0.35,0.20)
            camera.size = 0.32
        "hero":
            position_ = Vector3(0.95,0.40,0.45)
            camera.size = 0.60
            if show_out or animate_pull:
                target.y -= 0.11
                position_.y -= 0.11
                camera.size = 0.68
        "sight":
            target = Vector3(0,0.155,0.01)
            position_ = target + Vector3(0,0,0.60)
            camera.size = 0.12
        _:
            push_error("unknown capture view: " + label)
            get_tree().quit(1)
            return
    camera.position = position_
    camera.look_at(target,up)
    update_status()

func set_out(out: bool) -> void:
    show_out = out
    magazine.transform = seated
    if out:
        magazine.position += Vector3.DOWN * 0.22
    select_view(view_name)
    update_status()

func update_status() -> void:
    if status == null:
        return
    status.text = "%s  |  %s\nBody / magazine independent. Pull axis: -Y, travel 0.220 m. Human reload NOT accepted." % [view_name.to_upper(), "MAGAZINE REMOVED" if show_out else "MAGAZINE SEATED"]

func _process(delta: float) -> void:
    if magazine == null or not animate_pull:
        return
    clock += delta
    var t := (sin(clock * PI - PI/2) + 1.0) / 2.0
    magazine.transform = seated
    magazine.position += Vector3.DOWN * 0.22 * t
    show_out = t > 0.5
    update_status()

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_1: select_view("side")
        KEY_2: select_view("top")
        KEY_3: select_view("grip")
        KEY_4: select_view("well")
        KEY_5: select_view("hero")
        KEY_6: select_view("sight")
        KEY_M:
            animate_pull = false
            set_out(not show_out)
        KEY_SPACE:
            animate_pull = not animate_pull
            clock = 0.0
            select_view(view_name)
        KEY_R:
            animate_pull = false
            set_out(false)
