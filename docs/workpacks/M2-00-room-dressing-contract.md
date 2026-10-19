# [WP M2-00] 房间装配契约与装配器

- **目标**：任何房间的家具/道具/灯具插座/新增锚点都用 **一份 JSON + glTF 资产** 描述，由统一装配器放进整图；装配后 M1 全量路线测试仍 0 失败。这是 M2-02/03/04 的地基。
- **环境**：🟦 沙箱即可。
- **依赖**：M1（PR #17 分支）。
- **拥有文件**：
  - `scripts/world/villa_m2/room_dresser.gd`（新）
  - `data/levels/villa_m2/schema/dressing.schema.md`（新，字段说明）
  - `data/levels/villa_m2/dressing/_example.json`（新，示例，不被装配）
  - `tests/villa_m2/verify_dressing.gd/.tscn`（新，契约单测）
  - `scripts/world/villa_full_builder.gd`：**只允许**在 `create()` 末尾加一处钩子
  - `tests/villa_m1/verify_villa_full.gd`：**只允许**加 `M2_DRESS=1` 开关
- **只读输入**：`data/levels/villa_full_m1.json`（rooms/portals/doors/anchors）、`scripts/world/level_definition.gd`、`scripts/world/furniture_kit.gd`、`assets/environment/villa_living/manifest.json`（manifest 格式参照）。
- **不做**：不做任何具体房间的家具（那是 02/03/04）；不改结构/门；不做灯光数值（M2-06）。

## 1. 数据格式 `data/levels/villa_m2/dressing/<room_id>.json`

文件名 = 房间 id（如 `upper.master.json`）。一个房间一个文件，一个文件只属于一个工作包。下例中 `//` 注释仅为说明，真实 JSON 不能写注释。

```json
{
  "version": 1,
  "room": "upper.master",
  "owner_wp": "M2-03",
  "status": "kit",                       // kit=程序化占位 | asset=正式 glTF | final=已验收
  "props": [
    {
      "id": "m2.master.bed",             // 全局唯一，前缀 m2.<房间短名>.
      "asset": "res://assets/environment/villa_m2/upper_master/bed_king.gltf",
      "kit": null,                       // 没有 glTF 时用 furniture_kit 占位：{"type":"box","size":[2.0,0.55,2.1],"material":"VL_FabricOat"}
      "position": [-5.2, 3.4, 1.0],      // 世界坐标，脚底（模型原点在底面中心）
      "yaw_degrees": 90,
      "collision": [                     // 局部坐标盒子列表；空数组=无碰撞（纯装饰）
        {"center": [0, 0.28, 0], "size": [2.0, 0.56, 2.1], "surf": "fabric"}
      ],
      "blocks_nav": true,                // true → 碰撞放 layer 1，导航烘焙会绕开
      "cover": "low",                    // none|low|high：仅供 AI 掩体候选参考，不自动成为锚点
      "light_socket": null,              // 灯具可写 "m2.master.lamp_l"，M2-06 在此挂光源
      "tags": ["bed"]
    }
  ],
  "keep_clear": [                        // 额外净空（门扇扫掠/通道/射界），装配器会检查 props 碰撞不与之相交
    {"id": "m2.master.walkway", "center": [-3.0, 4.4, 0.0], "size": [1.0, 2.0, 3.0], "why": "门到床尾的主通道 ≥0.9m"}
  ],
  "anchors": [                           // 新增行为锚点（旧 m1.* 锚点不能删、不能挪进家具里）
    {"id": "m2.master.bedside_cover", "position": [-6.6, 3.4, 2.4], "role": "cover", "facing": [1, 0, 0], "purpose": "床侧低掩体"}
  ],
  "notes": "设计意图、CQB 视线说明"
}
```

规则（装配器强制检查，违反即构建失败）：
1. `room` 存在；所有 prop 的 **碰撞盒 XZ 投影** 在房间 bounds 内（容差 0.02 m）；y 在楼层地面 ±0.05 m 起算。
2. 每个门洞（portal）两侧各自动生成 **净空盒**：宽 = 门洞宽 + 0.2 m，深 1.0 m，高 2.0 m；有门扇的门再加扫掠区（以铰链为圆心、半径=门宽的四分之一圆，按 `open_sign` 方向，用外接盒近似）。prop 碰撞与净空盒相交 → 失败。
3. `keep_clear` 同上检查。
4. 所有 `m1.*` 锚点及新增锚点：以锚点为脚底的胶囊（半径 0.35、高 1.8）不得与 prop 碰撞相交。
5. id 全局唯一（跨文件检查）；`asset` 路径存在且能 load；`kit` 与 `asset` 二选一。
6. glTF 内所有材质名必须在材质库（M2-01）里；材质库还没合入时只警告不失败。

