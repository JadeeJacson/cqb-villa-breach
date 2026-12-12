class_name Hitboxes
extends Node3D
## 分部位判定体积：给 Enemy / Hostage 装上跟着动作走的头/躯干/四肢判定框。
##
## 用 Area3D 而不是碰撞体 —— 敌人身体那颗胶囊还要负责"被推开/挡路"，
## 而射线只想要"这一枪打在哪块肉上"。所以这些 Area 只进 32 层、不参与物理推挤。
## Weapon 的 hitscan 把 collide_with_areas 打开，按命中的 Area 的 meta 判伤害。
##
## 【为什么挂在关节上而不是挂在根节点上】
## 以前六个框是根节点的固定局部坐标（头恒定 y=1.58）。人物一跪下/倒地，
## 身体动了而判定框没动 —— 跪着的敌人头部照样能在站立高度被爆头。
## 关节树接入后框挂在对应关节下，姿势一变判定就跟着变。
##
## 四肢拆成上臂/前臂、大腿/小腿两段：只用一个框的话，弯肘弯膝时框不会跟着折，
## 会出现「明明腿弯回来了还打得到腿」。

const LAYER := 32                      # 碰撞层 6（位值 32）＝判定体积
const HEAD := "head"
const TORSO := "torso"
const ARM := "limb_arm"
const LEG := "limb_leg"

## 没关节树时（老调用方）的兜底布局：根节点固定局部坐标。
const PARTS := {
    HEAD:  {"size": Vector3(0.26, 0.28, 0.26), "pos": Vector3(0, 1.58, 0), "side": 0.0},
    TORSO: {"size": Vector3(0.46, 0.62, 0.30), "pos": Vector3(0, 1.16, 0), "side": 0.0},
    ARM:   {"size": Vector3(0.15, 0.54, 0.17), "pos": Vector3(0, 1.25, 0), "side": 0.27},
    LEG:   {"size": Vector3(0.17, 0.88, 0.19), "pos": Vector3(0, 0.44, 0), "side": 0.11},
}

## 关节树布局：{关节名, 相对该关节的偏移, 尺寸, 部位标签}。
## 偏移取自 humanoid_rig.gd 的 PARTS/SIDE_PARTS，与画出来的方块对得上。
const RIG_PARTS := [
    {"bone": "Head",      "at": Vector3(0, 0.13, 0),    "size": Vector3(0.34, 0.34, 0.34), "part": HEAD},
    {"bone": "Chest",     "at": Vector3(0, 0.12, 0),    "size": Vector3(0.46, 0.46, 0.32), "part": TORSO},
    {"bone": "UpperArm_L", "at": Vector3(0, -0.17, 0),  "size": Vector3(0.17, 0.36, 0.19), "part": ARM},
    {"bone": "LowerArm_L", "at": Vector3(0, -0.15, 0),  "size": Vector3(0.16, 0.32, 0.18), "part": ARM},
    {"bone": "UpperArm_R", "at": Vector3(0, -0.17, 0),  "size": Vector3(0.17, 0.36, 0.19), "part": ARM},
    {"bone": "LowerArm_R", "at": Vector3(0, -0.15, 0),  "size": Vector3(0.16, 0.32, 0.18), "part": ARM},
    {"bone": "Thigh_L",   "at": Vector3(0, -0.19, 0),  "size": Vector3(0.20, 0.40, 0.22), "part": LEG},
    {"bone": "Shin_L",    "at": Vector3(0, -0.17, 0),  "size": Vector3(0.18, 0.36, 0.21), "part": LEG},
    {"bone": "Thigh_R",   "at": Vector3(0, -0.19, 0),  "size": Vector3(0.20, 0.40, 0.22), "part": LEG},
    {"bone": "Shin_R",    "at": Vector3(0, -0.17, 0),  "size": Vector3(0.18, 0.36, 0.21), "part": LEG},
]


