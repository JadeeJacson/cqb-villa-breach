extends SceneTree
## No physics or actor state: inspect only the four rendered cosmetic facial
## surfaces in the actual imported module.
const PART := "res://assets/characters/v2/parts/08_Equipment_BoneBound.gltf"
var checks := 0
var failed := 0

func _initialize() -> void:
    run.call_deferred()

func ck(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("FACE_FINISH_FAIL ", label)

func run() -> void:
    var module := (load(PART) as PackedScene).instantiate()
    root.add_child(module)
    var materials := {}
    var uv_bounds := {}
    for node in module.find_children("*", "MeshInstance3D", true, false):
        var mesh: Mesh = node.mesh
        for s in mesh.get_surface_count():
            var m := node.get_active_material(s) as StandardMaterial3D
            if m == null or m.resource_name not in ["Eyebrow", "Eye_Iris", "Eye_Sclera", "Eye_Pupil"]:
                continue
            var key := m.resource_name
            materials[key] = m
            var uv: PackedVector2Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV]
            var lo := Vector2(INF,INF)
            var hi := Vector2(-INF,-INF)
            for v in uv:
                lo = lo.min(v); hi = hi.max(v)
            uv_bounds[key] = hi - lo
    ck(materials.size() == 4, "real imported brow, iris, sclera and pupil")
    if materials.size() != 4:
        module.free(); finish(); return
    for row in [["Eyebrow",Vector2(512,64)],["Eye_Iris",Vector2(512,512)],["Eye_Sclera",Vector2(256,256)]]:
        var m: StandardMaterial3D = materials[row[0]]
        ck(m.albedo_texture != null, row[0] + ": real fine detail bound")
        ck(m.albedo_texture != null and m.albedo_texture.get_size() == row[1], row[0] + ": purpose-sized map")
        ck(uv_bounds[row[0]].x > .65 and uv_bounds[row[0]].y > .65, row[0] + ": meaningful two-axis UV footprint")
        ck(m.metallic == 0.0, row[0] + ": remains dielectric")
        if m.albedo_texture != null:
            ck(m.albedo_texture.get_image().has_mipmaps(), row[0] + ": mip chain present")
    var brow: StandardMaterial3D = materials.Eyebrow
    var iris: StandardMaterial3D = materials.Eye_Iris
    var white: StandardMaterial3D = materials.Eye_Sclera
    var pupil: StandardMaterial3D = materials.Eye_Pupil
    ck(brow.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "cutout fibres, no sorted blend layer")
    ck(absf(brow.alpha_scissor_threshold - .32) < .01, "reviewed threshold")
    ck(brow.roughness > .75 and iris.roughness < .35 and white.roughness < .35, "matte hair and satin eyes")
    ck(pupil.albedo_texture == null and pupil.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "authored separate pupil remains opaque")
    if brow.albedo_texture != null:
        var tex := brow.albedo_texture.get_image()
        if tex.is_compressed(): tex.decompress()
        tex.convert(Image.FORMAT_RGBA8)
        var data := tex.get_data()
        for mip: int in [0, 2, 4]:
            var pixels := maxi(1, tex.get_width() >> mip) * maxi(1, tex.get_height() >> mip)
            var offset := tex.get_mipmap_offset(mip)
            var covered := 0
            for i in pixels:
                if data[offset + 4*i + 3]/255.0 >= brow.alpha_scissor_threshold: covered += 1
            var ratio := float(covered) / float(pixels)
            ck(ratio > .17 and ratio < .87, "hair is neither missing nor a solid bar at mip " + str(mip))
    module.free()
    finish()

func finish() -> void:
    print("[NEUTRAL-FACE-FINISH] checks=%d failed=%d" % [checks,failed])
    quit(int(failed>0))
