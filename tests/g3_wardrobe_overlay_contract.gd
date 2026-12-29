extends SceneTree

const CLOTHING = [
    "00_Skin_HeadNeck.gltf", "01_Articulated_Gloves.gltf",
    "02_Combat_Shirt_Left.gltf", "02_Combat_Shirt_Right.gltf",
    "03_Combat_Trousers.gltf", "04_Cuffs.gltf", "11_Garment_Edge_Details.gltf"
]

func _initialize() -> void:
    var checks := 0
    var groups := []
    for variant in ["old", "new"]:
        var root := Node3D.new()
        var reference: Skeleton3D
        for name in CLOTHING:
            var packed := load("res://assets/" + variant + "/" + name) as PackedScene
            assert(packed != null)
            var obj := packed.instantiate()
            root.add_child(obj)
            var skeletons := obj.find_children("*", "Skeleton3D", true, false)
            assert(skeletons.size() == 1)
            var skel: Skeleton3D = skeletons[0]
            assert(skel.get_bone_count() == 164)
            checks += 3
            if reference == null:
                reference = skel
            for i in range(164):
                assert(skel.get_bone_name(i) == reference.get_bone_name(i))
                assert(skel.get_bone_parent(i) == reference.get_bone_parent(i))
                assert(skel.get_bone_rest(i).is_equal_approx(reference.get_bone_rest(i)))
                checks += 3
        groups.append(root)
    for i in range(CLOTHING.size()):
        var a: MeshInstance3D = groups[0].get_child(i).find_children("*", "MeshInstance3D", true, false)[0]
        var b: MeshInstance3D = groups[1].get_child(i).find_children("*", "MeshInstance3D", true, false)[0]
        assert(a.mesh.get_surface_count() == b.mesh.get_surface_count())
        checks += 1
        for s in range(a.mesh.get_surface_count()):
            assert(a.mesh.surface_get_arrays(s) == b.mesh.surface_get_arrays(s))
            var m0: StandardMaterial3D = a.mesh.surface_get_material(s)
            var m1: StandardMaterial3D = b.mesh.surface_get_material(s)
            assert(m0.albedo_color == m1.albedo_color)
            assert(m0.roughness == m1.roughness and m0.metallic == m1.metallic)
            checks += 3
            if CLOTHING[i].begins_with("02_"):
                assert(m1.normal_enabled and not m0.normal_enabled)
                checks += 1
            else:
                assert(m0.normal_enabled == m1.normal_enabled)
                checks += 1
    for root in groups: root.free()
    print("G3_PASS ", checks, " | 7 original clothing modules + 7 candidate modules; independent scene tree only")
    quit(0)