## 2. 装配器 `scripts/world/villa_m2/room_dresser.gd`（骨架，可直接起步）

```gdscript
extends RefCounted
## M2 房间装配器：读取 data/levels/villa_m2/dressing/*.json，校验后实例化到整图。
const DIR := "res://data/levels/villa_m2/dressing/"
const Definition = preload("res://scripts/world/level_definition.gd")

static func apply(sample: Dictionary, only_rooms: PackedStringArray = []) -> Dictionary:
    var def = sample.definition                     # LevelDefinition（按实际字段名调整：rooms/portals 为 id→Dictionary）
    var root: Node3D = Node3D.new()
    root.name = "M2Dressing"
    sample.root.add_child(root)
    var errors: Array[String] = []
    var seen := {}
    var report := {"rooms": 0, "props": 0, "colliders": 0, "anchors": 0}
    for file in DirAccess.get_files_at(DIR):
        if not file.ends_with(".json") or file.begins_with("_"):
            continue
        var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
        if data == null or data.get("version") != 1:
            errors.append(file + ": bad json/version"); continue
        var room_id: String = data.room
        if not only_rooms.is_empty() and not room_id in only_rooms:
            continue
        if not def.rooms.has(room_id):
            errors.append(file + ": unknown room " + room_id); continue
        var room: Dictionary = def.rooms[room_id]
        var group := Node3D.new(); group.name = room_id.replace(".", "_")
        group.set_meta("room", room_id)                 # occlusion.gd / 声音区域按 room 元数据归组
        root.add_child(group)
        var clear_boxes: Array[AABB] = _portal_clearance(def, room_id) + _keep_clear(data.get("keep_clear", []))
        for p in data.props:
            if seen.has(p.id): errors.append("dup id " + p.id); continue
            seen[p.id] = true
            var node := _instance(p, errors)
            if node == null: continue
            node.name = String(p.id).replace(".", "_")
            node.position = Definition.vec3(p.position)
            node.rotation.y = deg_to_rad(float(p.get("yaw_degrees", 0)))
            node.set_meta("source_id", p.id)
            if p.get("light_socket") != null: node.set_meta("light_socket", p.light_socket)
            group.add_child(node)
            for c in p.get("collision", []):
                var world_box := _world_box(node, c)
                if not _inside_room_xz(world_box, room.bounds):
                    errors.append(p.id + ": collision outside room bounds")
                for clear in clear_boxes:
                    if world_box.intersects(clear):
                        errors.append(p.id + ": collision blocks clearance"); break
                _add_collider(node, c, bool(p.get("blocks_nav", true)))
                report.colliders += 1
            report.props += 1
        for a in data.get("anchors", []):
            # 与 sample 中已有锚点同格式追加；具体容器名以 villa_full_builder 为准
            report.anchors += 1
        report.rooms += 1
    # TODO：锚点胶囊 vs 家具碰撞检查（用 PhysicsServer intersect_shape，需在 add_child 后等 1 physics frame）
    return {"ok": errors.is_empty(), "errors": errors, "report": report, "root": root}

static func _instance(p: Dictionary, errors: Array[String]) -> Node3D:
    if p.get("asset") != null:
        var scene: PackedScene = load(p.asset)
        if scene == null: errors.append(p.id + ": missing asset " + p.asset); return null
        return scene.instantiate()
    if p.get("kit") != null:
        var mi := MeshInstance3D.new()
        var box := BoxMesh.new(); box.size = Definition.vec3(p.kit.size)
        mi.mesh = box; mi.position.y = box.size.y * 0.5
        var holder := Node3D.new(); holder.add_child(mi)
        return holder                                   # 材质由 M2-01 材质库按 p.kit.material 赋值
    errors.append(p.id + ": neither asset nor kit"); return null

static func _add_collider(node: Node3D, c: Dictionary, blocks_nav: bool) -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1 if blocks_nav else 0       # layer 1 = 世界静态 + 导航源
    body.collision_mask = 0
    body.set_meta("surf", c.get("surf", "wood"))
    var shape := CollisionShape3D.new(); var box := BoxShape3D.new()
    box.size = Definition.vec3(c.size); shape.shape = box
    shape.position = Definition.vec3(c.center)
    body.add_child(shape); node.add_child(body)

static func _world_box(node: Node3D, c: Dictionary) -> AABB:
    var xf := Transform3D(Basis(Vector3.UP, node.rotation.y), node.position)
    var local := AABB(Definition.vec3(c.center) - Definition.vec3(c.size) * .5, Definition.vec3(c.size))
    return xf * local

static func _inside_room_xz(b: AABB, bounds: Array) -> bool:
    const T := 0.02
    return b.position.x >= bounds[0] - T and b.end.x <= bounds[1] + T and b.position.z >= bounds[2] - T and b.end.z <= bounds[3] + T

static func _portal_clearance(def, room_id: String) -> Array[AABB]:
    var out: Array[AABB] = []
    for pid in def.portals:
        var p: Dictionary = def.portals[pid]
        if p.from != room_id and p.to != room_id: continue
        var a := Definition.vec3(p.start); var b := Definition.vec3(p.end)
        var mid := (a + b) * .5; var along := (b - a).normalized(); var normal := Vector3(-along.z, 0, along.x)
        var half_w := a.distance_to(b) * .5 + .1
        for side in [-1.0, 1.0]:
            var c := mid + normal * side * .5 + Vector3.UP * 1.0
            var ext := (along.abs() * half_w + normal.abs() * .5 + Vector3.UP * 1.0)
            out.append(AABB(c - ext, ext * 2.0))
    # TODO：有门扇的门追加扫掠盒（读 def.doors / spec.doors 的 hinge、width、open_sign）
    return out

static func _keep_clear(rows: Array) -> Array[AABB]:
    var out: Array[AABB] = []
    for r in rows:
        var s := Definition.vec3(r.size); out.append(AABB(Definition.vec3(r.center) - s * .5, s))
    return out
```

