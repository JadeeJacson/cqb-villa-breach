extends SceneTree
const A = preload("res://scripts/fps/ar/fps_ar_materials.gd")
const B = preload("res://scripts/fps/arms/fps_arm_materials.gd")
const ARMS = preload("res://assets/fps/ak/hands_v4/arms_ads.gltf")
const KEYS := ["fabric_detail", "fabric_normal", "leather_detail", "leather_normal"]
func fingerprint_meshes(group: Node) -> Dictionary:
    var out := {}
    for c in group.find_children("*","MeshInstance3D",true,false):
        var mesh: ArrayMesh = c.mesh
        var surfaces := []
        for i in range(mesh.get_surface_count()):surfaces.append(mesh.surface_get_arrays(i))
        out[c.name] = {"surfaces":surfaces,"skin_count":c.skin.get_bind_count(),"mesh_id":mesh.get_instance_id()}
    return out
func fingerprint_animation(group: Node) -> Dictionary:
    var out := {}
    for player in group.find_children("*","AnimationPlayer",true,false):
        for label in player.get_animation_list():
            var anim: Animation = player.get_animation(label)
            out[label] = {"id":anim.get_instance_id(),"tracks":anim.get_track_count(),"length":anim.length}
    return out
func _initialize() -> void:
    var expect_shared := OS.get_environment("EXPECT_SHARED") == "1"
    var ids := {}
    var material_ids := {}
    var image_count := 0
    var groups := []
    for i in range(2):
        var group := ARMS.instantiate()
        var skeletons := group.find_children("*","Skeleton3D",true,false)
        assert(skeletons.size() == 1 and skeletons[0].get_bone_count() == 164)
        var before := fingerprint_meshes(group)
        assert(before.size() == 2)
        var animations := fingerprint_animation(group)
        if i == 0:A.apply(group)
        else:B.apply(group)
        assert(before == fingerprint_meshes(group))
        assert(animations == fingerprint_animation(group))
        for mesh in group.find_children("*","MeshInstance3D",true,false):
            assert(mesh.name in ["FPS_Gloves","FPS_Sleeves"])
            var mat := mesh.material_override as ShaderMaterial
            assert(mat != null)
            assert(mat.get_shader_parameter("clothing") == (mesh.name == "FPS_Sleeves"))
            material_ids[mat.get_instance_id()] = true
            for key in KEYS:
                var image := mat.get_shader_parameter(key) as ImageTexture
                assert(image != null and image.get_width() == 1024 and image.get_height() == 1024)
                ids[image.get_instance_id()] = true
                image_count += 1
        groups.append(group)
    assert(material_ids.size() == 4)
    assert(ids.size() == (4 if expect_shared else 8))
    for group in groups:group.free()
    print("G5_PASS ",JSON.stringify({"shared":expect_shared,"actual_arm_groups":2,"actual_meshes":4,"joint_count":164,"texture_bindings":image_count,"material_identities":material_ids.size(),"texture_identities":ids.size(),"mesh_and_animation_resource_metadata_unchanged":true}))
    quit(0)
