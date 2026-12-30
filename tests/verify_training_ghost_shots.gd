extends Node3D
## 训练幽灵弹着层契约（run_regression 套件 training_ghost_shots）：
## 1) 存取层：append/load 往返、take_prev_session 读后即清、MAX_SHOTS 淘汰最旧；
## 2) 真实训练场景接线：training.tscn 里 start_practice 两次——
##    第一次之后的 shot_landed 进账，第二次开练把上一轮弹着重放成幽灵点并清账。

const GhostShots = preload("res://scripts/flow/training_ghost_shots.gd")

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    # --- 1. 存取层往返 + 读后即清 ---
    var lesson := "suite_ghost_test"
    GhostShots.append(lesson, Vector3(1.23456, 2.0, 3.0), Vector3(0, 0, 1))
    GhostShots.append(lesson, Vector3(4, 5, 6), Vector3(0, 1, 0))
    var shots: Array = GhostShots.load_shots(lesson)
    ok(shots.size() == 2, "两条弹着都能读回（%d）" % shots.size())
    ok(shots[0].p.distance_to(Vector3(1.235, 2.0, 3.0)) < 0.002, "落点按毫米精度存取")
    ok(shots[0].n.distance_to(Vector3(0, 0, 1)) < 0.002, "贴面法线随落点存取")
    var taken: Array = GhostShots.take_prev_session(lesson)
    ok(taken.size() == 2, "take_prev_session 读出上一轮全部弹着")
    ok(GhostShots.load_shots(lesson).is_empty(), "读后账已清（下一轮从头记）")

    # --- 2. 上限淘汰：最旧的先丢 ---
    var cap_lesson := "suite_ghost_cap"
    for i in GhostShots.MAX_SHOTS + 10:
        GhostShots.append(cap_lesson, Vector3(i, 0, 0), Vector3(0, 0, 1))
    var capped: Array = GhostShots.load_shots(cap_lesson)
    ok(capped.size() == GhostShots.MAX_SHOTS, "弹着账不超上限（%d）" % capped.size())
    ok(int(capped[0].p.x) == 10, "淘汰的是最旧的（首条 = 第 11 发）")

    # --- 3. 幽灵点实例化：数量、贴面偏移、无碰撞无影 ---
    var holder := Node3D.new()
    add_child(holder)
    var spawn_shots := [{"p": Vector3(1, 1, 1), "n": Vector3(0, 0, 1)},
        {"p": Vector3(2, 1, 1), "n": Vector3(0, 0, 1)}]
    var spawned := GhostShots.spawn_layer(holder, spawn_shots)
    ok(spawned == 2 and holder.get_child_count() == 2, "幽灵点逐条实例化")
    var g0 := holder.get_child(0) as MeshInstance3D
    ok(g0 != null and g0.global_position.distance_to(Vector3(1, 1, 1) + Vector3(0, 0, GhostShots.SURFACE_OFFSET)) < 0.001,
        "幽灵点沿法线抬高贴面偏移（不与真弹孔深度打架）")
    ok(g0.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "幽灵点不投影")

    # --- 4. 真实训练场景接线：打出去的弹着进账，再次开练重放并清账 ---
    var flow: Node3D = (load("res://scenes/flow/training.tscn") as PackedScene).instantiate()
    add_child(flow)
    await get_tree().physics_frame
    flow.start_practice(false)          # 自由靶场
    await get_tree().physics_frame
    var store_lesson := GhostShots.LESSON_RANGE
    EventBus.shot_landed.emit(Vector3(0, 1.2, -12.9), Vector3(0, 0, 1))
    EventBus.shot_landed.emit(Vector3(0.4, 1.1, -12.9), Vector3(0, 0, 1))
    EventBus.shot_landed.emit(Vector3(-0.3, 1.4, -12.9), Vector3(0, 0, 1))
    ok(GhostShots.load_shots(store_lesson).size() == 3, "练习中的弹着逐发进账（3 发）")
    ok(flow.ghost_count == 0, "本轮开练时上一轮账是空的（首练无幽灵点）")
    flow.start_practice(false)          # 再开一轮 = 上一轮结束
    ok(flow.ghost_count == 3, "第二次开练重放上一轮弹着（%d 个幽灵点）" % flow.ghost_count)
    ok(flow.ghost_layer.get_child_count() == 3, "幽灵层节点数与账目一致")
    ok(GhostShots.load_shots(store_lesson).is_empty(), "重放后本轮账从零开始")
    EventBus.shot_landed.emit(Vector3(9, 9, 9), Vector3(0, 0, 1))
    ok(GhostShots.load_shots(store_lesson).size() == 1, "重放后继续正常记录新一轮")

    print("[GHOST-SHOTS] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
