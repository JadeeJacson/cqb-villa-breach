extends Node
## Real imported meshes and effective materials, not a screenshot or new fixture mesh.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const FINISH := "VL_ShorelineGlaze"
var checks := 0
var failed := 0

func ck(value: bool, what: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("GLAZE_FAIL ", what)

func _ready() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    ck(assets.ok, "production manifests and asset fingerprints pass")
    if not assets.ok:
        finish(); return
    var registry := Builder._materials(assets.scenes, spec.material_bindings)
    ck(registry.ok, "living room material registry loads")
    if not registry.ok:
        finish(); return
    var finish_mat := registry.shared.get(FINISH) as StandardMaterial3D
    ck(finish_mat != null, "dedicated reusable plate glaze exists")
    var scoped := 0
    var other_ceramics := 0
    for key in ["dining_props", "sideboard", "side_table", "bookcase", "coffee_props"]:
        var prop: Node3D = assets.scenes[key].instantiate()
        var geo := Builder.geometry_statistics(prop)
        var counts := {}
        Builder._apply_materials(prop, registry.shared, counts)
        ck(Builder.geometry_statistics(prop) == geo, key + ": no geometry added or replaced")
        var chosen := 0
        for mesh in prop.find_children("*", "MeshInstance3D", true, false):
            for i in mesh.mesh.get_surface_count():
                var stock: Material = mesh.mesh.surface_get_material(i)
                var mat: Material = mesh.get_active_material(i)
                if key == "dining_props" and mesh.name == &"dining_props__VL_Ceramic":
                    ck(stock.resource_name == "VL_Ceramic", "real original cream ceramic surface")
                    ck(finish_mat != null and mat == finish_mat, "production plate binds the shared glaze")
                    var arrays: Array = mesh.mesh.surface_get_arrays(i)
                    geometry_uvs(arrays)
                elif stock.resource_name == "VL_Ceramic":
                    other_ceramics += 1
                    ck(mat.resource_name == "VL_Ceramic" and mat != finish_mat,
                        key + ": cups/vases keep their original ceramic")
                if finish_mat != null and mat == finish_mat:
                    chosen += 1
        ck(chosen == (1 if key == "dining_props" else 0), key + ": strict plate-only scope")
        scoped += chosen
        prop.free()
    ck(scoped == 1 and other_ceramics >= 3, "only the six-plate mesh changed")
    if finish_mat != null:
        material_checks(finish_mat)
    finish()

func geometry_uvs(arrays: Array) -> void:
    var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var places := {}
    var fitted := pos.size() == uv.size()
    var height_error := 0.0
    for i in pos.size():
        var col := roundi(pos[i].x/.93)
        var row := roundi(pos[i].z/.84)
        places[Vector2i(col, row)] = true
        height_error = maxf(height_error, absf(uv[i].y - (1.0 - pos[i].y)))
    ck(places.size() == 6, "six original place settings use one surface")
    ck(fitted and height_error < .001, "actual baked UV follows original plate height")
    ck(pos.size() > 900, "source lathed geometry is present")

func readable(tex: Texture2D) -> Image:
    var img := tex.get_image()
    if img.is_compressed():
        img.decompress()
    return img

func material_checks(m: StandardMaterial3D) -> void:
    ck(m.albedo_texture != null and m.roughness_texture != null, "both original artwork maps loaded")
    ck(m.metallic == 0 and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
        "opaque non-metallic stoneware, no extra pass")
    ck(m.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED,
        "linear roughness is read from the correct grayscale channel")
    ck(m.uv1_scale.is_equal_approx(Vector3(1,31.25,1)) and m.uv1_offset.is_equal_approx(Vector3(0,-30.3,0)),
        "scale and offset map the existing narrow height UV into the padded artwork")
    if m.albedo_texture == null or m.roughness_texture == null:
        return
    var color := readable(m.albedo_texture)
    var rough := readable(m.roughness_texture)
    ck(color.get_size() == Vector2i(512,256) and rough.get_size() == color.get_size(),
        "matched modest image budgets")
    ck(color.has_mipmaps() and rough.has_mipmaps(), "both actual imported maps have mips")
    for u in [0.04, .29, .56, .83]:
        var px := floori(u * 512)
        # Sample physical profile heights (mm), after the material UV transform.
        var rim := floori((.95 - 24.0/32.0)*256)
        var line := floori((.95 - 18.0/32.0)*256)
        var base := floori((.95 - 12.0/32.0)*256)
        var a := color.get_pixel(px, rim)
        var b := color.get_pixel(px, base)
        var c := color.get_pixel(px, line)
        ck(a.g > a.r * 1.25 and b.r > b.b * 1.08 and a.get_luminance() < .62*b.get_luminance(),
            "broad blue-green outer rim, warm inner bed at u=%s" % u)
        ck(c.g > c.r * 1.10 and c.get_luminance() < .83*b.get_luminance(),
            "independent narrow companion ring at u=%s" % u)
        ck(rough.get_pixel(px, rim).r < rough.get_pixel(px, base).r - .05,
            "glaze catches a tighter highlight than the ground at u=%s" % u)

func finish() -> void:
    print("[VILLA-DINING-GLAZE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(int(failed > 0))
