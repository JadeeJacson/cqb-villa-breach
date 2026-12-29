extends SceneTree
## 真材质输出。内侧织样的基线签名防止用一块纯色“修好”接缝。
const Cloth := preload("res://scripts/characters/character_materials.gd")
const GOLDEN := [
    ["e87b3889371668707d8d1fafca0b95332f06d3b52bec58f47ff61a64c1aae233",
     "9447e1845af3abdf991f881e79fd61745cd9e0ab11a99beca72f1dba0e385863"],
    ["3540d3e4c9f21416a2f1422bed912542c73281c72203a034be44807d46c997c6",
     "4f61497c967b678689d1e6692ceacfd605d372cf3730ab51b551e51495fc0127"],
]
var checks := 0
var failed := 0


func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
    print("  OK   " if value else "[FAIL] ", label)


func _tile(im: Image, x: int, y: int) -> PackedByteArray:
    var tile := im.get_region(Rect2i(x, y, 16, 16))
    tile.convert(Image.FORMAT_RGB8)
    return tile.get_data()


func _sha(data: PackedByteArray) -> String:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(data)
    return h.finish().hex_encode()


func _periodic(im: Image) -> bool:
    var interior := _tile(im, 16, 16)
    for xy in [Vector2i(0, 0), Vector2i(0, 16), Vector2i(16, 0),
            Vector2i(0, 496), Vector2i(496, 0), Vector2i(496, 496)]:
        if _tile(im, xy.x, xy.y) != interior:
            return false
    return true


func _initialize() -> void:
    for i in 2:
        var coarse := i == 1
        var kind := "粗织" if coarse else "斜纹"
        var mat := Cloth.fabric(Color.SLATE_GRAY, coarse)
        var n := mat.normal_texture.get_image()
        var r := mat.roughness_texture.get_image()
        _ok(n.get_size() == Vector2i(512, 512) and r.get_size() == n.get_size() and
            n.get_mipmap_count() == 9 and r.get_mipmap_count() == 9, kind + "：512²、九层 mip")
        _ok(_sha(_tile(n, 16, 16)) == GOLDEN[i][0], kind + "：原有法线织样不变")
        _ok(_sha(_tile(r, 16, 16)) == GOLDEN[i][1], kind + "：原有粗糙度织样不变")
        _ok(_periodic(n), kind + "：法线经过纹理接缝时不变形")
        _ok(_periodic(r), kind + "：粗糙度完整平铺")
        var unit := true
        for y in 16:
            for x in 16:
                var c := n.get_pixel(x, y)
                var nn := Vector3(c.r, c.g, c.b) * 2.0 - Vector3.ONE
                unit = unit and absf(nn.length() - 1.0) < 0.02
        _ok(unit, kind + "：量化后的法线仍为单位向量")
        var other := Cloth.fabric(Color.SEA_GREEN, coarse)
        _ok(other != mat and other.normal_texture == mat.normal_texture and
            other.roughness_texture == mat.roughness_texture, kind + "：不同布色共享纹理，不共享染色材质")
    _ok(Cloth.fabric(Color.SLATE_GRAY).normal_texture != Cloth.fabric(Color.SLATE_GRAY, true).normal_texture,
        "两种织样不串用同一纹理")
    if "--bench-fabric" in OS.get_cmdline_user_args():
        _benchmark()
    print("[CHARACTER-FABRIC] checks=%d failed=%d" % [checks, failed])
    quit(0 if failed == 0 else 1)

## 只在独立测试进程中冷建两种织物；记录，不用绝对毫秒数做跨机器门禁。
func _benchmark() -> void:
    var times: Array[float] = []
    for i in 7:
        Cloth._textures.clear()
        Cloth._materials.clear()
        var start := Time.get_ticks_usec()
        Cloth.fabric(Color.SLATE_GRAY)
        Cloth.fabric(Color.DARK_SLATE_GRAY, true)
        times.append(float(Time.get_ticks_usec() - start) / 1000.0)
    times.sort()
    print("[FABRIC-BENCH] cold pair ms, n=7: min=%0.3f median=%0.3f max=%0.3f" %
        [times[0], times[3], times[6]])
