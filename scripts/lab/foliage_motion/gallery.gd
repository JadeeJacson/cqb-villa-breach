extends Node3D
## One independent decorative specimen. All settings belong only to this scene.
const Rosette := preload("res://scripts/world/materials/rooted_rosette.gd")
const Sway := preload("res://scripts/lab/foliage_motion/sway.gdshader")
const MAX_SWAY := .025
const CULL_MARGIN := .026
const SIZE := Vector3(1.8,.82,1.8)
const SOIL := .15
const MODES := ["still","phase_a","phase_b","animate"]
var specimen: MeshInstance3D
var material: ShaderMaterial
var camera: Camera3D
var heading: Label
var mode := "still"

# CPU reference for the shader's geometry envelope; never used per frame.
static func offset_at(vertex: Vector3, uv: Vector2, amplitude: float, phase: float) -> Vector3:
    var t := clampf(uv.y,0.0,1.0)
    var angle := phase+vertex.x*3.0+vertex.z*2.0
    var reach := clampf(amplitude,0.0,MAX_SWAY)*t*t
    return Vector3(sin(angle)*reach,0.0,cos(angle)*reach)

static func parameters(requested: String) -> Dictionary:
    var active := requested if requested in MODES else "still"
    return {"mode":active,"amplitude_m":0.0 if active=="still" else MAX_SWAY,
        "animate":active=="animate","fixed_phase":PI if active=="phase_b" else 0.0}

func _ready() -> void:
    specimen=Rosette.create(SIZE,SOIL,Color("#385746"),Color("#668060"),27)
    specimen.name="Specimen"
    material=ShaderMaterial.new()
    material.shader=Sway
    specimen.material_override=material
    specimen.extra_cull_margin=CULL_MARGIN
    add_child(specimen)
    var env := WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#343a43")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=.65
    add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-50,-30,0)
    light.light_energy=1.2
    light.shadow_enabled=false
    add_child(light)
    var pot := MeshInstance3D.new()
    var vessel := CylinderMesh.new()
    vessel.top_radius=.66
    vessel.bottom_radius=.54
    vessel.height=.22
    pot.mesh=vessel
    pot.position.y=SOIL-.11
    var pot_material := StandardMaterial3D.new()
    pot_material.albedo_color=Color("#63574a")
    pot_material.roughness=.92
    pot.material_override=pot_material
    add_child(pot)
    camera=Camera3D.new()
    camera.fov=35
    camera.position=Vector3(0,1.37,2.8)
    camera.current=true
    add_child(camera)
    camera.look_at(Vector3(0,.45,0))
    var overlay := CanvasLayer.new()
    add_child(overlay)
    heading=Label.new()
    heading.position=Vector2(16,12)
    overlay.add_child(heading)
    select_mode("still")

func select_mode(requested: String) -> Dictionary:
    var config := parameters(requested)
    mode=config.mode
    for key in ["amplitude_m","animate","fixed_phase"]:
        material.set_shader_parameter(key,config[key])
    heading.text="Foliage motion | F1 still | F2 phase 0 | F3 phase pi | F4 animate\n%s | 25 mm maximum tip offset; no simulation"%mode
    return config

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: select_mode("still")
            KEY_F2: select_mode("phase_a")
            KEY_F3: select_mode("phase_b")
            KEY_F4: select_mode("animate")
