extends SceneTree
## 检查材质实际选择的通道，而不只检查贴图内“有一个数字”。
const Mats := preload("res://scripts/props/props_mat.gd")
const Tex := preload("res://scripts/props/props_tex.gd")
const FLAT := {"fabric": 0.92, "shade": 0.92, "carpet": 0.95, "rug": 0.94,
    "plaster": 0.88, "wall": 0.80, "concrete": 0.90, "paper": 0.85,
    "soil": 0.95, "art": 0.55, "brick": 0.88, "flagstone": 0.86,
    "conpanel": 0.90, "roof_tile": 0.78, "pattern_carpet": 0.95, "peg": 0.72}
var checks := 0
var failed := 0


func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
    print("  OK   " if value else "[FAIL] ", label)


func _channel_value(mat: StandardMaterial3D, im: Image, x: int, y: int) -> float:
    return im.get_pixel(x, y)[int(mat.roughness_texture_channel)] * mat.roughness


func _initialize() -> void:
    Tex.disk_enabled = false
    for kind in FLAT:
        var mat := Mats.surface(kind, {"size": 24})
        var im := mat.roughness_texture.get_image()
        var expected := float(FLAT[kind])
        var valid := true
        for xy in [Vector2i(0, 0), Vector2i(3, 17), Vector2i(12, 12), Vector2i(23, 23)]:
            valid = valid and absf(_channel_value(mat, im, xy.x, xy.y) - expected) <= 1.0 / 255.0
        _ok(valid, "%s 的实际粗糙度 %.3f（目标 %.2f）" % [kind, _channel_value(mat, im, 0, 0), expected])
    for kind in ["metal", "ceramic", "checker", "parquet"]:
        var mat := Mats.surface(kind, {"size": 24})
        var im := mat.roughness_texture.get_image()
        var varied := false
        var first := _channel_value(mat, im, 0, 0)
        for y in im.get_height():
            for x in im.get_width():
                if absf(_channel_value(mat, im, x, y) - first) > 1.0 / 255.0:
                    varied = true
                    break
            if varied:
                break
        # 光滑釉面的小样可能只跨一个量化级；不要求所有材质都必须有同样的起伏。
        _ok(mat.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_ALPHA and
            ((kind == "ceramic" and first < 0.3) or varied),
            "%s 的釉面/磨损仍按原 alpha 取值" % kind)

    # 仅使用此独立测试进程自己的新目录，不清除玩家的缓存。
    Tex.disk_enabled = true
    Tex._disk_dir = "user://roughness-contract-" + str(Time.get_ticks_usec())
    DirAccess.make_dir_recursive_absolute(Tex._disk_dir)
    Mats.clear()
    Tex.clear_cache()
    var params := {"size": 16, "seed": 417}
    var initial := Mats.surface("art", params)
    var original := initial.roughness_texture.get_image()
    _ok(original.get_pixel(0, 0).a == 1.0 and absf(original.get_pixel(0, 0).r - 0.55) <= 1.0 / 255.0,
        "历史缓存格式不改：灰度存值，alpha 保持不透明")
    Mats.clear()
    Tex.clear_cache()
    var hits := Tex.disk_hits
    var restored := Mats.surface("art", params)
    _ok(Tex.disk_hits == hits + 1, "重开材质命中原来的磁盘贴图")
    _ok(absf(_channel_value(restored, restored.roughness_texture.get_image(), 0, 0) - 0.55) <= 1.0 / 255.0,
        "磁盘缓存命中后仍抽样到原作者的粗糙度")
    print("[PROP-ROUGHNESS] checks=%d failed=%d" % [checks, failed])
    quit(0 if failed == 0 else 1)
