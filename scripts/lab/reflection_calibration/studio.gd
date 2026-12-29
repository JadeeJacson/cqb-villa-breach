extends Node3D
## Fixed, non-game material studio. Profile switches affect only this
## Environment and one static ReflectionProbe. No global settings writes.
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const PROFILES := ["linear","probe","agx"]
const ROUGHNESSES := [.16,.46,.82]
var environment: Environment
var probe: ReflectionProbe
var heading: Label
var active_profile := "linear"
var supported_renderer := false

static func profile_config(request: String, forward_plus: bool) -> Dictionary:
    var valid := request in PROFILES
    var supported := valid and (request=="linear" or forward_plus)
    var active := request if supported else "linear"
    return {"requested":request,"active":active,"supported":supported,
        "probe":active!="linear","tonemap":Environment.TONE_MAPPER_AGX if active=="agx" else Environment.TONE_MAPPER_LINEAR}

func _ready() -> void:
    supported_renderer=RenderingServer.get_current_rendering_method()=="forward_plus" and DisplayServer.get_name()!="headless"
    var env_node := WorldEnvironment.new()
    environment=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#252a31")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color.WHITE
    environment.ambient_light_energy=.48
    environment.tonemap_exposure=1.0
    environment.ssr_enabled=false
    environment.ssao_enabled=false
    environment.ssil_enabled=false
    environment.sdfgi_enabled=false
    environment.volumetric_fog_enabled=false
    environment.glow_enabled=false
    env_node.environment=environment
    add_child(env_node)
    var light := DirectionalLight3D.new()
    light.name="FixedLight"
    light.rotation_degrees=Vector3(-35,-22,0)
    light.light_energy=1.2
    light.shadow_enabled=false
    add_child(light)
    var camera := Camera3D.new()
    camera.name="FixedCamera"
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=6.0
    camera.position=Vector3(0,0,9)
    camera.current=true
    add_child(camera)
    var geometry := Node3D.new()
    geometry.name="StudioGeometry"
    add_child(geometry)
    # Opaque fixed reflector panels form a small photographic studio.
    box(geometry,"Backdrop",Vector3(0,0,-2.4),Vector3(10,5.6,.1),plain(Color("#59606a")))
    box(geometry,"Base",Vector3(0,-2.35,0),Vector3(10,.2,5),plain(Color("#40454d")))
    box(geometry,"WarmPanel",Vector3(-4.4,0,.8),Vector3(.14,4,3.6),plain(Color("#d4aa6b")))
    box(geometry,"CoolPanel",Vector3(4.4,0,.8),Vector3(.14,4,3.6),plain(Color("#688ebb")))
    var sphere := SphereMesh.new()
    sphere.radius=.58
    sphere.height=1.16
    sphere.radial_segments=48
    sphere.rings=24
    var samples := Node3D.new()
    samples.name="Samples"
    geometry.add_child(samples)
    for row in 2:
        for column in ROUGHNESSES.size():
            var metallic: float=0.0 if row==0 else 1.0
            var role: String="tile" if row==0 else "steel"
            var material := StandardMaterial3D.new()
            Surfaces.finish(material,role,.8,Color.WHITE,ROUGHNESSES[column],metallic)
            # Isolate a known roughness parameter; maps for albedo, normal
            # and AO remain the same along each row.
            material.roughness_texture=null
            var sample := MeshInstance3D.new()
            sample.name="Sample_%d_%d"%[row,column]
            sample.mesh=sphere
            sample.position=Vector3(-2.1+column*2.1,1.05-row*2.1,0)
            sample.material_override=material
            samples.add_child(sample)
    probe=ReflectionProbe.new()
    probe.name="StaticStudioProbe"
    probe.visible=false
    probe.size=Vector3(9.5,5.5,5.2)
    probe.max_distance=8.0
    probe.interior=true
    probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
    probe.enable_shadows=false
    probe.box_projection=true
    probe.update_mode=ReflectionProbe.UPDATE_ONCE
    add_child(probe)
    var overlay := CanvasLayer.new()
    add_child(overlay)
    heading=Label.new()
    heading.position=Vector2(18,14)
    heading.add_theme_font_size_override("font_size",18)
    overlay.add_child(heading)
    for index in ROUGHNESSES.size():
        caption("Roughness %.2f"%ROUGHNESSES[index],Vector3(-2.1+index*2.1,2.25,.7))
    caption("TILE / dielectric",Vector3(-3.6,1.05,.7))
    caption("STEEL / metallic",Vector3(-3.6,-1.05,.7))
    var requested := "linear"
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--profile="):
            requested=arg.trim_prefix("--profile=")
    select_profile(requested)

func select_profile(requested: String) -> Dictionary:
    var config := profile_config(requested,supported_renderer)
    active_profile=config.active
    environment.tonemap_mode=config.tonemap
    probe.visible=config.probe
    heading.text="Reflection studio | %s | F1 linear · F2 probe · F3 AGX"%active_profile
    if not config.supported:
        heading.text+=" | requested profile unavailable"
    return config

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: select_profile("linear")
            KEY_F2: select_profile("probe")
            KEY_F3: select_profile("agx")

func plain(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color=color
    material.roughness=.9
    return material

func box(parent: Node3D, id: String, position_: Vector3, size_: Vector3, material: Material) -> void:
    var mesh := BoxMesh.new()
    mesh.size=size_
    var node := MeshInstance3D.new()
    node.name=id
    node.mesh=mesh
    node.material_override=material
    node.position=position_
    parent.add_child(node)

func caption(value: String, position_: Vector3) -> void:
    var label := Label3D.new()
    label.text=value
    label.font_size=32
    label.pixel_size=.006
    label.position=position_
    label.modulate=Color.WHITE
    label.no_depth_test=true
    add_child(label)
