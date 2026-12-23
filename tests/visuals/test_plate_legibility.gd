extends SceneTree
## Read back actual library sign materials, not a font screenshot or a fake quad.
const Lib = preload("res://scripts/props/prop_library.gd")
const Tex = preload("res://scripts/props/props_tex.gd")
var checks := 0
var failed := 0

func ok(test: bool, label: String) -> void:
    checks += 1
    if not test:
        failed += 1
        print("PLATE_FAIL ", label)

func ink(image: Image, x: int, y: int) -> bool:
    var p := image.get_pixel(x, y)
    return p.r > 0.72 and p.g > 0.72

func ink_box(image: Image) -> Rect2i:
    var lo := image.get_size()
    var hi := Vector2i(-1, -1)
    for y in image.get_height():
        for x in image.get_width():
            if ink(image, x, y):
                lo = lo.min(Vector2i(x, y))
                hi = hi.max(Vector2i(x, y))
    if hi.x < 0:
        return Rect2i()
    return Rect2i(lo, hi - lo + Vector2i.ONE)

func check_prop(prop: Node3D, word: String, physical: Vector2) -> void:
    var sign := prop.get_child(-1) as MeshInstance3D
    var size := sign.get_aabb().size
    var mat := sign.get_active_material(0) as StandardMaterial3D
    var image := mat.albedo_texture.get_image()
    ok(Vector2(size.x, size.y).is_equal_approx(physical), word + ": same real prop face")
    ok(image.get_size() == Vector2i(128,128) and image.has_mipmaps(), word + ": preserved size/mips")
    var box := ink_box(image)
    ok(box.size.x > 30 and box.size.y > 55, word + ": useful lettering area")
    ok(box.position.x >= 8 and box.end.x <= 120, word + ": horizontal gutter")
    ok(box.position.y >= 8 and box.end.y <= 120, word + ": vertical gutter")
    ok((Vector2(box.get_center()) - Vector2(64,64)).length() <= 2.0, word + ": optical center")
    var grid_w := word.length() * 6 - 1 # five columns of ink, one tracking column
    var ratio := (box.size.x * physical.x/grid_w) / (box.size.y * physical.y/7.0)
    ok(absf(ratio - 1.0) < 0.045, word + ": square dots on physical face")
    var errors := 0
    var touching := 0
    for y in 7:
        for x in grid_w:
            var cx := x % 6
            var px := box.position.x + int((x + 0.5) * box.size.x / grid_w)
            var py := box.position.y + int((y + 0.5) * box.size.y / 7.0)
            var marked := ink(image, px, py)
            if cx == 5:
                if marked: touching += 1
            else:
                var rows: Array = Tex.DIGIT_5X7[word[floori(x/6.0)]]
                if marked != (String(rows[y])[cx] == "1"): errors += 1
    ok(errors == 0, word + ": every first, middle and final glyph cell intact/upright")
    ok(touching == 0, word + ": one clear column between all letters")
    prop.free()

func _initialize() -> void:
    check_prop(Lib.lending_desk({}), "RETURN", Vector2(0.54,0.10))
    check_prop(Lib.newspaper_rack({}), "NEWS", Vector2(0.46,0.11))
    check_prop(Lib.card_catalog({}), "CAT", Vector2(0.42,0.09))
    var bare: Image = Tex.plate("RETURN", Color.BLACK,Color.WHITE,64,false).albedo.get_image()
    var box := ink_box(bare)
    ok(box.position.x >= 4 and box.position.y >= 4 and box.end.x <= 60 and box.end.y <= 60, "unframed sign keeps complete glyphs")
    var blank: Image = Tex.plate(" ",Color.BLACK,Color.WHITE,32,false).albedo.get_image()
    ok(not ink_box(blank).has_area(), "intentional blank cell stays blank")
    var empty: Image = Tex.plate("",Color.BLACK,Color.WHITE,32,true).albedo.get_image()
    ok(not ink_box(empty).has_area(), "empty framed label does not index a missing character")
    var narrow: Image = Tex.plate("CAT",Color.BLACK,Color.WHITE,64,true,1.2).albedo.get_image()
    var wide: Image = Tex.plate("CAT",Color.BLACK,Color.WHITE,64,true,5.0).albedo.get_image()
    ok(ink_box(wide).size.x < ink_box(narrow).size.x, "same content fits distinct physical aspects")
    ok(ink_box(wide).size.y > ink_box(narrow).size.y, "each aspect uses its own cached bitmap")
    ok(wide.get_data() == Tex.plate("CAT",Color.BLACK,Color.WHITE,64,true,5.0).albedo.get_image().get_data(), "repeat request is identical")
    print("[PLATE-LEGIBILITY] checks=%d failed=%d" % [checks,failed])
    quit(int(failed != 0))
