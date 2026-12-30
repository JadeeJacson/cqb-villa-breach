extends SceneTree
var failures := 0
var checks := 0
const BASE := "res://artifacts/character_dressed_lab/"
func check(value: bool, description: String) -> void:
    checks += 1
    if not value:
        failures += 1
        printerr("FAIL " + description)
func _initialize() -> void:
    call_deferred("run")
func inspect(filename: String, expected_meshes: int, expected_triangles: int, variant: bool) -> void:
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var err := doc.append_from_file(BASE + filename, state)
    check(err == OK, "import " + filename)
    if err != OK: return
    var model := doc.generate_scene(state) as Node3D
    check(model != null, "actual scene")
    if model == null: return
    root.add_child(model)
    var meshes := model.find_children("*", "MeshInstance3D", true, false)
    check(meshes.size() == expected_meshes, "mesh count")
    var rigs := model.find_children("*", "Skeleton3D", true, false)
    check(rigs.size() == 1 and (rigs[0] as Skeleton3D).get_bone_count() == 53, "rig retained")
    var total := 0
    var skin_count := 0
    for node in meshes:
        var instance := node as MeshInstance3D
        for surface in instance.mesh.get_surface_count():
            var arrays := instance.mesh.surface_get_arrays(surface)
            total += arrays[Mesh.ARRAY_INDEX].size() / 3
            var material := instance.mesh.surface_get_material(surface) as StandardMaterial3D
            if material == null or not material.resource_name.contains("Human.body"): continue
            skin_count += 1
            check(material.albedo_texture != null, "original albedo")
            check(material.normal_enabled == variant, "skin normal presence")
            if variant:
                check(material.normal_texture != null and material.normal_texture.get_size() == Vector2(512, 512), "actual normal map")
                check(material.roughness_texture != null and material.roughness_texture.get_size() == Vector2(512, 512), "actual roughness map")
                check(material.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN, "glTF roughness channel")
            else:
                check(is_equal_approx(material.roughness, 0.5), "original roughness")
    check(skin_count == 1, "one skin material")
    check(total == expected_triangles, "geometry unchanged")
    var players := model.find_children("*", "AnimationPlayer", true, false)
    check(players.size() == 1, "animation retained")
    if players.size() == 1:
        var player := players[0] as AnimationPlayer
        var clips := Array(player.get_animation_list())
        clips.sort()
        check(clips == (["Idle","Walk","Walk_Formal"] if expected_meshes == 9 else ["OpenHandsIdle","OpenHandsLift"]), "clip set")
    model.free()
func run() -> void:
    inspect("human-motion-conservative.glb", 9, 47214, false)
    inspect("human-motion-skin-fine.glb", 9, 47214, true)
    inspect("human-arms-motion.glb", 2, 10620, false)
    inspect("human-arms-skin-fine.glb", 2, 10620, true)
    var studio = load("res://scenes/labs/skin_surface_studio.tscn").instantiate()
    root.add_child(studio)
    check(studio.model != null, "studio actual source")
    if studio.model != null:
        check(studio.choose_art("body", true), "fine art loaded")
        check(studio.candidate_enabled and absf(studio.player.current_animation_position - 0.875) < 0.01, "fixed body phase")
        check(studio.choose_art("arms", true), "fine arms")
        check(studio.kind == "arms" and absf(studio.player.current_animation_position - 1.0) < 0.01, "fixed arms phase")
        studio.set_lighting(true)
        check(studio.grazing, "grazing mode")
        check(studio.choose_art("arms", false), "restore source")
        check(not studio.candidate_enabled, "source flag")
        check(studio.find_children("*", "Skeleton3D", true, false).size() == 1, "one visible skeleton")
        check(not studio.choose_art("unknown", true), "invalid selection")
    studio.free()
    await process_frame
    print("SKIN_SURFACE_IMPORT_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures == 0 else 1)