## 部位的世界中心（考虑身体朝向与左右）。四肢两块，side 决定取哪一侧。
static func point_at(owner: Node3D, part: String, side: int = 1) -> Vector3:
    # 不带关节树时（老调用方 / 平铺判定框）meta 里根本没有这个键：
    # set_meta(key, null) 是「删除」而不是「写空」，所以必须先看 has_meta，
    # 否则每次取点都往控制台刷一条 ERROR（实测一发一刷，一千多行）。
    var rig := (owner.get_meta("hitbox_rig") as HumanoidRig) if owner.has_meta("hitbox_rig") else null
    if rig != null:
        var lookup := {
            "head": "Head", "torso": "Chest",
            "limb_arm": "UpperArm_L" if side < 0 else "UpperArm_R",
            "limb_leg": "Thigh_L" if side < 0 else "Thigh_R",
        }
        var bone := String(lookup.get(part, ""))
        if bone != "":
            return rig.point_of(String(bone))
    var off: Vector3 = PARTS[part]["pos"]
    off.x = PARTS[part]["side"] * side
    return owner.to_global(off)


## 装上判定框。传 rig 就挂到关节上（推荐），不传就走根节点固定坐标的老布局。
static func attach(owner: Node3D, rig: HumanoidRig = null) -> Array[Area3D]:
    var out: Array[Area3D] = []
    if rig == null:
        _attach_flat(owner, out)
    else:
        _attach_to_rig(owner, rig, out)
    # 射线抓到的是这块 Area，不是那个人 —— 必须能顺着 meta 找回到他本体。
    # 叫 "target" 而不是 "enemy"：嫌犯、人质共用同一套判定与伤害入口。
    for a in out:
        a.set_meta("target", owner)
    # 框挂在关节下而不是本节点下，所以 set_active 不能再靠 get_node("Hitboxes") 找，
    # 把清单记在本体上。
    owner.set_meta("hitboxes", out)
    owner.set_meta("hitbox_rig", rig)
    return out


static func _attach_to_rig(owner: Node3D, rig: HumanoidRig,
        out: Array[Area3D]) -> void:
    for entry in RIG_PARTS:
        var j := rig.joint(String(entry["bone"]))
        if j == null:
            push_warning("[Hitboxes] 关节不存在：" + String(entry["bone"]))
            continue
        var a := _box_area(j, String(entry["part"]), entry["at"], entry["size"])
        a.name = "HB_" + String(entry["bone"])
        out.append(a)


static func _attach_flat(owner: Node3D, out: Array[Area3D]) -> void:
    var root := Node3D.new()
    root.name = "Hitboxes"
    owner.add_child(root)
    for part in [HEAD, TORSO]:
        out.append(_box_area(root, String(part), PARTS[part]["pos"], PARTS[part]["size"]))
    for side in [-1, 1]:
        var arm_pos: Vector3 = PARTS[ARM]["pos"]
        arm_pos.x = PARTS[ARM]["side"] * side
        out.append(_box_area(root, ARM, arm_pos, PARTS[ARM]["size"]))
        var leg_pos: Vector3 = PARTS[LEG]["pos"]
        leg_pos.x = PARTS[LEG]["side"] * side
        out.append(_box_area(root, LEG, leg_pos, PARTS[LEG]["size"]))


## 人死了判定体积要撤掉：尸体不该继续吃子弹，更不能挡住它身后的敌人
static func set_active(owner: Node, on: bool) -> void:
    var list: Array = owner.get_meta("hitboxes", [])
    for a in list:
        if is_instance_valid(a) and a is Area3D:
            _set_area_active(a as Area3D, on)
    # 老布局（框挂在 Hitboxes 节点下）也扫一遍，兼容尚未接入关节树的调用方
    var root := owner.get_node_or_null("Hitboxes")
    if root != null:
        for a in root.get_children():
            if a is Area3D:
                _set_area_active(a as Area3D, on)


static func _set_area_active(area: Area3D, on: bool) -> void:
    # monitorable only controls Area overlap detection; direct physics rays still
    # intersect the layer. Remove our dedicated hitbox layer as well, deferred
    # so death callbacks during a physics query cannot mutate the space mid-step.
    area.set_deferred("collision_layer", LAYER if on else 0)
    area.set_deferred("monitorable", on)


static func _box_area(parent: Node, part: String, at: Vector3,
        size: Vector3) -> Area3D:
    var a := Area3D.new()
    a.collision_layer = LAYER
    a.collision_mask = 0
    a.monitoring = false              # 只被动挨射线，不做重叠检测
    a.set_deferred("monitorable", true)
    a.set_meta("body_part", part)
    a.set_meta("hitbox_owner", true)
    parent.add_child(a)
    var cs := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    cs.shape = box
    cs.position = at
    a.add_child(cs)
    return a
