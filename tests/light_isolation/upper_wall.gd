extends Node3D
## Focused diagnostic: real published wall mesh + exact authored light parameters.
## No proxy wall, Player/Buddy, mission or full integrated preview acceptance.
const Policy = preload("res://scripts/world/villa_light_policy.gd")
var camera: Camera3D
var light: OmniLight3D
var output := "/data/upper-wall-isolation"
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() == 2 and args[0] == "--output-dir":
        output = args[1]
    DirAccess.make_dir_recursive_absolute(output)
    var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/villa_living_wing.json"))
    var shell: Node3D = load("res://assets/environment/villa_living/shell.gltf").instantiate()
    add_child(shell)
    var north: MeshInstance3D = shell.find_child("shell__UpperNorth",true,false)
    var bounds: AABB = north.global_transform * north.mesh.get_aabb()
    assert(bounds.position.distance_to(Vector3(0,3.4,-5.11)) < .002)
    assert(bounds.size.distance_to(Vector3(9,3.1,.22)) < .002)
    var catalog: Node3D = load("res://assets/environment/villa_living/material_plaster.gltf").instantiate()
    var material: StandardMaterial3D = _find(catalog,"VL_Catalog_plaster").duplicate()
    assert(material.albedo_texture != null and material.normal_texture != null and material.roughness_texture != null)
    catalog.free()
    var binding: Dictionary = spec.material_bindings.VL_Plaster
    material.albedo_color = Color(binding.tint[0],binding.tint[1],binding.tint[2])
    material.normal_scale = binding.normal_scale
    material.roughness = binding.roughness
    material.ao_enabled = true
    material.ao_texture = material.roughness_texture
    material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
    material.ao_light_affect = .35
    for index in north.mesh.get_surface_count():
        north.set_surface_override_material(index,material)
    var world := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color(.01,.01,.01)
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(.6,.65,.7)
    environment.ambient_light_energy = .025
    environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
    environment.tonemap_mode = Environment.TONE_MAPPER_ACES
    environment.tonemap_exposure = spec.environment.exposure
    world.environment = environment
    add_child(world)
    camera = Camera3D.new()
    camera.fov = 60
    camera.current = true
    add_child(camera)
    var rows: Array = []
    for row in spec.lighting:
        if row.id in ["UpperGallery","UpperSconce"]:
            rows.append(row)
    # This is a diagnostic receiver, never a substitute architectural wall.
    var witness := MeshInstance3D.new()
    var card := BoxMesh.new()
    card.size = Vector3(2,1.1,.02)
    var neutral := StandardMaterial3D.new()
    neutral.albedo_color = Color(.6,.6,.6)
    neutral.roughness = 1
    card.material = neutral
    witness.mesh = card
    witness.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(witness)
    var results: Array = []
    for row in rows:
        light = OmniLight3D.new()
        light.name = row.id
        light.position = Vector3(row.position[0],row.position[1],row.position[2])
        light.light_color = Color(row.color[0],row.color[1],row.color[2])
        light.light_energy = row.energy
        light.omni_range = row.range
        light.omni_attenuation = 1.4
        light.shadow_blur = 1.5
        light.set_meta("base_shadow",row.shadow)
        add_child(light)
        for side in ["front","back"]:
            var x: float = row.position[0]
            witness.position = Vector3(x,5.4,-6.3)
            witness.visible = side == "back"
            camera.position = Vector3(x,5.4,-3.7 if side == "front" else -5.35)
            camera.look_at(Vector3(x,5.4,-5 if side == "front" else -6.3),Vector3.UP)
            var modes := ["fixed_balanced"] if side == "front" else ["off","legacy","fixed_balanced","fixed_low","no_wall"]
            for mode in modes:
                light.visible = mode != "off"
                shell.visible = mode != "no_wall"
                if mode in ["off","legacy","no_wall"]:
                    light.shadow_enabled = mode == "no_wall"
                else:
                    var typed: Array[OmniLight3D] = [light]
                    Policy.apply_quality(environment,typed,mode == "fixed_low")
                for frame in 3:
                    await RenderingServer.frame_post_draw
                var image := get_viewport().get_texture().get_image()
                var id: String = row.id+"_"+side+"_"+mode
                assert(image.save_png(output.path_join(id+".png")) == OK)
                results.append({"id":id,"light":row,"side":side,"mode":mode,"width":image.get_width(),"height":image.get_height(),"position":str(camera.position)})
                print("[UPPER-WALL] ",id)
        shell.visible = true
        light.queue_free()
        await get_tree().process_frame
    var f := FileAccess.open(output.path_join("captures.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify({"engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"method":RenderingServer.get_current_rendering_method(),"wall_aabb":str(bounds),"scope":"real published UpperNorth mesh, exact authored two upper lights, isolated direct illumination with explicitly diagnostic neutral witness card behind real wall; not integrated scene","shots":results},"  ")+"\n")
    f.close()
    get_tree().quit()
func _find(node: Node, name: String) -> StandardMaterial3D:
    if node is MeshInstance3D:
        for i in node.mesh.get_surface_count():
            var m: StandardMaterial3D = node.mesh.surface_get_material(i)
            if m != null and m.resource_name == name:
                return m
    for child in node.get_children():
        var result := _find(child,name)
        if result != null:
            return result
    return null
