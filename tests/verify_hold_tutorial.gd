extends Node3D
## 驻守教程的最小集成契约：站位判定用**生产的** Objectives.inside_zone，
## 离圈停表、回圈续表、读满毕业、进度落盘、不写生涯。

const Progress := preload("res://scripts/flow/training_progress.gd")
const Objectives = preload("res://scripts/world/objectives.gd")
const LESSON_ID := "hold_basics_v1"
const ZONE_AT_CONTRACT := Vector3(0, 0, -7.5)   ## 场景常量的契约副本

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var scene: Node3D = load("res://scenes/flow/training_hold.tscn").instantiate()
    add_child(scene)
    var waited := 0.0
    while not bool(scene.get("level_ready")) and waited < 20.0:
        await get_tree().create_timer(0.25).timeout
        waited += 0.25
    ok(bool(scene.get("level_ready")), "教程场景导航就绪（level_ready）")
    ok(scene.get_node_or_null("HoldZone") != null, "黄色驻守圈视觉存在")

    # 生产入口（与 UI 按钮同一方法）
    scene.call("start_practice")
    var player = scene.get("player")
    var dt := get_physics_process_delta_time()

    # 阶段一：站圈内 → 生产判定为真，读表走
    player.global_position = ZONE_AT_CONTRACT + Vector3(0.6, 0, 0.6)
    for i in 30:
        await get_tree().physics_frame
    var held_in := float(scene.get("held"))
    ok(held_in > 0.4, "站圈内读表走（%.2fs / 15s，生产 inside_zone 判定）" % held_in)
    ok(Objectives.inside_zone(player.global_position, ZONE_AT_CONTRACT, 2.2, -1),
        "生产判定确认在圈内")

    # 阶段二：出圈 → 读表停（离圈不读表是本课要教的规则本体）
    player.global_position = ZONE_AT_CONTRACT + Vector3(6.0, 0, 0)
    for i in 30:
        await get_tree().physics_frame
    var held_out := float(scene.get("held"))
    ok(absf(held_out - held_in) < 0.35, "出圈读表停（%.2fs → %.2fs，增量≈0）" % [held_in, held_out])

    # 阶段三：回圈读满 → 毕业 + 进度账
    player.global_position = ZONE_AT_CONTRACT + Vector3(0.5, 0, 0.4)
    var wait_back := 0.0
    while not bool(scene.get("done")) and wait_back < 20.0:
        player.global_position = ZONE_AT_CONTRACT + Vector3(0.5, 0, 0.4)
        await get_tree().physics_frame
        wait_back += dt
    ok(bool(scene.get("done")), "回圈读满 %.0fs 毕业（%.1fs 等待）" % [15.0, wait_back])
    ok(Progress.count(LESSON_ID) >= 1, "毕业触发进度账（bump 落盘）")
    ok(int(GameState.career.get("runs", 0)) == 0, "训练不写生涯（runs 不动）")
    print("[HOLD-TUT] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
