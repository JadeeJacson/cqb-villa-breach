extends Node3D
## Art-only fixed display of an original decorative fixture, no collision or gameplay.
const ASSET_ROOT := "res://artifacts/upholstered_bench_art_lab/"
var art: Node3D
var camera: Camera3D
var caption: Label
var quality := "high"
var palette := "sage"
var detail := false

func _ready() -> void:
    var world := WorldEnvironment.new()
    world.environment = Environment.new()
    world.environment.background_mode = Environment.BG_COLOR
    world.environment.background_color = Color("#64717a")
    world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color = Color("#d1dbe1")
    world.environment.ambient_light_energy = 0.7
    add_child(world)
    for setup in [[Vector3(-48, -23, 0), Color("#ffe7cf"), 1.6],[Vector3(-30, 50, 0),Color("#c7e1ff"),0.7]]:
        var light := DirectionalLight3D.new()
        light.rotation_degrees = setup[0]
        light.light_color = setup[1]
        light.light_energy = setup[2]
        add_child(light)
    var floor := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(8,8)
    floor.mesh = plane
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#6b747c")
    material.roughness = 0.8
    floor.material_override = material
    add_child(floor)
    camera = Camera3D.new()
    add_child(camera)
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.current = true
    var overlay := CanvasLayer.new()
    add_child(overlay)
    caption = Label.new()
    caption.position = Vector2(16,12)
    overlay.add_child(caption)
    choose_view(false)
    if not choose_quality("high"):
        caption.text = "UPHOLSTERED BENCH ART | Prepare local GLBs"

func choose_quality(value: String) -> bool:
    return choose_asset(palette,value)

func choose_asset(colorway: String, value: String) -> bool:
    if colorway not in ["sage","neutral"] or value not in ["high","low"]:
        return false
    var path := ASSET_ROOT + "%s/upholstered-bench-%s.glb" % [colorway,value]
    if not FileAccess.file_exists(path):
        return false
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    if document.append_from_file(path,state) != OK:
        return false
    var candidate := document.generate_scene(state) as Node3D
    if candidate == null:
        return false
    if candidate.find_children("*","MeshInstance3D",true,false).size()!=5:
        candidate.free()
        return false
    var old := art
    art = candidate
    add_child(art)
    if is_instance_valid(old):
        remove_child(old)
        old.free()
    quality = value
    palette = colorway
    update_caption()
    return true

func choose_view(value: bool) -> void:
    detail = value
    if detail:
        camera.size = 0.83
        camera.position = Vector3(1.4,1.5,2.5)
        camera.look_at(Vector3(0.27,0.43,0.13))
    else:
        camera.size = 2.6
        camera.position = Vector3(2.3,1.9,3.9)
        camera.look_at(Vector3(0,0.25,0))
    update_caption()

func update_caption() -> void:
    caption.text = "UPHOLSTERED BENCH ART | %s | %s | %s | F1 high  F2 low  F3 camera  F4 palette" % [palette,quality, "detail" if detail else "wide"]

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: choose_quality("high")
            KEY_F2: choose_quality("low")
            KEY_F3: choose_view(not detail)
            KEY_F4: choose_asset("neutral" if palette=="sage" else "sage",quality)

