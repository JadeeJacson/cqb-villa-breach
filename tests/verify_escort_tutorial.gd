extends Node3D
## 护送人质教程的最小集成契约（真实 Hostage 生产 API，不 mock）：
## 1) 场景就绪后人质是 TIED（背铐待扶），撤离圈视觉存在；
## 2) 生产扶起路径（Hostage.rescue，即玩家按住 F 走到的同一个方法）→ RESCUED，
##    场景随即下 order_evac（生产撤离指令）；
## 3) 人质按生产寻路走到圈心 → evacuated=true → 场景记完成；
## 4) 进度账 bump/count 落盘（user://training_progress.cfg，版本化）且**不写生涯**。

const Progress := preload("res://scripts/flow/training_progress.gd")
const LESSON_ID := "escort_basics_v1"
const RING_AT_CONTRACT := Vector3(0, 0, -7.5)   ## 场景常量的契约副本；改场景必须同步改这里

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var scene: Node3D = load("res://scenes/flow/training_escort.tscn").instantiate()
    add_child(scene)
    # 等 base 的导航烘焙完成（level_ready 翻真），预算 20 秒
    var waited := 0.0
    while not bool(scene.get("level_ready")) and waited < 20.0:
        await get_tree().create_timer(0.25).timeout
        waited += 0.25
    ok(bool(scene.get("level_ready")), "教程场景导航就绪（level_ready）")
    var hostage = scene.get("hostage")
    ok(hostage != null and int(hostage.get("state")) == hostage.State.TIED,
        "训练人质预置为 TIED（背铐待扶）")
    ok(scene.get_node_or_null("ExfilRing") != null, "撤离圈视觉存在")

    # 生产入口：先按场景的「开始护送实操」（与 UI 按钮同一方法，置 active 门），
    # 再走生产扶起（与玩家按住 F 走到的同一方法；F 按住时长判定属玩家交互层，另有覆盖）
    scene.call("start_practice")
    ok(bool(scene.get("started")) and bool(scene.get("active")), "生产入口开启练习（start_practice 置 started/active）")
    hostage.call("rescue")
    ok(int(hostage.get("state")) == hostage.State.RESCUED, "生产扶起路径：TIED → RESCUED")
    # 场景应在下一物理帧下达撤离指令（生产 order_evac）
    await get_tree().physics_frame
    await get_tree().physics_frame
    ok(bool(hostage.get("evacuating")), "场景对 RESCUED 人质下发了 order_evac（生产撤离指令）")

    # 人质按生产寻路走向圈心：把玩家留在圈边（真实 8m 跟随窗口内），
    # 等生产 _arrive() 完成（预算 15 秒）
    var player = scene.get("player")
    var arrived := false
    var waited2 := 0.0
    while waited2 < 15.0:
        player.global_position = RING_AT_CONTRACT + Vector3(0.9, 0, 0.9)
        await get_tree().physics_frame
        waited2 += get_physics_process_delta_time()
        if bool(hostage.get("evacuated")):
            arrived = true
            break
    ok(arrived, "人质按生产寻路送达撤离圈（evacuated，%.1fs）" % waited2)

    # 场景毕业：进度账落盘且不写生涯
    ok(arrived and Progress.count(LESSON_ID) >= 1, "毕业触发进度账（bump 落盘）")
    ok(int(GameState.career.get("runs", 0)) == 0, "训练不写生涯（runs 不动）")
    print("[ESCORT-TUT] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
