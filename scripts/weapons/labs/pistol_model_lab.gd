extends Node3D
## Independent asset viewer with demo-only ammo. Not a gameplay replacement.
const View := preload("res://scripts/fps/pistol/pistol_model_view.gd")
const Asset := preload("res://scripts/weapons/labs/pistol_weapon_asset.gd")
var view
var camera: Camera3D
var ammo_demo := 3
var label: Label

func _ready() -> void:
    view = View.new()
    add_child(view)
    if view.failure != "":
        push_error(view.failure)
        return
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.16,0.19,0.23)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.7,0.78,0.9)
    env.ambient_light_energy = 0.55
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.32,0.37,0.43)
    sky_material.sky_horizon_color = Color(0.65,0.68,0.72)
    sky_material.ground_bottom_color = Color(0.15,0.17,0.20)
    sky_material.ground_horizon_color = Color(0.45,0.48,0.52)
    sky.sky_material = sky_material
    env.sky = sky
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = env
    add_child(world)
    for row in [[Vector3(0.5,0.7,0.4),1.5],[Vector3(-0.5,0.25,-0.4),0.8]]:
        var light := DirectionalLight3D.new()
        add_child(light)
        light.rotation_degrees = row[0] * 100
        light.light_energy = row[1]
    camera = Camera3D.new()
    camera.near = 0.005
    add_child(camera)
    camera.current = true
    set_view("threequarter")
    var canvas := CanvasLayer.new()
    add_child(canvas)
    label = Label.new()
    label.position = Vector2(24,20)
    label.add_theme_font_size_override("font_size",18)
    canvas.add_child(label)
    label.text = "PISTOL / EXTERIOR LAB — NOT GAMEPLAY\n1 Left  2 Right  3 Top  4 Three-quarter  5 Iron ADS  6 Optic ADS\nSpace: demo shot (3 rounds)  R: demo committed reload/release  M: magazine out  C: cancel/reset\nF1: no optic  F2: SQ01  F3: SQ02"

func set_view(id: String) -> void:
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 0.32
    var target := Vector3(0,-0.025,-0.043)
    match id:
        "left": camera.position = Vector3(-0.5,-0.012,-0.04)
        "right": camera.position = Vector3(0.5,-0.012,-0.04)
        "top":
            camera.position = Vector3(0.025,0.5,-0.04)
        "threequarter": camera.position = Vector3(0.35,0.19,0.32)
        "fps_iron":
            camera.projection = Camera3D.PROJECTION_PERSPECTIVE
            camera.fov = 68
            camera.position = Vector3(0,0.057,0.31)
            target = Vector3(0,0.057,-0.13)
        "fps_optic":
            Asset.set_optic(view.weapon,"sq02_thinframe")
            camera.projection = Camera3D.PROJECTION_PERSPECTIVE
            camera.fov = 68
            camera.position = Vector3(0,0.0835,0.31)
            target = Vector3(0,0.0835,-0.13)
    camera.look_at(target)
    _optic_camera()

func _optic_camera() -> void:
    var optic: Node3D = view.weapon.find_child("WPN_OpticAttachment",true,false)
    if optic != null:
        optic.camera = camera

func _process(delta: float) -> void:
    if view != null:
        view.advance(delta)

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_1: set_view("left")
        KEY_2: set_view("right")
        KEY_3: set_view("top")
        KEY_4: set_view("threequarter")
        KEY_5:
            Asset.set_optic(view.weapon,"none")
            set_view("fps_iron")
        KEY_6: set_view("fps_optic")
        KEY_SPACE:
            if ammo_demo > 0 and view.confirmed_shot(ammo_demo-1):
                ammo_demo -= 1
        KEY_R:
            ammo_demo = 3
            view.sample_magazine(0)
            if view.motion.locked:
                view.release_after_commit(ammo_demo,true)
        KEY_M: view.sample_magazine(1)
        KEY_C: view.reset_from_weapon(ammo_demo)
        KEY_F1: Asset.set_optic(view.weapon,"none")
        KEY_F2: Asset.set_optic(view.weapon,"sq01_frameless")
        KEY_F3: Asset.set_optic(view.weapon,"sq02_thinframe")
    _optic_camera()
