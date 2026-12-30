extends Node
## 图外兜底（WorldNet）—— 掉出地图的角色捞回最后一次踩实的位置。
##
## 为什么要它：2026-10-10 四张图几何体检实测，每张图的**最外圈地面薄板边缘**都有一圈导航格
## 悬在板外（别墅 14 个测点、北仓 27、商场 102、旅舍 24 —— 往下 40m 射线什么都打不到）。
## 玩家 `player.gd` 里没有坠落伤害、也没有任何图外判定，所以踩空之后就是**一直掉**：
## 软锁。更坏的一头是 AI —— `Enemy` 掉出图后还活著、还算人数，「清除全部敌人」永远完不成。
##
## 所以这里做两层里的第二层：
## 1) 每张图该封的边、该补的地由 builder 自己修（商场中庭已经补了 1F 地板 + 2F 真护栏）；
## 2) 这一层保证**就算还有没查到的洞，也没有人能掉出去回不来**。
##
## 捞回点用的是「这个角色自己上一次踩实的位置」，不是出生点 —— 把人凭空送回大门口
## 会让人以为游戏在乱改他的进度；放回三步之前站过的地方，看起来就是"摔了一跤爬起来"。
## 不记账、不算死亡、不动任何数值：纯粹把坐标放回去。

const RESCUE_Y := -10.0          # 全场最低可玩标高是别墅地下室 -2.6，掉到 -10 以下＝出了图
const GROUPS := ["player", "enemies", "buddies", "hostages"]

var _safe: Dictionary = {}       # instance_id -> {"pos": Vector3, "t": float}

## --perf 对照打点（scripts/dev/physics_probe.gd）：本节点必然每物理帧在跑，
## 它若在 [PHYSPROBE] 里出现而别的节点没有，就能证明那台设备上谁真的没 tick。
const PhysProbe = preload("res://scripts/dev/physics_probe.gd")


func _physics_process(delta: float) -> void:
    PhysProbe.enter("world_net")
    for g in GROUPS:
        for n in get_tree().get_nodes_in_group(g):
            var b := n as CharacterBody3D
            if b == null or not b.is_inside_tree():
                continue
            var id := b.get_instance_id()
            if b.is_on_floor():
                # 只记「站得住」的位置：贴地且没有在下坠，才敢当捞回点
                if absf(b.velocity.y) < 0.5:
                    _safe[id] = {"pos": b.global_position, "t": 0.0}
            elif b.global_position.y < RESCUE_Y:
                _rescue(b, id)
    # 死人的位置不该一直留着（id 会复用，尸体清掉后这条账就是脏的）
    var t := float(Time.get_ticks_msec()) / 1000.0
    for id in _safe.keys():
        if not is_instance_id_valid(id):
            _safe.erase(id)
            continue
        var rec: Dictionary = _safe[id]
        if t - float(rec["t"]) > 600.0:
            _safe.erase(id)
    PhysProbe.leave("world_net")


func _rescue(b: CharacterBody3D, id: int) -> void:
    var rec = _safe.get(id)
    var to := Vector3.ZERO
    if rec != null:
        to = rec["pos"] as Vector3
    if to == Vector3.ZERO:
        # 没有记录（开局就掉出去）：交给关卡要干的活由 main 兜住，这里先按原位上方放平
        to = Vector3(b.global_position.x, 0.2, b.global_position.z)
    b.global_position = to + Vector3.UP * 0.1
    b.velocity = Vector3.ZERO
    _safe[id] = {"pos": to, "t": float(Time.get_ticks_msec()) / 1000.0}
