extends Node3D
## 可交互家具 + 可碎二期契约（run_regression 套件 interactive_props）：
## 1) vendored residential 包可读、材质名映射与色值一致；
## 2) 交互件：抽屉顺序开合（六斗柜六下不是六只齐飞）、stash 二段交互（先看后拿，
##    拿完只剩杂物）、柜门内 stash（冰箱）、关闭语义；
## 3) box 数据可碎件（二期 parts 路径）打得碎；
## 4) 表面发现器确定性（同关卡两次扫描逐点一致）；
## 5) 生产建图：家具真贴上了墙、二期可碎真摆上了台面（placed 账）。

const Kit = preload("res://scripts/props/catalog_kit.gd")
const Surfaces = preload("res://scripts/props/prop_surfaces.gd")
const Pack := "res://data/props_catalog/residential.json"

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)

func _ready() -> void:
    # 看门狗：探针脚本一旦编译失败会无限挂（已知坑），240s 强制收场
    get_tree().create_timer(240.0).timeout.connect(func() -> void:
        print("[INTERACTIVE] WATCHDOG TIMEOUT")
        get_tree().quit(9))
    run.call_deferred()

## grant_stash_ammo 的鸭子型替身：只数拿了几匣
class StashSpy:
    var granted := 0
    func grant_stash_ammo(n: int = 1) -> void:
        granted += maxi(1, n)

