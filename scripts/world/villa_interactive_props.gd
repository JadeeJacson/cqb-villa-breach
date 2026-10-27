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
    var furniture := 0
    for cand: Dictionary in FURNITURE:
        var entry: Dictionary = kinds.get(String(cand["kind"]), {})
        if entry.is_empty():
            continue
        var seeds: Array = _seed_points(spec, cand)
        var placed := false
        for seed_at: Vector3 in seeds:
            if _try_place_furniture(root, space, entry, String(cand["kind"]), seed_at, cand.get("stashes", []), exclude):
                furniture += 1
                placed = true
                break
        if not placed:
            pass          # 候选落空是正常路径（墙面不在预想方向），不做兜底
    # 家具本体也算占位点：后续台面候选避开它们
    for n in root.get_children():
        if n is InteractiveProp:
            exclude.append((n as Node3D).global_position)

    # --- 可碎二期：表面发现 → 摆 box 杂物 ---
    var bounds := _surface_bounds(root, spec)
    var found: Array = Surfaces.discover(space, bounds, Surfaces.villa_bands(), exclude)
    var wave2 := 0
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
        var jitter := Vector3(rng.randf_range(-0.14, 0.14), 0.0, rng.randf_range(-0.14, 0.14))
        var entry_data := {
            "id": kind + "_w2", "parts": entry.get("parts", []),
            "size": entry.get("size", [0.2, 0.15, 0.2]), "hp": float(entry.get("hp", 2)),
            "material": _material_kind(entry),
        }
        var prop := BreakableProp.create(root, entry_data, at_v.pos + jitter)
        if prop != null:
            wave2 += 1
    return {"ok": true, "furniture": furniture, "breakables2": wave2, "surfaces": found.size()}


## 家具尝试：从种子点四个方向找 2.4m 内的墙 → 贴墙 + 朝外；被占/靠门太近则弃
static func _try_place_furniture(root: Node3D, space: PhysicsDirectSpaceState3D, entry: Dictionary, kind: String, seed_at: Vector3, stashes: Array, exclude: Array) -> bool:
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
        var at: Vector3 = (hit["position"] as Vector3) + normal * (maxf(size.x, size.z) * 0.5 + 0.03)
        at.y = fy
        var yaw := atan2(normal.x, normal.z)   # 家具正面 +Z 朝墙外
        var cap := CapsuleShape3D.new()
        cap.radius = 0.34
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
        InteractiveProp.create(root, entry, at, rad_to_deg(yaw), kind, stashes)
        return true
    return false


## 种子点脚下找地板（家具必须落在真实地板上，悬空候选弃掉）。返回地板 y，找不到 = INF
static func _floor_y(space: PhysicsDirectSpaceState3D, seed_at: Vector3) -> float:
    var from := seed_at + Vector3.UP * 1.4
    var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1 | 4)
    var hit := space.intersect_ray(q)
    if hit.is_empty() or absf((hit["normal"] as Vector3).y) < 0.9:
        return INF
    return (hit["position"] as Vector3).y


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
