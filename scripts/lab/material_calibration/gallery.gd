extends Node3D
## Independent non-game material comparison. No gameplay scene imports, no
## physics, no per-frame script, no global renderer or quality settings.
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const Calibration := preload("res://scripts/lab/material_calibration/calibration.gdshader")
# Ordinary TV station authored palette from PropMaterials.default, no extra
# catalogue material_defs override these keys. Mall tint is a multiplier,
# not necessarily an authored flat colour, so not used as a target.
const ROWS := [
    {"name":"Wood","role":"wood","color":Color(.55,.38,.24),"mean":Vector3(.1223,.0886,.0710),"roughness":.76},
    {"name":"Light wood","role":"wood","color":Color(.75,.60,.42),"mean":Vector3(.1223,.0886,.0710),"roughness":.74},
    {"name":"Dark wood","role":"wood","color":Color(.33,.23,.16),"mean":Vector3(.1223,.0886,.0710),"roughness":.82},
    {"name":"Fabric","role":"fabric","color":Color(.38,.42,.50),"mean":Vector3(.4647,.4762,.4854),"roughness":.95},
    {"name":"Dark fabric","role":"fabric","color":Color(.17,.19,.23),"mean":Vector3(.4647,.4762,.4854),"roughness":.96},
]
const ARMS := [-1.0,0.0,.35,1.0]
const TITLES := ["Flat anchor","Raw multiply","35% correction","Normalized"]

func _ready() -> void:
    var env_node := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#252a31")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color.WHITE
    env.ambient_light_energy = .48
    env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
    env_node.environment = env
    add_child(env_node)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-28,-28,0)
    light.light_energy = .9
    light.shadow_enabled = false
    add_child(light)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 7.7
    camera.position = Vector3(0,0,10)
    camera.current = true
    add_child(camera)
    var mesh := BoxMesh.new()
    mesh.size = Vector3(1.9,.82,.16)
    var surfaces := Node3D.new()
    surfaces.name = "Cards"
    add_child(surfaces)
    for column in ARMS.size():
        caption(TITLES[column],Vector3(-3.35+column*2.25,3.05,.13),.24)
    for index in ROWS.size():
        var row: Dictionary = ROWS[index]
        var y := 2.2-index*1.12
        caption(row.name,Vector3(-5.1,y,.13),.21)
        var textures := Surfaces.texture_set(row.role)
        for column in ARMS.size():
            var instance := MeshInstance3D.new()
            instance.name = "Card_%d_%d" % [index,column]
            instance.mesh = mesh
            instance.position = Vector3(-3.35+column*2.25,y,0)
            var material := ShaderMaterial.new()
            material.shader = Calibration
            material.set_shader_parameter("base_color",row.color)
            material.set_shader_parameter("scan_mean",row.mean)
            material.set_shader_parameter("base_roughness",row.roughness)
            material.set_shader_parameter("correction",ARMS[column])
            for channel in 3:
                material.set_shader_parameter("scan_"+["albedo","normal","orm"][channel],textures[channel])
            instance.material_override = material
            surfaces.add_child(instance)
    caption("Q1 material calibration  |  Same light, same scan, different albedo",Vector3(0,-3.0,.13),.20)

func caption(value: String, position_: Vector3, scale_: float) -> void:
    var label := Label3D.new()
    label.text = value
    label.modulate = Color("#d9dde4")
    label.font_size = 32
    label.pixel_size = scale_/32.0
    label.no_depth_test = true # Only this independent educational gallery.
    label.position = position_
    add_child(label)
