extends RefCounted
## 别墅可交互家具 + 可碎小件二期（villa_breakable_props 的续篇）。
##
## 别墅原生家具是早期导入的整场景，没有素材库的 catalog 底子——处理方式：
## **不改底子，附加物进场**。家具碰撞层 1（真家具），但在导航烘焙之后才进树
## （烘焙快照不含它，nav/动线/巡逻契约零改动）；靠墙放置用「墙面射线」现场找墙，
## 不依赖手写坐标精确性；台面候选用 prop_surfaces 的网格扫描（替代 surfaces 注册）。
##
## 家具数据 = vendored 的 catalog residential 包（纯 box 数据件，零模型依赖）；
## 可碎二期 = residential 的 box 杂物（pot/bowl/remote），经 BreakableProp 的
## parts 渲染路径，同样零模型。

const Kit = preload("res://scripts/props/catalog_kit.gd")
const Surfaces = preload("res://scripts/props/prop_surfaces.gd")
const PACK := "res://data/props_catalog/residential.json"

## 家具候选：seed 给 evidence 行下标或显式坐标；每个候选在种子点四周试四个方向，
## 墙面射线找到墙 → 贴墙放，找不到/被占 → 跳过（宁少摆不挡路）。
const FURNITURE := [
    {"kind": "nightstand", "ev": 0, "stashes": [
        {"motion": "drawer", "index": 0, "kind": "ammo", "label": "备用弹匣", "amount": 1, "slot": [0, 0, 0.06]}]},
    {"kind": "nightstand", "ev": 1, "stashes": [
        {"motion": "drawer", "index": 0, "kind": "ammo", "label": "备用弹匣", "amount": 1, "slot": [0, 0, 0.06]}]},
    {"kind": "dresser", "ev": 1, "stashes": [
        {"motion": "drawer", "index": 2, "kind": "ammo", "label": "备用弹匣", "amount": 1, "slot": [0, 0, 0.06]},
        {"motion": "drawer", "index": 4, "kind": "flavor", "label": "一叠旧信", "slot": [0, 0, 0.05]}]},
    {"kind": "wardrobe", "ev": 1, "stashes": []},
    {"kind": "fridge", "ev": 2, "stashes": [
        {"motion": "door", "index": 0, "kind": "ammo", "label": "冷柜里的弹药盒", "amount": 1, "slot": [0, 0.9, 0.16]}]},
    {"kind": "kitchen_counter", "seed": [-5.6, 3.4], "stashes": []},
]

## 可碎二期用的 box 杂物（residential 包 tier=breakable 的三件）
const BREAKABLE_KINDS := ["pot", "bowl", "remote"]
const BREAKABLE_WAVE2 := 12


static func apply(root: Node3D) -> Dictionary:
    var kinds := Kit.load_pack(PACK)
    if kinds.is_empty():
        return {"ok": false, "error": "residential_pack_invalid"}
    var spec: Dictionary = root.get_meta("villa_mission_spec")
    var exclude: Array = _anchor_points(root, spec)
    var space := root.get_world_3d().direct_space_state

    # --- 家具：贴墙候选逐个试 ---
    # 占位检测坑（2026-10-29 实证）：同一批同帧建体，物理占用查询读不到刚建好的
    # 家具（过期形状），五斗柜和衣柜叠进了同一个墙位。同批互斥走数据表，不靠物理。
    var furniture_at: Array = []
    var furniture := 0
    for cand: Dictionary in FURNITURE:
        var entry: Dictionary = kinds.get(String(cand["kind"]), {})
        if entry.is_empty():
            continue
        var seeds: Array = _seed_points(spec, cand)
        var placed := false
        for seed_at: Vector3 in seeds:
            if _try_place_furniture(root, space, entry, String(cand["kind"]), seed_at, cand.get("stashes", []), exclude, furniture_at):
                furniture += 1
                placed = true
                break
        if not placed:
            pass          # 候选落空是正常路径（墙面不在预想方向），不做兜底
    # 家具本体也算占位点：后续台面候选避开它们
    for n in root.get_children():
        if n is InteractiveProp:
            exclude.append((n as Node3D).global_position)
        elif n is BreakableProp:
            # 一期小件（villa_breakable_props 摆的）也是台面上的既成事实
            exclude.append((n as Node3D).global_position)

    # --- 可碎二期：表面发现 → 摆 box 杂物 ---
    var bounds := _surface_bounds(root, spec)
    var found: Array = Surfaces.discover(space, bounds, Surfaces.villa_bands(), exclude)
    var wave2 := 0
    var wave2_at: Array = []
    var rng := RandomNumberGenerator.new()
    rng.seed = 20261027
    var i := 0
    for at_v: Dictionary in found:
        if wave2 >= BREAKABLE_WAVE2:
            break
        var kind: String = BREAKABLE_KINDS[i % BREAKABLE_KINDS.size()]
        var entry: Dictionary = kinds.get(kind, {})
        i += 1
        if entry.is_empty():
            continue
        var surface_y := float(at_v["y"])
        var half_w := float(entry.get("size", [0.2, 0.15, 0.2])[0]) * 0.5
        # 落点校验：随机抖动会把小件推出桌沿（刚体开局坠落）/挤进墙里——
        # 抖动后必须仍在同一块台面上且四周有余量，不行就退回原点，再不行就弃。
        var at: Vector3 = at_v.pos + Vector3(rng.randf_range(-0.14, 0.14), 0.0, rng.randf_range(-0.14, 0.14))
        if not _rests_on(space, surface_y, at, half_w):
            at = at_v.pos
            if not _rests_on(space, surface_y, at, half_w):
                continue
        var entry_data := {
            "id": kind + "_w2", "parts": entry.get("parts", []),
            "size": entry.get("size", [0.2, 0.15, 0.2]), "hp": float(entry.get("hp", 2)),
            "material": _material_kind(entry),
        }
        var prop := BreakableProp.create(root, entry_data, at)
        if prop != null:
            wave2 += 1
            wave2_at.append(at)
    return {"ok": true, "furniture": furniture, "breakables2": wave2, "surfaces": found.size(), "furniture_at": furniture_at}


