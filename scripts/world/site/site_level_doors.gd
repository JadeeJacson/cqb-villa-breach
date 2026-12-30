class_name SiteLevelDoors
extends Node3D
## site 关卡门构建器：按 geometry.json 的 doors 规格逐扇生成 CQB 的 Door（scripts/world/door.gd）。
## 直接复用 Door.create 的契约，不另造门系统 —— site 数据与 CQB 门的字段映射：
##   hinge[3]            → Door 的铰链全局位置（sitegen 给的就是铰链点，不用再按洞中心推半宽）
##   axis + along        → 门板展开方向：Door 门板沿局部 +X 展开，rot_y = atan2(-along.z, along.x)
##   axis + swing_side   → 默认摆向 open_sign = sign(along × normal 的 Y 分量)，与预览 site_door 的
##                          _swing_sign 同一算法；CQB 门的实际开向仍可由推门者一侧现场改向（_dir）。
##   locked              → Door 的 is_locked（踹 / 破锁规则走 CQB 门自身实现）
##   height              → 门板总高：保留 CQB 门的 12cm 门下沿缝（听动静 / 看门缝是 CQB 的玩法），
##                          panel_gap = 0.12、panel_height = height - 0.12，顶边与洞口齐平。
## 与 CQB 契约对不齐的两处（照实记录）：
##   - 开度：site 规格带 open_degrees（95°），Door 的全开角是全局常量 100°、无逐门参数，
##     本构建器不改 Door，site 门按 CQB 全局口径开到 100°。
##   - 门板厚度：site 规格 0.045，Door.create 内部固定 0.06（含饰面），不作参数，本构建器接受 CQB 值。
## 门不挂在导航区下（与 LevelBuilder 同例）：关着的门不参与 navmesh 烘焙，不堵导航。

## CQB 门的门下沿缝（door.gd GAP_BOTTOM）。
const PANEL_GAP := 0.12

var by_id: Dictionary = {}  # doors 规格 id → Door

## 建全部的门（重复调用先清旧子节点）。返回 {doors, locked}。
func build(doors: Array) -> Dictionary:
    for c in get_children():
        c.free()
    by_id.clear()
    var locked_count := 0
    for spec in doors:
        var door := _make_door(spec)
        by_id[spec.id] = door
        if door.locked:
            locked_count += 1
    return {"doors": by_id.size(), "locked": locked_count}


func _make_door(spec: Dictionary) -> Door:
    var along := Vector3(spec.along, 0, 0) if spec.axis == "z" else Vector3(0, 0, spec.along)
    var normal := Vector3(0, 0, spec.swing_side) if spec.axis == "z" else Vector3(spec.swing_side, 0, 0)
    var rot_y := atan2(-along.z, along.x)
    var cross_y := along.cross(normal).y
    var open_sign := signf(cross_y) if cross_y != 0.0 else 1.0
    var hinge := Vector3(spec.hinge[0], spec.hinge[1], spec.hinge[2])
    var height := float(spec.height)
    var panel_height := maxf(height - PANEL_GAP, 0.5)
    var gap := height - panel_height
    var door := Door.create(self, hinge, float(spec.width), rot_y, open_sign,
        bool(spec.get("locked", false)), gap, panel_height)
    door.name = String(spec.id)
    door.set_meta("site_door_id", spec.id)
    return door
