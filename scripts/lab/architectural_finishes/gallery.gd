extends Node3D
## Fixed neutral art studio. No game map, character, collision or illumination change.
const ASSET_ROOT := "res://artifacts/architectural_finishes_lab/"
var art: Node3D
var camera: Camera3D
var caption: Label
var specimen := "column"
var quality := "high"
var detail := false
var floor: MeshInstance3D
var lights: Array[DirectionalLight3D] = []

func _ready() -> void:
    var world := WorldEnvironment.new()
    world.environment = Environment.new()
    world.environment.background_mode = Environment.BG_COLOR
    world.environment.background_color = Color("#64717a")
    world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color = Color("#e0e9f2")
    world.environment.ambient_light_energy = 0.65
    add_child(world)
    for setup in [[Color("#ffe7cf"),1.5],[Color("#c7e1ff"),0.7]]:
        var light := DirectionalLight3D.new()
        light.light_color = setup[0]
        light.light_energy = setup[1]
        lights.append(light)
        add_child(light)
    floor = MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(8,8)
    floor.mesh = plane
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#6b747c")
    material.roughness = 0.8
    floor.material_override = material
    floor.position.y = -0.003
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
    if not choose_asset("column","high"):
        caption.text = "ARCHITECTURAL FINISHES | Prepare local GLBs"

func choose_asset(kind: String, value: String) -> bool:
    if kind not in ["column","ceiling"] or value not in ["high","low"]:
        return false
    var path := ASSET_ROOT + "%s-%s.glb" % [kind,value]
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
    var previous := art
    art = candidate
    add_child(art)
    if is_instance_valid(previous):
        remove_child(previous)
        previous.free()
    specimen = kind
    quality = value
    choose_view(detail)
    return true

func choose_view(value: bool) -> void:
    detail = value
    floor.visible = specimen == "column"
    if specimen == "column":
        lights[0].rotation_degrees = Vector3(-48,-23,0)
        lights[1].rotation_degrees = Vector3(-25,50,0)
        camera.size = 1.10 if detail else 3.35
        camera.position = Vector3(1.7,1,3.2) if detail else Vector3(3,2.5,5)
        camera.look_at(Vector3(0,0.43 if detail else 1.19,0))
    else:
        lights[0].rotation_degrees = Vector3(48,-23,0)
        lights[1].rotation_degrees = Vector3(25,50,0)
        camera.size = 1.05 if detail else 2.46
        camera.position = Vector3(1.4,-2.7,2) if detail else Vector3(2.3,-3.1,3.2)
        camera.look_at(Vector3(0.31,-0.02,0.29) if detail else Vector3.ZERO)
    caption.text = "FINISH ART | %s | %s | %s | F1 high  F2 low  F3 camera  F4 specimen" % [specimen,quality,"detail" if detail else "wide"]

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: choose_asset(specimen,"high")
            KEY_F2: choose_asset(specimen,"low")
            KEY_F3: choose_view(not detail)
            KEY_F4: choose_asset("ceiling" if specimen=="column" else "column",quality)