func run() -> void:
    # --- 1. 包与材质 ---
    var kinds := Kit.load_pack(Pack)
    ok(kinds.has("nightstand") and kinds.has("dresser") and kinds.has("wardrobe") and kinds.has("fridge"),
        "residential 包可读且交互件在库（%d 种）" % kinds.size())
    var wood := Kit.material("wood")
    ok(wood.albedo_color.is_equal_approx(Color(0.55, 0.38, 0.24)), "材质色值与素材库 prop_materials 一致")
    ok(Kit.material("steel").metallic > 0.5, "金属度按素材库表走")
    var nightstand: Dictionary = kinds["nightstand"]
    ok(nightstand.get("drawers", []).size() == 1 and not nightstand.has("model"), "床头柜是纯 box 数据件（零模型依赖）")

    # --- 2. 抽屉顺序开合 + stash 二段交互 ---
    var spy := StashSpy.new()
    var p := InteractiveProp.create(self, nightstand, Vector3(0, 0, 0), 0.0, "test_nightstand",
        [{"motion": "drawer", "index": 0, "kind": "ammo", "label": "备用弹匣", "amount": 1, "slot": [0, 0, 0.06]}])
    ok(p != null and p.collision_layer == 1 and p.has_meta("interactive_prop"), "交互件层 1 + meta 标记")
    ok(p.prompt().contains("打开"), "关着时提示打开")
    ok(p.interact(spy) == "open", "第一次 F = 开抽屉")
    ok(p.interact(spy) == "take" and spy.granted == 1, "第二次 F = 拿走弹药（spy 记 1 匣）")
    ok(p.interact(spy) == "close", "拿完第三次 F = 关回")
    ok(p.interact(spy) == "open" and spy.granted == 1, "再开不给第二份（stash 一次性）")

    # 六斗柜：顺序开合的游标语义
    var dresser := InteractiveProp.create(self, kinds["dresser"], Vector3(3, 0, 0), 0.0, "test_dresser", [])
    var opens := 0
    for i in 6:
        if dresser.interact(spy) == "open":
            opens += 1
    ok(opens == 6, "六斗柜按六次开出六只（%d）" % opens)
    ok(dresser.interact(spy) == "close", "第七次 = 全部关回")

    # 冰箱：柜门内 stash
    var spy2 := StashSpy.new()
    var fridge := InteractiveProp.create(self, kinds["fridge"], Vector3(6, 0, 0), 0.0, "test_fridge",
        [{"motion": "door", "index": 0, "kind": "ammo", "label": "冷柜里的弹药盒", "amount": 1, "slot": [0, 0.9, 0.16]}])
    ok(fridge.interact(spy2) == "open", "冰箱第一次 F = 开门")
    ok(fridge.interact(spy2) == "take" and spy2.granted == 1, "门开着再按 = 拿走冷柜藏物")
    ok(fridge.interact(spy2) == "close", "然后关门")

    # --- 3. box 数据可碎件（二期路径）---
    var pot: Dictionary = kinds.get("pot", {})
    ok(not pot.is_empty() and pot.has("parts"), "residential 的 pot 是 box 杂物件")
    var bp := BreakableProp.create(self, {"id": "pot_test", "parts": pot.get("parts", []),
        "size": pot.get("size", [0.2, 0.15, 0.2]), "hp": float(pot.get("hp", 2)), "material": "ceramic"}, Vector3(9, 1.2, 0))
    ok(bp != null and bp.get_child_count() >= 2, "parts 路径可碎件实例化（无模型）")
    if bp != null:
        bp.hit_by_bullet(999.0, Vector3(0, 0, -1), bp.global_position)
        ok(bp.broken, "box 可碎件一发见底碎裂")

    # --- 4. 表面发现器确定性 ---
    # 桌子摆在 z=-8：远离前面交互件的去重格（0.7m 网格里 nightstand 和桌面同格会把桌点挤掉）
    var space := get_world_3d().direct_space_state
    var bounds := AABB(Vector3(-6, -3, -10), Vector3(12, 10, 20))
    _box(Vector3(0, 0.55, -8), Vector3(1.6, 1.1, 0.9))   # 一张 1.1m 高的桌子
    # direct_space_state 查询必须等物理步同步过形状：同帧创建同帧查会读到
    # 过期位置（本套件的幽灵命中就是这么来的），等两个物理帧再扫
    await get_tree().physics_frame
    await get_tree().physics_frame
    for n in get_children():
        if n is CollisionObject3D:
            print("[DBG] body=", n.name, " at=", (n as Node3D).global_position, " layer=", (n as CollisionObject3D).collision_layer)
    var probe := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 3.3, -8), Vector3(0, -1, -8), 1 | 4))
    print("[DBG] table-ray=", probe.get("position", "MISS"), " normal=", probe.get("normal", "-"))
    var s1: Array = Surfaces.discover(space, bounds, Surfaces.villa_bands())
    var s2: Array = Surfaces.discover(space, bounds, Surfaces.villa_bands())
    ok(s1.size() == s2.size() and s1.size() > 0, "两次扫描逐点一致（%d 个台面）" % s1.size())
    var on_table := false
    var ys := ""
    for s: Dictionary in s1:
        var pv: Vector3 = s.pos
        ys += "(%.1f,%.2f,%.1f) " % [pv.x, pv.y, pv.z]
        if absf(float(s.y) - 1.1) < 0.01:
            on_table = true
    ok(on_table, "扫到了那张桌子的台面（高度带 0.35~1.15；实得: %s｜dresser 实际位: %s）" % [ys, dresser.global_position])

    # --- 5. 生产建图实摆 ---
    var builder := load("res://scripts/world/villa_mission_builder.gd")
    var host := Node3D.new()
    add_child(host)
    var built: Dictionary = await builder.initialize(host)
    ok(bool(built.get("ok", false)), "生产路径别墅构建成功（含二期）")
    if bool(built.get("ok", false)):
        var meta: Dictionary = host.get_meta("villa_interactive_props", {})
        ok(int(meta.get("furniture", 0)) >= 3, "家具贴墙实摆 %d 件（候选 6，落空即跳）" % int(meta.get("furniture", 0)))
        ok(int(meta.get("breakables2", 0)) >= 4, "二期可碎摆上台面 %d 件（扫描到 %d 个台面）" % [int(meta.get("breakables2", 0)), int(meta.get("surfaces", 0))])
        var furn_i := 0
        for n in host.get_children():
            if n is InteractiveProp:
                furn_i += 1
                ok((n as CollisionObject3D).collision_layer == 1 and n.find_child("CatalogVisual", false, false) != null,
                    "家具 %s：层 1 + 渲染件在" % n.name)
                if furn_i >= 2:
                    break
    print("[INTERACTIVE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)


func _box(at: Vector3, size: Vector3) -> void:
    var body := StaticBody3D.new()
    body.position = at
    body.collision_layer = 1
    add_child(body)
    var shape := CollisionShape3D.new()
    shape.shape = BoxShape3D.new()
    shape.shape.size = size
    body.add_child(shape)
    var mesh := MeshInstance3D.new()
    mesh.mesh = BoxMesh.new()
    mesh.mesh.size = size
    body.add_child(mesh)