## 落点两查：①**五点支撑**——中心 + 四向外沿点（半宽+6cm）都必须落在同一块台面上
## （只查中心挡不住「重心在板上、箱体悬出板沿」的翻落件）；②物件半高处四向墙距
## > 半宽 + 0.06（没塞进墙里）。宁弃不歪。
static func _rests_on(space: PhysicsDirectSpaceState3D, surface_y: float, at: Vector3, half_w: float) -> bool:
    var edge := half_w + 0.06
    for off: Vector3 in [Vector3.ZERO, Vector3(edge, 0, 0), Vector3(-edge, 0, 0), Vector3(0, 0, edge), Vector3(0, 0, -edge)]:
        var from := at + off + Vector3.UP * 0.4
        var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.8, 1 | 4)
        var hit := space.intersect_ray(q)
        if hit.is_empty() or absf((hit["position"] as Vector3).y - surface_y) > 0.06:
            return false
    var mid := at + Vector3.UP * 0.09
    for dir_v: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
        var wq := PhysicsRayQueryParameters3D.create(mid, mid + dir_v * 1.2, 1)
        var wh := space.intersect_ray(wq)
        if not wh.is_empty() and ((wh["position"] as Vector3) - mid).length() < half_w + 0.06:
            return false
    return true


## 家具尝试：从种子点四个方向找 2.4m 内的墙 → 贴墙 + 朝外；被占/靠门太近/离同批家具太近则弃
static func _try_place_furniture(root: Node3D, space: PhysicsDirectSpaceState3D, entry: Dictionary, kind: String, seed_at: Vector3, stashes: Array, exclude: Array, batch_at: Array) -> bool:
    var size := Kit.collision_size(entry)
    for dir_v: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
        var q := PhysicsRayQueryParameters3D.create(seed_at + Vector3.UP * 0.5, seed_at + dir_v * 2.4, 1 | 4)
        var hit := space.intersect_ray(q)
        if hit.is_empty():
            continue
        var normal: Vector3 = hit["normal"]
        if absf(normal.y) > 0.35:
            continue                      # 不是竖直墙
        var fy := _floor_y(space, seed_at)
        if is_inf(fy):
            continue
        # 家具只许站在故事楼层主地坪（与 Surfaces.villa_bands 同源 + B1 下沉设备间）。
        # 台阶中平台/固定台面都能过楼板厚度校验，但楼梯平台摆衣柜既难看又可能堵路。
        var on_story := false
        for band_y: float in [-2.0, -3.2, 0.0, 3.4]:
            if absf(fy - band_y) < 0.15:
                on_story = true
                break
        if not on_story:
            continue
        # 家具正面是本地 +Z（抽屉/门都在 Z 面），贴墙留缝按**深度**算半厚；
        # 曾用 max(宽,深) 把浅家具整体推离墙 0.3m（悬空柜）。
        var at: Vector3 = (hit["position"] as Vector3) + normal * (size.z * 0.5 + 0.03)
        at.y = fy
        var yaw := atan2(normal.x, normal.z)   # 家具正面 +Z 朝墙外
        # 门口/通道占用胶囊：半径必须 ≤ 家具半深（贴墙后中心离墙只有半深+0.03），
        # 否则胶囊打到家具自己背后的墙，所有贴墙候选全被自家墙否掉
        var cap := CapsuleShape3D.new()
        cap.radius = minf(0.34, size.z * 0.5)
        cap.height = 1.7
        var cq := PhysicsShapeQueryParameters3D.new()
        cq.shape = cap
        cq.collision_mask = 1 | 4
        cq.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.9)
        if not space.intersect_shape(cq, 1).is_empty():
            continue                      # 门口/通道被占：换方向
        var blocked := false
        for e: Variant in exclude:
            var p: Vector3 = e if e is Vector3 else Vector3(e[0], e[1], e[2])
            if Vector2(at.x - p.x, at.z - p.z).length() < 1.1:
                blocked = true
                break
        if blocked:
            continue
        if _too_close_in_batch(at, batch_at):
            continue                      # 同批家具占位互斥（同帧物理查询读不到彼此）
        InteractiveProp.create(root, entry, at, rad_to_deg(yaw), kind, stashes)
        batch_at.append(at)
        return true
    return false


