extends Node3D
## 可破坏小件契约（run_regression 套件 breakable_props）：
## 1) vendored 模型与 source-manifest 逐字节对账（mall_reset 同款纪律）；
## 2) 单件行为：layer 128 + breakable 标记、命中扣血给冲量、见底碎裂（模型藏掉、撒碎渣、放声）；
## 3) 破片雷冲击波近处即碎；
## 4) 生产建图路径真的摆上了台面（villa_mission_builder.initialize 的 placed 账）。

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    # --- 1. vendored 模型对账 ---
    var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
        "res://assets/environment/villa_props_reused/source-manifest.json"))
    ok(manifest.has("files") and manifest.files.size() >= 11, "source-manifest 在账（%d 个文件）" % manifest.get("files", []).size())
    var mismatched := 0
    for row: Dictionary in manifest.files:
        var path := "res://" + String(row["path"])
        if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != String(row["sha256"]):
            mismatched += 1
    ok(mismatched == 0, "全部 vendored 模型字节一致（%d 个不匹配）" % mismatched)
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/villa_breakable_props.json"))
    ok(data.has("props") and data.props.size() >= 11 and data.has("spots") and data.spots.size() >= 12,
        "选单与摆点齐（%d 件 / %d 点）" % [data.props.size(), data.spots.size()])

    # --- 2. 单件行为 ---
    var entry: Dictionary = data.props[0]     # fruit_bowl_real，hp 2
    var prop := BreakableProp.create(self, entry, Vector3(0, 1.2, 0))
    ok(prop != null, "从选单实例化可破坏件")
    ok(prop.collision_layer == 128, "弹道互认层 128（掉落枪同款，nav 与玩家不拌脚）")
    ok(prop.has_meta("breakable"), "带 breakable 标记（weapon 弹道分支认它）")
    ok(prop.get_child_count() >= 2, "模型与碰撞体都挂上了")
    var pos_before: Vector3 = prop.global_position
    prop.hit_by_bullet(1.0, Vector3(0, 0, -1), prop.global_position)
    ok(not prop.broken and prop.hp < float(entry.hp), "第一发扣血未碎（hp %.1f）" % prop.hp)
    prop.hit_by_bullet(50.0, Vector3(0, 0, -1), prop.global_position)
    ok(prop.broken, "第二发见底碎裂")
    await get_tree().physics_frame
    await get_tree().physics_frame
    ok(not prop._visual.visible, "碎裂后模型藏掉")
    ok(prop._shape.disabled, "碎裂后碰撞撤掉")

    # --- 3. 爆炸冲击波 ---
    var prop2 := BreakableProp.create(self, data.props[10], Vector3(3, 1.2, 0))   # mug hp2
    EventBus.explosion.emit(Vector3(3.5, 0.6, 0), false)
    await get_tree().physics_frame
    ok(prop2.broken, "近处破片爆炸直接震碎（distance<6）")
    var prop3 := BreakableProp.create(self, data.props[5], Vector3(30, 1.2, 0))   # bottle hp12
    EventBus.explosion.emit(Vector3(3.5, 0.6, 0), false)
    await get_tree().physics_frame
    ok(not prop3.broken, "远处爆炸波及不到")

    # --- 4. 生产建图实摆 ---
    var builder := load("res://scripts/world/villa_mission_builder.gd")
    var host := Node3D.new()
    add_child(host)
    var built: Dictionary = await builder.initialize(host)
    ok(bool(built.get("ok", false)), "生产路径别墅构建成功（含小件 manifest 校验）")
    if bool(built.get("ok", false)):
        var placed: Dictionary = host.get_meta("villa_breakable_props", {})
        ok(int(placed.get("placed", 0)) >= 4,
            "生产建图实际摆上台面 %d 件（落面校验跳过 %d 点）" % [int(placed.get("placed", 0)), int(placed.get("skipped", 0))])
    print("[BREAKABLE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
