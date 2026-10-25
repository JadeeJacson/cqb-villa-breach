extends Node3D
## 拆弹教程的最小集成契约（真实生产链，最小 mock）：
## 1) 场景预置 ARMED 装置 + 两件物证，撤离圈无（突袭局无撤离）；
## 2) **拆弹走装置自收的真实输入**：玩家站位+瞄准+Input.action_press("interact")
##    —— charge._tick_defuse_input 读的就是这个（2.4m/瞄准角/遮挡全生产门槛）；
## 3) 读条 3s 完成 → charge_defused → 场景记 defused；
## 4) 物证走生产 take()（瞄准+F 的输入层由交互层覆盖另行）→ 两件齐 → 毕业；
## 5) 进度账落盘且不写生涯。

const Progress := preload("res://scripts/flow/training_progress.gd")
const LESSON_ID := "defuse_basics_v1"
const CHARGE_AT_CONTRACT := Vector3(2.6, 0.9, -5.0)

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    var scene: Node3D = load("res://scenes/flow/training_defuse.tscn").instantiate()
    add_child(scene)
    var waited := 0.0
    while not bool(scene.get("level_ready")) and waited < 20.0:
        await get_tree().create_timer(0.25).timeout
        waited += 0.25
    ok(bool(scene.get("level_ready")), "教程场景导航就绪（level_ready）")
    var charge: Node = scene.get("charge")
    ok(charge != null and int(charge.get("phase")) == 1, "装置预置为 ARMED（真实引信 40s）")
    ok(scene.get("evidence") != null and (scene.get("evidence") as Array).size() == 2, "两件物证预置")

    # 生产入口
    scene.call("start_practice")
    ok(bool(scene.get("active")), "生产入口开启练习")

    # 拆弹走真实输入链：玩家站到装置 1.5m、相机对准装置（满足 2.4m/瞄准角/视线门槛），
    # 真按住 interact —— 装置自己的 _tick_defuse_input 读的就是这个
    var player = scene.get("player")
    var body: Vector3 = CHARGE_AT_CONTRACT + Vector3(0, 0.9, 0)
    player.global_position = body + Vector3(0, 1.62, 1.5)
    var cam: Camera3D = player.get("cam")
    cam.look_at(body)
    Input.action_press("interact")
    var dt := get_physics_process_delta_time()
    var w := 0.0
    while int(charge.get("phase")) == 1 and w < 10.0:
        cam.look_at(body)          # 每帧保持瞄准（玩家被冻结但位置随物理步进）
        await get_tree().physics_frame
        w += dt
    Input.action_release("interact")
    ok(int(charge.get("phase")) == 2, "真实输入链拆除成功（ARMED → DEFUSED，%.1fs）" % w)
    ok(bool(scene.get("defused")), "场景记下拆除（charge_defused 信号接住）")

    # 物证：生产 take()（瞄准+F 的交互层另有覆盖），两件齐毕业
    for ev in scene.get("evidence"):
        ev.call("take")
    await get_tree().physics_frame
    ok(int(scene.get("taken")) == 2, "两件物证经生产 take() 收齐（场景记账）")
    await get_tree().physics_frame
    ok(bool(scene.get("done")), "拆弹+收证齐 → 毕业（与正式突袭局胜负条件一致）")
    ok(Progress.count(LESSON_ID) >= 1, "毕业触发进度账（bump 落盘）")
    ok(int(GameState.career.get("runs", 0)) == 0, "训练不写生涯（runs 不动）")
    print("[DEFUSE-TUT] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