## 3. 接入整图（唯一允许改的两处）

`scripts/world/villa_full_builder.gd` 的 `create()` 在 `return` 之前：
```gdscript
if OS.get_environment("M2_DRESS") == "1" or ProjectSettings.get_setting("villa/m2_dress", false):
    var dressed: Dictionary = RoomDresser.apply(sample)
    if not dressed.ok:
        return _fail("m2_dressing: " + "; ".join(dressed.errors))
    sample["m2_dressing"] = dressed
```
（顶部加 `const RoomDresser = preload("res://scripts/world/villa_m2/room_dresser.gd")`。默认关闭，等 M2-02/03/04 首批合入后由集成者改为默认开启。）

`tests/villa_m1/verify_villa_full.gd`：不需要改逻辑——装配在 `create()` 里、早于 `bake()`，所以 `M2_DRESS=1` 时导航自然绕开家具。只在开头 `print("[M1] M2_DRESS=", OS.get_environment("M2_DRESS"))` 便于日志区分。

## 4. 契约单测 `tests/villa_m2/verify_dressing.gd`

至少覆盖（每项一个 `_ok(cond, msg)`，退出码=失败数，风格照抄 verify_villa_full.gd）：
1. `_example.json` 复制到临时目录作为正例 → ok。
2. 反例（运行时构造 Dictionary，不入仓）：家具压门洞 → 报 `blocks clearance`；越出房间 → `outside room bounds`；重复 id → `dup id`；asset 路径不存在 → `missing asset`。
3. 装配后节点带 `room` / `source_id` 元数据；`blocks_nav=false` 的碰撞 layer = 0。

## 5. 验收

| # | 命令 | 通过标准 |
| --- | --- | --- |
| 1 | `$G --headless --path . res://tests/villa_m2/verify_dressing.tscn` | 0 failed；4 类反例都被拒绝 |
| 2 | `$G --headless --path . res://tests/villa_m1/verify_villa_full.tscn` | 704/0（默认关闭装配，证明零影响） |
| 3 | `M2_DRESS=1` 同上，dressing 目录放一个 `kit` 占位示例房间（如书房 3 个盒子） | 704/0 仍通过 |

## 6. 交付
上列文件 + `docs/qa/m2-00/README.md`（命令、结果、反例清单）。完成后在索引 PR 评论"M2-00 可用"，M2-02/03/04 即可开工。

## 风险
- `sample.definition` 的实际字段名以 `level_definition.gd` 为准（`rooms`/`portals` 是否为 id→Dictionary 先 print 一次确认）。
- 二楼房间地面 y=3.4；家具 `position.y` 写错会悬空——单测加 "prop 底面 y 与楼层地面差 < 0.05"。
