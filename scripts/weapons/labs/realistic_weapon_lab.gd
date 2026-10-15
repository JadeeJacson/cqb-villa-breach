extends Node3D
const Asset = preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
var family := "ar"
var view_name := "hero"
var capture_path := ""
var model: Node3D
var magazine: Node3D
var seated: Transform3D
var camera: Camera3D
var studio: Node3D
var viewport: SubViewport
var title: Label
var status: Label
var out := false
var moving := false
var clock := 0.0

func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--family="): family = arg.trim_prefix("--family=")
        if arg.begins_with("--view="): view_name = arg.trim_prefix("--view=")
        if arg.begins_with("--capture="): capture_path = arg.trim_prefix("--capture=")
        if arg == "--out": out = true
    var panel := SubViewportContainer.new()
    panel.position = Vector2(24,96)
    panel.size = Vector2(1552,688)
    panel.stretch = true
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(panel)
    viewport = SubViewport.new()
    viewport.size = Vector2i(1552,688)
    viewport.own_world_3d = true
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    panel.add_child(viewport)
    studio = Node3D.new()
    viewport.add_child(studio)
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.033,0.040,0.049)
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(.30,.36,.44)
    sky_material.sky_horizon_color = Color(.62,.66,.72)
    sky_material.ground_bottom_color = Color(.13,.15,.18)
    sky_material.ground_horizon_color = Color(.40,.43,.48)
    var sky := Sky.new()
    sky.sky_material = sky_material
    env.sky = sky
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_color = Color(.78,.83,.90)
    env.ambient_light_energy = .45
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    var world := WorldEnvironment.new()
    world.environment = env
    studio.add_child(world)
    # Studio-only lights, no production gun-only light or main-world changes.
    for row in [[Vector3(.7,.9,.25),1.2,Color(1.0,.93,.84)],[Vector3(-.6,.4,-.4),.8,Color(.69,.81,1.0)],[Vector3(.1,-.4,-.8),.55,Color(.9,.95,1.0)]]:
        var light := DirectionalLight3D.new()
        light.light_energy = row[1]
        light.light_color = row[2]
        light.shadow_enabled = true
        studio.add_child(light)
        light.position = row[0]
        light.look_at(Vector3(0,.03,-.10))
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.near = .01
    camera.far = 10
    studio.add_child(camera)
    camera.current = true
    build_ui()
    if not load_family(family): return
    if not capture_path.is_empty():
        for i in range(12): await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var error := get_viewport().get_texture().get_image().save_png(capture_path)
        print("REALISM_CAPTURE_DONE family=%s view=%s out=%s error=%d renderer=%s" % [family,view_name,out,error,RenderingServer.get_video_adapter_name()])
        get_tree().quit(0 if error == OK else 1)

func build_ui() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    title = Label.new()
    title.position = Vector2(32,20)
    title.add_theme_font_size_override("font_size",27)
    canvas.add_child(title)
    var note := Label.new()
    note.position = Vector2(32,58)
    note.text = "PHOTO-REFERENCED EXTERIOR CANDIDATE  /  Original meshes & surface textures  /  Demo retained"
    note.add_theme_font_size_override("font_size",15)
    note.modulate = Color(.64,.72,.79)
    canvas.add_child(note)
    status = Label.new()
    status.position = Vector2(32,807)
    status.add_theme_font_size_override("font_size",19)
    canvas.add_child(status)
    var hint := Label.new()
    hint.position = Vector2(32,846)
    hint.text = "A / K Family    1 Side    2 Opposite    3 Top    4 Receiver    5 Hero    6 Well    M Separate magazine    Space Motion    R Reset"
    hint.add_theme_font_size_override("font_size",16)
    hint.modulate = Color(.64,.72,.79)
    canvas.add_child(hint)

func load_family(value: String) -> bool:
    var result := Asset.instantiate_checked(value)
    if result["root"] == null:
        push_error("REALISM_LAB rejected: " + str(result["failures"]))
        get_tree().quit(1)
        return false
    if model != null: model.free()
    family = value
    model = result["root"]
    studio.add_child(model)
    magazine = Asset.find_named(model,"WPN_Magazine")
    seated = magazine.transform
    title.text = "EXTERIOR STUDY  /  " + ("01  MODERN CARBINE" if family == "ar" else "02  WOOD-FURNITURE RIFLE")
    select_view(view_name)
    set_out(out)
    return true

func select_view(value: String) -> void:
    view_name = value
    var target := Vector3(0,.005,-.110)
    var pos := target + Vector3(1,.26,.55)
    var up := Vector3.UP
    camera.size = .45
    match value:
        "side": pos = target + Vector3(1,0,0)
        "left": pos = target + Vector3(-1,0,0)
        "top":
            pos = target + Vector3(0,1,0)
            up = Vector3.RIGHT
        "detail":
            target = Vector3(0,.01,-.045)
            pos = target + Vector3(.65,.15,.25)
            camera.size = .29
        "well":
            target = Vector3(0,.005,-.108)
            pos = target + Vector3(.40,-.30,.16)
            camera.size = .25
        "hero": pass
        _:
            push_error("unknown view " + value)
            get_tree().quit(1)
            return
    if (out or moving) and value not in ["detail","well"]:
        target.y -= .10
        pos.y -= .10
        camera.size = maxf(camera.size,.63)
    camera.position = pos
    camera.look_at(target,up)
    update_status()

func set_out(value: bool) -> void:
    out = value
    magazine.transform = seated
    if out: magazine.position += Vector3.DOWN * .24
    select_view(view_name)

func update_status() -> void:
    status.text = "%s  /  %s     •     Exterior only — character hold / complete reload not accepted" % [view_name.to_upper(),"MAGAZINE SEPARATED" if out else "MAGAZINE SEATED"]

func _process(delta: float) -> void:
    if not moving or magazine == null: return
    clock += delta
    var t := (1.0-cos(clock*PI))*.5
    magazine.transform = seated
    magazine.position += Vector3.DOWN * .24 * t

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo: return
    match event.keycode:
        KEY_A: load_family("ar")
        KEY_K: load_family("ak")
        KEY_1: select_view("side")
        KEY_2: select_view("left")
        KEY_3: select_view("top")
        KEY_4: select_view("detail")
        KEY_5: select_view("hero")
        KEY_6: select_view("well")
        KEY_M:
            moving = false
            set_out(not out)
        KEY_SPACE:
            moving = not moving
            clock = 0
            select_view(view_name)
        KEY_R:
            moving = false
            set_out(false)
