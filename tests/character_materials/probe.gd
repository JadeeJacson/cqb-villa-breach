extends Node
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
var checks := 0
var failures := 0
func check(label: String, result: bool) -> void:
    checks += 1
    failures += 0 if result else 1
    print("%s %s" % ["PASS" if result else "FAIL", label])
func _ready() -> void:
    call_deferred("probe")
func material_on(rig: Node3D, bone: String, index: int = 0) -> StandardMaterial3D:
    var meshes: Array[Node] = rig.joint(bone).find_children("*", "MeshInstance3D", false, false)
    return meshes[index].material_override as StandardMaterial3D
func fabric(label: String, mat: StandardMaterial3D) -> void:
    check(label + " nonmetal", is_zero_approx(mat.metallic))
    check(label + " low specular", mat.metallic_specular <= 0.22)
    check(label + " rough fabric", mat.roughness >= 0.9)
    check(label + " micro-normal", mat.normal_enabled and mat.normal_texture != null)
    check(label + " roughness weave", mat.roughness_texture != null)
    check(label + " no clearcoat", not mat.clearcoat_enabled)
    if mat.normal_texture != null:
        check(label + " mipmaps", mat.normal_texture.get_image().has_mipmaps())
func probe() -> void:
    for kind in ["enemy", "buddy", "hostage"]:
        var actor: Node3D = load("res://scripts/ai/%s.gd" % kind).new()
        add_child(actor)
        actor.set_physics_process(false)
        actor.set_process(false)
        var rig := actor.get_node("Rig") as Node3D
        var cloth := material_on(rig, "UpperArm_L")
        fabric(kind + " uniform", cloth)
        var head := material_on(rig, "Head")
        var arm_skin := material_on(rig, "LowerArm_L")
        check(kind + " head uses skin", head == arm_skin)
        if kind != "hostage":
            var vest := material_on(rig, "Chest", 1)
            fabric(kind + " carrier", vest)
            check(kind + " carrier separate from shirt", vest != cloth)
            var helmet := material_on(rig, "Head", 1)
            check(kind + " helmet is rigid, not fabric", not helmet.normal_enabled and helmet != cloth)
            var boots := material_on(rig, "Foot_L")
            check(kind + " boot distinct", boots != cloth and boots.roughness >= 0.8)
        else:
            var pants := material_on(rig, "Thigh_L")
            fabric("hostage trousers", pants)
            check("hostage trousers retain distinct color", pants.albedo_color != cloth.albedo_color)
        actor.queue_free()
        await get_tree().process_frame
    var old := Effects.mat(Color(0.12, 0.12, 0.15), Color.BLACK, 0.5, 0.5)
    check("shared world/weapon factory unchanged", is_equal_approx(old.metallic, 0.5) and is_equal_approx(old.metallic_specular, 0.5))
    var shared_a := CharacterMaterials.fabric(Color(0.2, 0.3, 0.4))
    var shared_b := CharacterMaterials.fabric(Color(0.2, 0.3, 0.4))
    check("same profile shares immutable material", shared_a == shared_b)
    var cordura := CharacterMaterials.fabric(Color(0.2, 0.3, 0.4), true)
    check("carrier has separate weave", cordura.normal_texture != shared_a.normal_texture)
    check("texture seam tiles", shared_a.normal_texture.get_width() == 512)
    var unknown := StandardMaterial3D.new()
    unknown.resource_name = "Unknown_Clothing"
    var fake := MeshInstance3D.new()
    var am := ArrayMesh.new()
    am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
    am.surface_set_material(0, unknown)
    fake.mesh = am
    var samples: Array[MeshInstance3D] = [fake]
    check("unknown imported material rejected by allowlist", CharacterMaterials.apply_study_meshes(samples) == 0 and fake.get_active_material(0) == unknown)
    fake.free()
    var study := Actor.new()
    add_child(study)
    check("V2 loads", study.load_failure.is_empty())
    var cloth_surfaces := 0
    var metal_surfaces := 0
    for mesh: MeshInstance3D in study.meshes:
        for surface in mesh.mesh.get_surface_count():
            var mat := mesh.get_active_material(surface) as StandardMaterial3D
            if mat == null: continue
            var label := mat.resource_name
            if label in ["Uniform_Slate", "Pants_Charcoal", "Carrier_Charcoal"]:
                fabric("V2 " + label, mat)
                check(label + " retains albedo texture", mat.albedo_texture != null)
                var original := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
                check(label + " does not mutate source", original != mat and original.normal_texture == null)
                cloth_surfaces += 1
            elif label == "Dark_Metal":
                check("V2 metal preserved", mat.metallic > 0.7 and mat.roughness < 0.5 and mat.normal_texture == null)
                metal_surfaces += 1
    check("V2 clothing exercised", cloth_surfaces >= 5)
    check("V2 metallic hardware exercised", metal_surfaces > 0)
    study.queue_free()
    await get_tree().process_frame
    print("CHARACTER_MATERIALS_DONE checks=%d failures=%d" % [checks, failures])
    get_tree().quit(0 if failures == 0 else 1)
