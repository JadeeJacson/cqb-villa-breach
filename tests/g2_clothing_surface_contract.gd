extends SceneTree

func _initialize() -> void:
    var assertions := 0
    for side in ["left", "right"]:
        for v in ["fine", "visible"]:
            var a = load("res://assets/" + side + "_original.gltf").instantiate()
            var b = load("res://assets/" + side + "_" + v + ".gltf").instantiate()
            var sa = a.find_children("*", "Skeleton3D", true, false)[0]
            var sb = b.find_children("*", "Skeleton3D", true, false)[0]
            assert(sa.get_bone_count() == 164 and sb.get_bone_count() == 164)
            assertions += 1
            for i in range(164):
                assert(sa.get_bone_name(i) == sb.get_bone_name(i))
                assert(sa.get_bone_parent(i) == sb.get_bone_parent(i))
                assert(sa.get_bone_rest(i).is_equal_approx(sb.get_bone_rest(i)))
                assertions += 3
            var ma = a.find_children("*", "MeshInstance3D", true, false)[0].mesh
            var mb = b.find_children("*", "MeshInstance3D", true, false)[0].mesh
            assert(ma.get_surface_count() == mb.get_surface_count())
            assertions += 1
            for i in range(ma.get_surface_count()):
                assert(ma.surface_get_arrays(i) == mb.surface_get_arrays(i))
                var old_mat = ma.surface_get_material(i)
                var new_mat = mb.surface_get_material(i)
                assert(old_mat.albedo_color == new_mat.albedo_color)
                assert(old_mat.metallic == new_mat.metallic and old_mat.roughness == new_mat.roughness)
                assert(not old_mat.normal_enabled and new_mat.normal_enabled)
                assert(is_equal_approx(new_mat.normal_scale, 0.36 if v == "fine" else 0.72))
                var old_img = old_mat.albedo_texture.get_image()
                var new_img = new_mat.albedo_texture.get_image()
                assert(old_img.get_size() == new_img.get_size())
                assert(old_img.get_data() != new_img.get_data())
                assert(new_mat.normal_texture.get_image().get_size() == Vector2i(512, 512))
                assertions += 8
            a.free()
            b.free()
            print("PASS ",side," ",v)
    print("G2_PASS ",assertions)
    quit(0)