## 同批家具数据级互斥：1.2m 内视为同一墙位（衣柜深 1.2、五斗柜宽 1.0，贴着摆必然穿模）
static func _too_close_in_batch(at: Vector3, batch_at: Array) -> bool:
    for p: Variant in batch_at:
        if Vector2(at.x - p.x, at.z - p.z).length() < 1.2:
            return true
    return false


## 种子点脚下找地板（家具必须落在真实地板上，悬空候选弃掉）。返回地板 y，找不到 = INF
static func _floor_y(space: PhysicsDirectSpaceState3D, seed_at: Vector3) -> float:
    var from := seed_at + Vector3.UP * 1.4
    var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1 | 4)
    var hit := space.intersect_ray(q)
    if hit.is_empty() or absf((hit["normal"] as Vector3).y) < 0.9:
        return INF
    var fy := (hit["position"] as Vector3).y
    # 楼板厚度校验：射线打到 0.3m 内还有下一层 = 这里是原生固定家具的台面/矮凳顶，
    # 不是地板（厨柜曾被摆上 0.8m 高的固定台面）。真楼板下方至少 0.3m 无物或直落岩层。
    var q2 := PhysicsRayQueryParameters3D.create(Vector3(from.x, fy - 0.05, from.z), Vector3(from.x, fy - 0.35, from.z), 1 | 4)
    if not space.intersect_ray(q2).is_empty():
        return INF
    return fy


## 候选种子：ev 下标 → 物证位置旁 1.2m 的四向点；显式 seed 坐标同理
static func _seed_points(spec: Dictionary, cand: Dictionary) -> Array:
    var out: Array = []
    var base := Vector3.INF
    if cand.has("ev"):
        var rows: Array = spec.get("evidence", [])
        var idx := int(cand["ev"])
        if idx < rows.size():
            var at: Array = rows[idx].get("position", [])
            if at.size() >= 3:
                base = Vector3(float(at[0]), float(at[1]), float(at[2]))
    elif cand.has("seed"):
        var s: Array = cand["seed"]
        base = Vector3(float(s[0]), 0.0, float(s[1]))
    if base == Vector3.INF:
        return out
    for off in [Vector3(1.2, 0, 0), Vector3(-1.2, 0, 0), Vector3(0, 0, 1.2), Vector3(0, 0, -1.2)]:
        out.append(base + off)
    return out


## 排除点：物证/守点/装置/进场锚 + 门框线（portals 起点）——家具和小件都不许压这些
static func _anchor_points(root: Node3D, spec: Dictionary) -> Array:
    var out: Array = []
    for row: Dictionary in spec.get("evidence", []):
        var at: Array = row.get("position", [])
        if at.size() >= 3:
            out.append(Vector3(float(at[0]), float(at[1]), float(at[2])))
    for key in ["hold", "charge", "entry", "exit", "buddy"]:
        var id := String(spec.get(key, ""))
        var mission: Dictionary = root.get_meta("villa_mission", {})
        var definition: Variant = mission.get("definition")
        if id != "" and definition != null and definition.anchors.has(id):
            var at: Vector3 = preload("res://scripts/world/level_definition.gd").vec3(definition.anchors[id].position)
            out.append(at)
    var mission2: Dictionary = root.get_meta("villa_mission", {})
    var def2: Variant = mission2.get("definition")
    if def2 != null:
        for pid in def2.portals:
            var start: Variant = def2.portals[pid].get("start")
            if start is Vector3:
                out.append(start)
            elif start is Array and (start as Array).size() >= 3:
                var a: Array = start
                out.append(Vector3(float(a[0]), float(a[1]), float(a[2])))
    return out


## 表面扫描范围：任务锚点们的水平 AABB 内收 0.5m（外墙附近没有台面也不浪费射线）
static func _surface_bounds(root: Node3D, spec: Dictionary) -> AABB:
    var pts: Array = _anchor_points(root, spec)
    var lo := Vector3(1e9, 0, 1e9)
    var hi := Vector3(-1e9, 0, -1e9)
    for p: Vector3 in pts:
        lo.x = minf(lo.x, p.x)
        lo.z = minf(lo.z, p.z)
        hi.x = maxf(hi.x, p.x)
        hi.z = maxf(hi.z, p.z)
    lo += Vector3(-0.5, 0, -0.5)
    hi += Vector3(0.5, 0, 0.5)
    return AABB(Vector3(lo.x, -3, lo.z), Vector3(hi.x - lo.x, 10, hi.z - lo.z))


## catalog 材质名 → cqb 碎裂音色（glass 族/金属族/其余按陶瓷算）
static func _material_kind(entry: Dictionary) -> String:
    var mats := ""
    for part: Dictionary in entry.get("parts", []):
        mats += str(part.get("mat", "")) + ","
    if mats.contains("glass") or mats.contains("mirror"):
        return "glass"
    if mats.contains("metal") or mats.contains("steel") or mats.contains("grey_steel"):
        return "metal"
    return "ceramic"
