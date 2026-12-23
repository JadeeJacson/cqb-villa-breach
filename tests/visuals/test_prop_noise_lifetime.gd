extends SceneTree
## Read actual intermediate arrays after real production materials are baked.
## Keep the material/texture cache as-is, but bound the transient noise tables
## even when repeatedly constructing different seeds or small-period noise.
const Tex = preload("res://scripts/props/props_tex.gd")
const Plant = preload("res://scripts/props/prop_plant.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")
const Furniture = preload("res://scripts/props/prop_furniture.gd")
const Mats = preload("res://scripts/props/props_mat.gd")
const BYTE_BUDGET := 2 * 1024 * 1024
const TABLE_BUDGET := 256
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _ok(v: bool, label: String) -> void:
    checks += 1
    if not v:
        failed += 1
        print("PROP_NOISE_LIFETIME_FAIL ", label)

func _scratch_bytes() -> int:
    var total := 0
    for entry: PackedFloat32Array in Tex._lattice.values():
        total += entry.size() * 4
    return total

func _fingerprint(out: Dictionary) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    var roles := out.keys()
    roles.sort()
    for role: String in roles:
        var image: Image = out[role].get_image()
        ctx.update(role.to_utf8_buffer())
        ctx.update(var_to_bytes([image.get_width(),image.get_height(),image.get_format(),image.has_mipmaps()]))
        ctx.update(image.get_data())
    return ctx.finish().hex_encode()

func _bundle_digest() -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    var keys := Tex._cache.keys()
    keys.sort()
    for key: String in keys:
        ctx.update(key.to_utf8_buffer())
        ctx.update(_fingerprint(Tex._cache[key]).to_utf8_buffer())
    return ctx.finish().hex_encode()

func _budget_check(label: String) -> void:
    _ok(_scratch_bytes() <= BYTE_BUDGET and Tex._lattice.size() <= TABLE_BUDGET,
        label + ": intermediate noise stays within both budgets")
    print("PROP_NOISE_SAMPLE ", label, " bundles=",Tex.cached_count(),
        " tables=",Tex._lattice.size()," retained_bytes=",_scratch_bytes())

