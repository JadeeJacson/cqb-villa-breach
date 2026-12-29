extends SceneTree

const A = preload("res://scripts/fps/ar/fps_ar_materials.gd")
const B = preload("res://scripts/fps/arms/fps_arm_materials.gd")
const KEYS := ["fabric_detail", "fabric_normal", "leather_detail", "leather_normal"]

func model() -> Node3D:
    var group := Node3D.new()
    for label in ["FPS_Gloves", "FPS_Sleeves"]:
        var mesh := MeshInstance3D.new()
        mesh.name = label
        mesh.mesh = QuadMesh.new()
        group.add_child(mesh)
    return group

func _initialize() -> void:
    var expect_shared := OS.get_environment("EXPECT_SHARED") == "1"
    var groups := []
    var before := Time.get_ticks_usec()
    for i in range(4):
        var art := model()
        if i % 2 == 0: A.apply(art)
        else: B.apply(art)
        groups.append(art)
    var elapsed_us := Time.get_ticks_usec() - before
    var all_ids := {}
    var materials := {}
    var images := {}
    var expected := {}
    var total := 0
    var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ar/arm_materials/material_tiles.json"))
    for key in KEYS:
        var reference := Image.new()
        assert(reference.load_png_from_buffer(Marshalls.base64_to_raw(doc.textures_png_base64[key])) == OK)
        assert(reference.generate_mipmaps() == OK)
        expected[key] = reference.get_data()
    for i in range(groups.size()):
        for child in groups[i].get_children():
            var mat := child.material_override as ShaderMaterial
            assert(mat != null)
            assert(mat.get_shader_parameter("clothing") == (child.name == "FPS_Sleeves"))
            assert(mat.shader.resource_path == ("res://scripts/fps/ar/fps_ar_surface.gdshader" if i % 2 == 0 else "res://scripts/fps/arms/fps_arm_surface.gdshader"))
            materials[mat.get_instance_id()] = true
            for key in KEYS:
                var texture := mat.get_shader_parameter(key) as ImageTexture
                assert(texture != null)
                var image := texture.get_image()
                assert(image.get_size() == Vector2i(1024, 1024) and image.has_mipmaps())
                assert(image.get_data() == expected[key])
                all_ids[texture.get_instance_id()] = true
                images[texture.get_instance_id()] = image.get_data().size()
                total += 3
    assert(materials.size() == 8)
    assert(all_ids.size() == (4 if expect_shared else 8))
    var logical_bytes := 0
    for key in images: logical_bytes += images[key]
    for group in groups: group.free()
    print("G4_PASS ",JSON.stringify({"shared":expect_shared,"texture_identities":all_ids.size(),"independent_materials":materials.size(),"logical_decoded_mipmap_bytes":logical_bytes,"image_assertions":total,"cold_four_group_apply_us":elapsed_us}))
    quit(0)
