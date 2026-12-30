class_name SiteLevelProps
extends Node3D
## site 关卡摆件构建器：读 props.json 的记录，用摆件库（addons/asset_library 的 PropCatalog）
## 实例化全部摆件。移植自 procedural-city 预览工程的 site_props.gd，口径保持一致：
##   - 世界位置 / 朝向由 props.json 直接给出（桌面小物件也是世界坐标），这里不做任何布局运算。
##   - tier 的碰撞 / 交互由 PropCatalog.create 内部按摆件库契约分发，本文件不另设层：
##     fixed → 静态体（层 1）+ PropInteract 注册；pushable → 刚体（层 1，玩家推动走
##     PropInteract.push_from_slide）；breakable → 静态体（层 1）；pickup → 层 16（投掷物 / 物证）；
##     decor → 纯视觉或静态体（层 1）。与 CQB 碰撞层表（1 静态 / 家具、16 投掷物 / 物证）一致。
##   - factory 可替换（游戏层要换摆件来源时注入），默认走 PropCatalog.create。

signal prop_created(node: Node3D, record: Dictionary)

## 为空 = 摆件库默认灰盒材质；风格层传入同名键字典整体替换。
@export var materials: Dictionary = {}
## (kind: String, params: Dictionary, materials: Dictionary) -> Node3D。默认走 PropCatalog.create。
var factory: Callable = Callable()
var by_id: Dictionary = {}  # props.json 的 id → 节点

## 建全部摆件（重复调用先清旧子节点）。返回 {total, failed, <tier>: n, ...}。
func build(data: Dictionary) -> Dictionary:
    for c in get_children():
        c.free()
    by_id.clear()
    var counts := {"total": 0, "failed": 0}
    for rec in data.get("props", []):
        var node: Node3D = factory.call(rec.kind, rec.get("params", {}), materials) if factory.is_valid() \
            else PropCatalog.create(rec.kind, rec.get("params", {}), materials)
        if node == null:
            counts.failed += 1
            continue
        node.name = String(rec.id).replace(".", "_")
        node.position = Vector3(rec.position[0], rec.position[1], rec.position[2])
        node.rotation.y = deg_to_rad(float(rec.yaw_deg))
        node.set_meta(&"site_prop_id", rec.id)
        node.set_meta(&"site_room", rec.room)
        add_child(node)
        by_id[rec.id] = node
        counts.total += 1
        counts[rec.tier] = counts.get(rec.tier, 0) + 1
        prop_created.emit(node, rec)
    return counts
