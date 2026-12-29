extends SceneTree
const Studio := preload("res://scripts/lab/reflection_calibration/studio.gd")
const Scene := preload("res://scenes/labs/reflection_calibration.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("REFLECTION_CALIBRATION_FAIL ",message)

func signature(studio: Node3D) -> Array:
    var rows := []
    for node in studio.get_node("StudioGeometry").find_children("*","MeshInstance3D",true,false):
        rows.append([node.get_path(),node.mesh,node.material_override,node.transform])
    return rows

func run() -> void:
    var studio := Scene.instantiate()
    root.add_child(studio)
    check(studio.active_profile=="linear","headless default")
    check(not studio.supported_renderer,"no fabricated GPU capability")
    check(not studio.select_profile("probe").supported and not studio.probe.visible,"unsupported fallback")
    check(not studio.select_profile("agx").supported and not studio.probe.visible,"unsupported tone fallback")
    check(not Studio.profile_config("invalid",true).supported,"unknown profile fallback")
    check(studio.find_children("*","CollisionObject3D",true,false).is_empty(),"visual studio only")
    check(studio.find_children("*","ReflectionProbe",true,false).size()==1,"one bounded probe")
    check(studio.probe.update_mode==ReflectionProbe.UPDATE_ONCE and not studio.probe.enable_shadows and studio.probe.ambient_mode==ReflectionProbe.AMBIENT_DISABLED,"static reflection only")
    check(studio.find_children("*","Light3D",true,false).size()==1,"same one light")
    check(studio.find_children("*","Camera3D",true,false).size()==1,"same fixed camera")
    var samples := studio.get_node("StudioGeometry/Samples")
    check(samples.get_child_count()==6,"two materials three roughness arms")
    var shared: Mesh=samples.get_child(0).mesh
    for row in 2:
        var first: StandardMaterial3D=samples.get_node("Sample_%d_0"%row).material_override
        for col in Studio.ROUGHNESSES.size():
            var node: MeshInstance3D=samples.get_node("Sample_%d_%d"%[row,col])
            var mat: StandardMaterial3D=node.material_override
            check(node.mesh==shared,"shared sphere")
            check(is_equal_approx(mat.roughness,Studio.ROUGHNESSES[col]) and mat.roughness_texture==null,"controlled uniform roughness")
            check(mat.albedo_texture!=null and mat.albedo_texture==first.albedo_texture and mat.normal_texture!=null and mat.normal_texture==first.normal_texture,"same actual row textures")
            check(is_equal_approx(mat.metallic,float(row)) and mat.ao_texture==first.ao_texture,"same metallic/AO")
    var original := signature(studio)
    var light := studio.get_node("FixedLight")
    var camera := studio.get_node("FixedCamera")
    var light_signature := [light.transform,light.light_energy,light.shadow_enabled]
    var camera_signature := [camera.transform,camera.projection,camera.size]
    # Explicitly simulate the Forward+ config path only. The renderer remains dummy.
    studio.supported_renderer=true
    for p in Studio.PROFILES:
        var config: Dictionary=studio.select_profile(p)
        check(config.supported and config.active==p,"supported profile selection")
        check(studio.probe.visible==(p!="linear"),"only probe toggled")
        check(studio.environment.tonemap_mode==(Environment.TONE_MAPPER_AGX if p=="agx" else Environment.TONE_MAPPER_LINEAR),"only tone mode toggled")
        check(not studio.environment.ssr_enabled and not studio.environment.ssao_enabled and not studio.environment.ssil_enabled and not studio.environment.sdfgi_enabled and not studio.environment.volumetric_fog_enabled and not studio.environment.glow_enabled,"no hidden expensive effects")
        check(signature(studio)==original,"same geometry and material resource identity")
        check([light.transform,light.light_energy,light.shadow_enabled]==light_signature and [camera.transform,camera.projection,camera.size]==camera_signature,"same light and camera")
        check(is_equal_approx(studio.environment.ambient_light_energy,.48) and is_equal_approx(studio.environment.tonemap_exposure,1.0),"same ambient and exposure")
    check(studio.select_profile("linear").supported and not studio.probe.visible,"rollback to neutral")
    studio.free()
    print("REFLECTION_CALIBRATION_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
