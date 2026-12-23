extends Node
## Inspect actual production glTFs, not replicas. The floor and legs are controls.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const SLAB := "VL_HonedSlab"
var checks := 0
var failed := 0

func ck(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("STONE_FAIL ", message)

func _ready() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    ck(assets.ok, "production imports and fingerprints")
    if not assets.ok:
        finish(); return
    var registry := Builder._materials(assets.scenes, spec.material_bindings)
    ck(registry.ok, "production material registry")
    if not registry.ok:
        finish(); return
    var stone: StandardMaterial3D = registry.shared.VL_Stone
    var slab := registry.shared.get(SLAB) as StandardMaterial3D
    ck(slab != null and slab != stone, "dedicated shared slab, separate from floor")
    var placed := 0
    for row in spec.instances:
        if row.asset in ["coffee_table", "side_table", "sideboard"]:
            placed += 1
    ck(placed == 6, "three furnishings account for six actual placements")
    for key in ["coffee_table", "side_table", "sideboard", "surfaces", "staircase", "garden"]:
        var prop := assets.scenes[key].instantiate() as Node3D
        var before := Builder.geometry_statistics(prop)
        var counts := {}
        Builder._apply_materials(prop, registry.shared, counts)
        ck(before == Builder.geometry_statistics(prop), key + ": unchanged mesh/surface/triangle counts")
        var targets := 0
        var correct := true
        var other_ok := true
        var furniture: bool = key in ["coffee_table", "side_table", "sideboard"]
        for part in prop.find_children("*", "MeshInstance3D", true, false):
            var mesh_part := part as MeshInstance3D
            for s in mesh_part.mesh.get_surface_count():
                var original := mesh_part.mesh.surface_get_material(s)
                var current := mesh_part.get_active_material(s)
                if original.resource_name == "VL_Stone":
                    targets += 1
                    var expected: Material = slab if furniture else stone
                    correct = correct and expected != null and current == expected
                else:
                    var expected_name := original.resource_name
                    if mesh_part.name in Builder.LEAF_SURFACES and original.resource_name in ["VL_Leaf", "VL_LeafLight"]:
                        expected_name = "VL_Veined" + original.resource_name.trim_prefix("VL_")
                    if Builder.is_clothbound_book(mesh_part.name, original.resource_name):
                        expected_name = "VL_ClothboundEditions"
                    other_ok = other_ok and current == registry.shared.get(expected_name)
        ck(targets == 1 if furniture else targets > 0, key + ": intended real stone surfaces exist")
        ck(correct, key + ": stone gets exactly the intended shared resource")
        ck(other_ok, key + ": all other material bindings match their scoped finish")
        prop.free()
    if slab != null:
        ck(slab.albedo_texture != null and slab.albedo_texture != stone.albedo_texture, "no floor grout in color")
        ck(slab.roughness_texture != null and slab.roughness_texture != stone.roughness_texture, "no grid-shaped roughness")
        ck(slab.metallic == 0.0 and slab.metallic_texture == null, "dielectric stone")
        ck(not slab.ao_enabled and not slab.normal_enabled, "honed face has no recessed grout or fake holes")
        ck(slab.albedo_texture.get_size() == Vector2(1024,1024), "metre-scale albedo")
        ck(slab.roughness_texture.get_size() == Vector2(512,512), "smaller independent finish map")
        ck(slab.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED, "scalar red channel")
        ck(slab.albedo_texture.get_image().has_mipmaps() and slab.roughness_texture.get_image().has_mipmaps(), "mips on both maps")
    finish()

func finish() -> void:
    print("[VILLA-STONE-FINISH] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(int(failed > 0))
