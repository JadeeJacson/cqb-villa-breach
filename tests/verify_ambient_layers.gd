extends Node3D
## 环境音层次契约（run_regression 套件 ambient_layers）：
## 风只是屋外的底——屋里要有电器底噪、雨夜要有雨、点缀（虫鸣/犬吠/挂钟/停电电流声）齐备。
## 验：合成库键齐全、循环层真的循环、室内外交替的音量目标、雨层只在雨夜起、收尾不漏。

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var am: Node = get_node("/root/AudioManager")
    # --- 1. 合成库键齐全 ---
    for key in ["room_tone", "rain", "cricket", "dog_bark", "clock_tick", "power_fizz"]:
        ok(am.has_key(key), "音效库有 %s" % key)
    # --- 2. 循环层真的循环 ---
    ok(am._bank["room_tone"].loop_mode != AudioStreamWAV.LOOP_DISABLED, "room_tone 是循环采样")
    ok(am._bank["rain"].loop_mode != AudioStreamWAV.LOOP_DISABLED, "rain 是循环采样")
    ok(am._bank["cricket"].loop_mode == AudioStreamWAV.LOOP_DISABLED, "点缀是一次性采样（不循环）")

    # --- 3. 室内外判定映射 ---
    var reverb: Node = am.reverb
    reverb.set_target("outdoor")
    ok(is_equal_approx(float(am._indoorness()), 0.0), "室外 = 室内度 0")
    reverb.set_target("corridor")
    ok(is_equal_approx(float(am._indoorness()), 0.5), "走廊 = 室内度 0.5（半开放）")
    reverb.set_target("room")
    ok(is_equal_approx(float(am._indoorness()), 1.0), "房间 = 室内度 1")
    reverb.set_target("outdoor")

    # --- 4. 雨夜：三层齐起；非雨夜：只有风+室内底噪 ---
    var variant_backup: int = GameState.level_variant
    GameState.level_variant = 2
    am.start_ambient()
    await get_tree().process_frame
    var wind: Node = am._wind_player
    var room: Node = am._room_player
    var rain: Node = am._rain_player
    ok(wind != null and wind.playing, "风层在放（屋外的底）")
    ok(room != null and room.playing, "室内底噪层在放")
    ok(rain != null and rain.playing, "雨夜的雨层在放")
    ok(room.volume_db <= -50.0, "循环层从静音起步（由 tick 按室内外交替）")
    # tick 一帧：室内度 0 → 室外目标（room 压在 -52，wind 抬到 -12）
    am._ambient_tick(1.0)
    ok(absf(float(wind.volume_db) - (-12.0)) < 0.5, "室外：风抬到工作音量")
    ok(absf(float(room.volume_db) - (-52.0)) < 0.5, "室外：室内底噪压到底")
    ok(absf(float(rain.volume_db) - (-13.0)) < 0.5, "室外：雨满量")
    # 切室内：雨闷下去、底噪起来
    reverb.set_target("room")
    am._ambient_tick(1.0)
    ok(absf(float(room.volume_db) - (-26.0)) < 0.5, "室内：电器底噪淡入")
    ok(absf(float(rain.volume_db) - (-31.0)) < 0.5, "室内：雨被闷下去")
    am.stop_ambient()
    await get_tree().process_frame
    ok(am._wind_player == null and am._room_player == null and am._rain_player == null,
        "stop_ambient 三层全收（无泄漏）")

    # --- 5. 非雨夜不起雨层 ---
    GameState.level_variant = 0
    am.start_ambient()
    await get_tree().process_frame
    ok(am._wind_player != null and am._room_player != null, "非雨夜：风与室内底噪照常")
    ok(am._rain_player == null, "非雨夜：不起雨层")
    am.stop_ambient()
    await get_tree().process_frame
    GameState.level_variant = variant_backup
    am.stop_all(true)                 # 退出前全收口：不给 ObjectDB 泄漏账添新行
    await get_tree().process_frame

    print("[AMBIENT] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
