extends SceneTree
var checks := 0
var failures := 0
func check(result: bool, name: String) -> void:
    checks += 1
    if not result:
        failures += 1
        printerr("FAIL: " + name)
func _initialize() -> void:
    call_deferred("run")
func art_material(model: Node3D, token: String) -> StandardMaterial3D:
    for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for surface in node.mesh.get_surface_count():
            var material := node.mesh.surface_get_material(surface) as StandardMaterial3D
            if material != null and material.resource_name.contains(token):
                return material
    return null
func run() -> void:
    var studio = load("res://scenes/labs/skin_surface_studio.tscn").instantiate()
    root.add_child(studio)
    check(studio.choose_art("portrait", false), "original portrait")
    var eye := art_material(studio.model, "Human.low-poly")
    var hair := art_material(studio.model, "Human.short01")
    check(eye != null and is_equal_approx(eye.roughness, 0.7), "original eye")
    check(hair != null and is_equal_approx(hair.roughness, 0.7), "original hair")
    var eye_alpha := eye.transparency if eye != null else -1
    var eye_texture_size := eye.albedo_texture.get_size() if eye != null and eye.albedo_texture != null else Vector2.ZERO
    check(studio.choose_art("portrait", true), "candidate portrait")
    eye = art_material(studio.model, "Human.low-poly")
    hair = art_material(studio.model, "Human.short01")
    check(eye != null and is_equal_approx(eye.roughness, 0.24), "changed eye roughness")
    check(eye != null and eye.albedo_texture != null and eye.albedo_texture.get_size() == eye_texture_size and eye.transparency == eye_alpha, "source eye texture and blend")
    check(hair != null and is_equal_approx(hair.roughness, 0.7), "hair unaffected")
    check(studio.player != null and not studio.player.is_playing(), "fixed rest pose")
    var rigs: Array[Node] = studio.find_children("*","Skeleton3D",true,false)
    check(rigs.size() == 1 and (rigs[0] as Skeleton3D).get_bone_count() == 53, "single original rig")
    check(studio.choose_art("portrait", false), "restored original")
    eye = art_material(studio.model, "Human.low-poly")
    check(eye != null and is_equal_approx(eye.roughness, 0.7), "original recovered")
    studio.free()
    await process_frame
    print("FACIAL_MATERIAL_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures == 0 else 1)
