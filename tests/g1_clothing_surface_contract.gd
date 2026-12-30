extends SceneTree

func _initialize() -> void:
    for side in ["left", "right"]:
        var old_scene = load("res://assets/" + side + "_original.gltf").instantiate()
        var new_scene = load("res://assets/" + side + "_candidate.gltf").instantiate()
        var old_skel = old_scene.find_children("*", "Skeleton3D", true, false)[0]
        var new_skel = new_scene.find_children("*", "Skeleton3D", true, false)[0]
        assert(old_skel.get_bone_count() == 164 and new_skel.get_bone_count() == 164)
        for i in range(164):
            assert(old_skel.get_bone_name(i) == new_skel.get_bone_name(i))
            assert(old_skel.get_bone_parent(i) == new_skel.get_bone_parent(i))
            assert(old_skel.get_bone_rest(i).is_equal_approx(new_skel.get_bone_rest(i)))
        var a = old_scene.find_children("*", "MeshInstance3D", true, false)[0]
        var b = new_scene.find_children("*", "MeshInstance3D", true, false)[0]
        assert(a.mesh.get_surface_count() == b.mesh.get_surface_count())
        for i in range(a.mesh.get_surface_count()):
            assert(a.mesh.surface_get_arrays(i) == b.mesh.surface_get_arrays(i))
            var old_mat = a.mesh.surface_get_material(i)
            var new_mat = b.mesh.surface_get_material(i)
            assert(old_mat.albedo_color == new_mat.albedo_color)
            assert(old_mat.albedo_texture.get_image().get_data() == new_mat.albedo_texture.get_image().get_data())
            assert(old_mat.metallic == new_mat.metallic and old_mat.roughness == new_mat.roughness)
            assert(not old_mat.normal_enabled and new_mat.normal_enabled)
            assert(is_equal_approx(new_mat.normal_scale, 0.35))
        print("PASS ", side, ": 164 bones, equivalent mesh arrays and original texture; normal candidate present")
        old_scene.free()
        new_scene.free()
    print("G1_PASS")
    quit(0)