func _run() -> void:
    Tex.disk_enabled = false
    var start := Time.get_ticks_msec()
    var plants: Array[Node3D] = []
    var factories := [Plant.plant_monstera, Plant.plant_snake, Plant.plant_broadleaf,
        Plant.plant_hanging, Plant.plant_dead, Clutter.mug_ceramic, Furniture.table_dining]
    for f: Callable in factories:
        var name_tag := str(f.get_method())
        var count := Tex.cached_count()
        var product: Node3D = f.call({"seed": 631, "amp": 0.0})
        plants.append(product)
        _ok(product.get_child_count() > 0 and Tex.cached_count() > count, name_tag + ": actual product contains new material bundles")
        _budget_check(name_tag)
    # Include typical larger architectural textures, with their production size.
    for kind in ["wall", "plaster", "tile"]:
        var mat := Mats.surface(kind, {"seed":1483})
        _ok(mat.albedo_texture != null and mat.normal_texture != null and mat.roughness_texture != null,
            kind + ": complete material")
        _budget_check(kind)
    var time_ms := Time.get_ticks_msec() - start
    var count := Tex.cached_count()
    var digest := _bundle_digest()
    print("PROP_NOISE_BAKE elapsed_ms=", time_ms, " bundles=",count,
        " scratch_payload_bytes=",_scratch_bytes()," sha256=",digest)
    _ok(count >= 20, "production sample actually generated diverse textures")
    # The final texture cache still provides identity reuse on ordinary reads.
    var small := Tex.wood(Color(.48,.34,.22), 952, 4, 64)
    var expected := _fingerprint(small)
    var n := Tex.cached_count()
    var again := Tex.wood(Color(.48,.34,.22), 952, 4, 64)
    _ok(small.albedo == again.albedo and small.normal == again.normal and small.rough == again.rough,
        "same-key lookups retain live texture identity")
    _ok(Tex.cached_count() == n and _fingerprint(again) == expected,
        "repeated read did not recreate or alter finished texture")
    _budget_check("repeat read")
    var noise := Tex.vnoise(.36,.24, 144, 2121)
    _ok(_scratch_bytes() >= 144 * 144 * 4, "direct noise sampling builds an actual lookup table")
    Tex.clear_cache()
    _ok(_scratch_bytes() == 0 and Tex.cached_count() == 0, "explicit memory clear also releases noise scratch")
    var repeat := Tex.vnoise(.36,.24,144,2121)
    _ok(noise == repeat and Tex.vnoise(.36,.24,144,2122) != repeat,
        "rebuilt lattice is deterministic and still seed-specific")
    _ok(Tex.vnoise(0,.24,144,2121) == Tex.vnoise(1,.24,144,2121),
        "rebuilt lattice still wraps at the tile edge")
    var rebuilt := Tex.wood(Color(.48,.34,.22), 952, 4, 64)
    _ok(expected == _fingerprint(rebuilt), "fresh texture bytes match original including mipmaps")
    _budget_check("rebuilt texture")

    # Several dozen distinct material seeds model changing environment pieces
    # without repeatedly holding an entire new level. Record max after each.
    var stress_start := Time.get_ticks_msec()
    var stress_ctx := HashingContext.new()
    stress_ctx.start(HashingContext.HASH_SHA256)
    var peak_payload := 0
    var peak_tables := 0
    for i in 48:
        var bundle: Dictionary
        if i % 3 == 0:
            bundle = Tex.wood(Color(.48,.34,.22),18000+i,4,128)
        elif i % 3 == 1:
            bundle = Tex.fabric(Color(.42,.39,.34),18000+i,18,128)
        else:
            bundle = Tex.wall_paint(Color(.65,.61,.57),18000+i,128)
        for role: String in ["albedo","normal","rough"]:
            stress_ctx.update(bundle[role].get_image().get_data())
        peak_payload = maxi(peak_payload,_scratch_bytes())
        peak_tables = maxi(peak_tables,Tex._lattice.size())
    _ok(Tex.cached_count() == 49, "all 48 new texture bundles retained, not truncated")
    _ok(peak_payload <= BYTE_BUDGET, "many material seeds cannot exceed the noise payload budget")
    _ok(peak_tables <= TABLE_BUDGET, "many material seeds cannot exceed the noise table budget")
    print("PROP_NOISE_STRESS elapsed_ms=",Time.get_ticks_msec()-stress_start,
        " peak_payload_bytes=",peak_payload," peak_tables=",peak_tables,
        " sha256=",stress_ctx.finish().hex_encode())
    _ok(Tex.vnoise(.36,.24,144,2121)==noise, "older evicted noise is recreated without drift")
    # Tiny lookup tables would otherwise create excessive dictionary overhead
    # before reaching the raw payload budget.
    Tex.clear_cache()
    var tiny_peak := 0
    for seed_value in 400:
        Tex.vnoise(.37,.28,3,31000+seed_value)
        tiny_peak = maxi(tiny_peak, Tex._lattice.size())
    _ok(tiny_peak <= TABLE_BUDGET, "direct tiny-period samples obey the table cap")
    _ok(_scratch_bytes() <= BYTE_BUDGET, "direct tiny table payload remains bounded")
    Tex.clear_cache()
    _ok(Tex._lattice.is_empty() and _scratch_bytes() == 0, "explicit clear after stress releases all tables")
    _ok(Tex.vnoise(.36,.24,144,2121)==noise, "post-clear generation remains deterministic")
    for product in plants:
        product.free()
    print("[PROP-NOISE-LIFETIME] checks=%d failed=%d" % [checks,failed])
    quit(1 if failed else 0)
