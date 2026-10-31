extends RefCounted
## 别墅可破坏小件布景：素材库 tier=breakable 的 vendored 模型摆上台面。
##
## 供应商纪律与 mall_reset 同款：模型字节级拷贝 + source-manifest.json sha256，
## 进图强校验，不符就报错（不静默跳过——少了碗是小事，来源对不上是大事）。
## 摆点来自 data/levels/villa_breakable_props.json 的 spots（xz 候选）＋任务书
## evidence/approach 锚点旁的自动候选；每个点从 (y+1.2) 向下打射线落面（mask 1|4），
## 落不到水平面就跳过该点——宁少摆，不悬空不穿模。
## 碰撞层 128（掉落枪同款）：弹道打得着、nav 看不见、玩家不绊脚。

const DATA := "res://data/levels/villa_breakable_props.json"
const MANIFEST := "res://assets/environment/villa_props_reused/source-manifest.json"
const MAX_PLACED := 10

static func apply(root: Node3D) -> Dictionary:
    var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
    if not manifest is Dictionary or not manifest.has("files"):
        return {"ok": false, "error": "breakable_manifest_missing"}
    for row: Dictionary in manifest.files:
        var path := "res://" + String(row["path"])
        if OS.has_feature("editor"):
            # 工程源态：原始 gltf 在磁盘上，强校验 sha256 防篡改。
            if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != String(row["sha256"]):
                return {"ok": false, "error": "breakable_source_hash_mismatch: " + String(row["path"])}
        elif not ResourceLoader.exists(path):
            # 导出包：原始 gltf 不进 pck（res://*.gltf 重映射为导入产物，FileAccess 看
            # 不到它，sha256 必不匹配）——在场校验只能走重映射感知的 ResourceLoader。
            return {"ok": false, "error": "breakable_source_missing: " + String(row["path"])}
    var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
    if not data is Dictionary or not data.has("props") or not data.has("spots"):
        return {"ok": false, "error": "breakable_data_invalid"}
    var catalog: Dictionary = {}
    for entry: Dictionary in data.props:
        catalog[String(entry["id"])] = entry
    var space := root.get_world_3d().direct_space_state
    # 停电档的应急台灯是后加的固定摆位（villa_blackout），先来的小件别跟灯叠在同一点
    var lamps: Array = []
    if root.has_meta("villa_blackout"):
        lamps = (root.get_meta("villa_blackout") as Dictionary).get("lamps", [])
    var placed: Array = []
    var placed_count := 0
    var skipped := 0
    for spot: Dictionary in _candidate_spots(root, data.spots):
        if placed_count >= MAX_PLACED:
            break
        var entry: Dictionary = catalog.get(String(spot["prop"]), {})
        if entry.is_empty():
            skipped += 1
            continue
        var at := _settle_on_surface(space, spot["at"])
        if at == Vector3.INF:
            skipped += 1
            continue
        if _too_close(at, placed, 0.35) or _too_close(at, lamps, 0.6):
            skipped += 1
            continue
        var prop := BreakableProp.create(root, entry, at)
        if prop == null:
            skipped += 1
            continue
        placed.append(at)
        placed_count += 1
    return {"ok": true, "placed": placed_count, "skipped": skipped, "positions": placed}


## 已摆点防重叠：同批候选（物证环绕 + JSON 摆点）可能落到同一张桌子的同一点，
## 0.35m 内直接跳过（宁少摆，不叠罗汉）。
static func _too_close(at: Vector3, taken: Array, radius: float) -> bool:
    for t: Variant in taken:
        var p: Vector3 = t if t is Vector3 else Vector3(t[0], t[1], t[2])
        if Vector2(at.x - p.x, at.z - p.z).length() < radius:
            return true
    return false


## 物证锚点旁的自动候选排前面（物证 position 本来就长在桌面上，命中率最高），
## JSON 摆点垫后——MAX_PLACED 截断时先喂最容易落上的。
static func _candidate_spots(root: Node3D, spots: Array) -> Array:
    var out: Array = []
    if not root.has_meta("villa_mission_spec"):
        return spots
    var spec: Dictionary = root.get_meta("villa_mission_spec")
    for row: Dictionary in spec.evidence:
        var at: Array = row.get("position", [])
        if at.size() < 3:
            continue
        # 环绕物证点摆：不压住物证本身的交互射线，只当"同桌上还有点别的东西"
        for off in [[0.42, 0.0, 0.2], [-0.36, 0.0, 0.34], [0.12, 0.0, -0.46]]:
            out.append({"at": [at[0] + off[0], at[1], at[2] + off[2]], "prop": _cycle_prop(out.size())})
    for s in spots:
        out.append(s)
    return out


## 物证旁的自动候选按目录顺序取件（比随缘更像有人摆过桌子）
static func _cycle_prop(i: int) -> String:
    var order := ["mug_stoneware_real", "drinking_tumbler_real", "teapot_ceramic_real",
        "dinner_plate_real", "utensil_crock_real", "glass_carafe_real"]
    return order[i % order.size()]


## 从 at.y+1.2 向下找水平台面：命中点法线朝上、且落差 ≤1.55m（候选点按桌面高度书写，
## 落到 2m 下的地板说明这里根本没有台子——跳过，宁少摆不穿模）。
const SETTLE_DROP := 1.55

static func _settle_on_surface(space: PhysicsDirectSpaceState3D, at: Array) -> Vector3:
    var from := Vector3(float(at[0]), float(at[1]) + 1.2, float(at[2]))
    var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.2, 1 | 4)
    var hit := space.intersect_ray(q)
    if hit.is_empty():
        return Vector3.INF
    var normal: Vector3 = hit["normal"]
    if normal.dot(Vector3.UP) < 0.92:
        return Vector3.INF          # 斜面/墙裙不算台面
    if from.y - (hit["position"] as Vector3).y > SETTLE_DROP:
        return Vector3.INF          # 下方是地板不是台面
    return hit["position"] + Vector3(0.0, 0.005, 0.0)
