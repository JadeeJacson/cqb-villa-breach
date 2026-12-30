## 掩体调查（cover survey）—— 把「这格掩体贴着哪件家具、那件东西有多高」从注释变成实测数据。
##
## 【为什么要有这一层】
## 四张图的掩体点完全同构（`level_builder.gd:1121-1125`、`depot_builder.gd:443-447`、
## `mall_builder.gd:937-941`、`motel_builder.gd:641-645`）：一个裸 `Node3D`，身上**只有一个 meta**：
## `normal`。而 `_find_cover()` 唯一真正需要的那件事——这格到底有没有一件家具挡着、它顶面多高——
## 不在数据里，只写在测试的贴账里（`verify.gd:1184-1201`、`:1694-1702`）。
## 结果是：运行时"敌人以为自己躲在掩体后"，而那格可能是块空地，也可能只到膝盖。
## 「矮掩体后蹲下」这条要成立，缺的不是行为，是**输入**。
##
## 【口径与测试一字不差】
## 「同层 ≤ `COVER_FLOOR`」＋「XZ 边到边间隙 ≤ `COVER_REACH`」＋ `gap()` 的旋转算法，
## 全部照 `verify.gd` 现有实现搬过来，让**运行时与回归读的是同一份事实**；
## 回归里另有一条断言钉住两边常数不分家。
##
## 【不改四张表的任何一行数据】
## 家具顶面高度取自套件表 `SPECS` 的 `s.y`（`Kit.size_of`），是不是掩体由 `Kit.is_cover` 判，
## 掩体点与家具的配对在这儿现场算一次。所以商场/旅馆这类新图**加进来就自动被调查**。
##
## 【不用 static 存状态】
## "这局查过没有"记在 `CoverPoints` holder 的 meta 上，跟着场景一起释放。
## static 字典跨关卡重开仍然累计（V3.4 那批账就是这么要求打印"整场而非单局"的），
## 用它记调查状态会让第二次重开拿到第一局的掩体高度。
##
## 不注册 class_name：headless 下全局类表可能没更新，调用方一律
## `const Cover = preload("res://scripts/ai/cover_survey.gd")`（与 `furniture_kit.gd`/`rooms.gd` 同规）。

const Kit = preload("res://scripts/world/furniture_kit.gd")

## 与 `verify.gd:1563/1566` 同值；回归里有一条断言钉住两边不分家
const COVER_FLOOR := 0.5          # 掩体点与家具底边的最大标高差（跨层不算贴住）
const COVER_REACH := 2.0          # XZ 边到边的最大间隙
# ---- 高度分档线：这三条**不是拍的，是量出来的** ----
# `tests/probe_crouch.gd` 在活的关节树上把人体剖面量了一遍（站姿与蹲姿各一份，单位＝离地米）：
#   站：头盒 1.475~1.833｜躯干盒 1.098~1.461｜眼线 1.653
#   蹲：头盒 1.097~1.463｜躯干盒 0.715~1.115｜眼线 1.280
# 掩体能不能算"藏住"，取决于挡板的顶面落在这些区间的哪一格，所以分档线直接取头盒/躯干盒的下沿。
# 原来这里是两个凭"人大概 1.8m"拍的数（0.70/1.35），量完才发现 1.35 既不是站着藏住的线（要 1.47）
# 也不是蹲着藏住的线（1.10），中间那一格整个被抹掉了。
const COVER_MIN := 0.72           # 蹲着的躯干下沿：低于它就连"藏住身体"都谈不上 → 不算掩体
const HIDE_CROUCH_H := 1.10       # 蹲下能把头整个藏住
const HIDE_STAND_H := 1.47        # 站着就能把头整个藏住（= 真掩体，不需要蹲）
## meta 键名
const M_BLOCK_H := "block_h"      # 家具顶面相对**这点地面**的高度（米）
const M_BLOCKER := "blocker"      # 那件家具的 instance_id（0 = 没贴上）
const M_BLOCK_KEY := "block_key"  # 套件规格名，给日志与断言用
const M_USABLE := "usable"        # 贴得住、且高到够当掩体
const M_CLAIM := "claim"          # {"by": 敌人 instance_id, "until": 秒}：掩体认领
const M_DONE := "cover_surveyed"  # 打在 holder 上：这局已经调查过


## 边到边间隙：掩体点相对家具中心、按家具自己的 yaw 转回局部轴再算（照 _kit_gap 原样）
static func gap(at: Vector3, block: Dictionary) -> float:
    var s: Vector3 = block["s"]
    var v := at - (block["p"] as Vector3)
    var rot := float(block["rot"])
    if not is_zero_approx(rot):
        v = v.rotated(Vector3.UP, -rot)
    var dx := maxf(0.0, absf(v.x) - s.x * 0.5)
    var dz := maxf(0.0, absf(v.z) - s.z * 0.5)
    return sqrt(dx * dx + dz * dz)


## 场上所有标了 cover 的家具。**子树扫，不认容器名** ——
## 四张图的容器结构会各自长（别墅是 NavRegion/Furniture + NavRegion/Props，新图未必同名），
## 认容器名就等于每加一张图都要来补一次这里。
static func cover_furniture(root: Node) -> Array:
    var out: Array = []
    _scan(root, out)
    return out


static func _scan(node: Node, out: Array) -> void:
    for ch in node.get_children():
        var key := String((ch as Node).get_meta("kit", ""))
        if key != "" and Kit.has(key):
            var sp: Dictionary = Kit.spec(key)
            if Kit.is_cover(sp) and ch is StaticBody3D:
                var sz: Vector3 = Kit.size_of(sp)
                var body := ch as StaticBody3D
                # 家具的 origin 在几何中心：底边 = 世界 y − 半高（与 verify.gd:1199-1201 同一算法）
                var bot := body.global_position.y - sz.y * 0.5
                out.append({"key": key, "n": body, "p": body.global_position, "s": sz,
                    "rot": body.rotation.y, "bot": bot, "top": bot + sz.y})
        _scan(ch, out)


# ---- 分档判据（纯函数：回归可以直接喂 block_h 问分档，不必重开一局）----

## 低到这条线以下的东西不算掩体：蹲着也只盖住膝盖以下，子弹照样穿过去
static func usable_cover(block_h: float) -> bool:
    return block_h >= COVER_MIN


## 站着就能把头整个藏住。C 档（0.72~1.10）连蹲着都藏不住头，
## 所以这一档给的是"躯干不被打中"，不是"看不见" —— 用它就得配合侧移探头。
static func hides_standing(block_h: float) -> bool:
    return block_h >= HIDE_STAND_H


static func hides_crouched(block_h: float) -> bool:
    return block_h >= HIDE_CROUCH_H


## 想藏住头就必须蹲 —— "矮掩体后蹲下"那条的唯一触发源
static func needs_crouch(block_h: float) -> bool:
    return usable_cover(block_h) and not hides_standing(block_h)


## 当前姿态下这格到底藏不藏得住头
static func hides_head(block_h: float, crouched: bool) -> bool:
    return hides_crouched(block_h) if crouched else hides_standing(block_h)


## 档位名，给日志与断言用
static func tier(block_h: float) -> String:
    if block_h < COVER_MIN:
        return "不算掩体"
    if hides_standing(block_h):
        return "A站着就藏"
    if hides_crouched(block_h):
        return "B蹲下藏头"
    return "C只藏躯干"


## 就地量一遍全场掩体点，结果写回每个点的 meta。
## 返回给日志与断言用的统计。幂等：查过就直接回"已查过"，不改任何一格的读数。
static func survey(root: Node) -> Dictionary:
    var stats := {"points": 0, "usable": 0, "orphan": 0, "short": 0,
        "a": 0, "b": 0, "c": 0, "covers": 0, "reruns": 0, "worst": ""}
    var pts := root.get_tree().get_nodes_in_group("cover_points")
    stats["points"] = pts.size()
    if pts.is_empty():
        stats["worst"] = "场上没有 cover_points 组的点"
        return stats
    var holder := (pts[0] as Node).get_parent() as Node
    if holder.has_meta(M_DONE):
        stats["reruns"] = 1
        return stats
    var covers := cover_furniture(root)
    stats["covers"] = covers.size()
    for cp_v in pts:
        var cp := cp_v as Node3D
        var at := cp.global_position
        var best := 1e9
        var pick: Dictionary = {}
        for c_v in covers:
            var c: Dictionary = c_v
            if absf(float(c["bot"]) - at.y) > COVER_FLOOR:
                continue          # 跨层不算贴住：脚下 2.2m 的工作台不是这格的掩体
            var g := gap(at, c)
            if g < best:
                best = g
                pick = c
        var h := 0.0
        if not pick.is_empty() and best <= COVER_REACH:
            h = float(pick["top"]) - at.y
            cp.set_meta(M_BLOCKER, int(pick["n"].get_instance_id()))
            cp.set_meta(M_BLOCK_KEY, String(pick["key"]))
        else:
            cp.set_meta(M_BLOCKER, 0)
            cp.set_meta(M_BLOCK_KEY, "")
            stats["worst"] = "%s 同层没有贴得住的 cover 家具（最近间隙 %.2fm）" % [str(at), best]
        cp.set_meta(M_BLOCK_H, h)
        var usable := usable_cover(h) and not pick.is_empty() and best <= COVER_REACH
        cp.set_meta(M_USABLE, usable)
        if not usable:
            if pick.is_empty() or best > COVER_REACH:
                stats["orphan"] = int(stats["orphan"]) + 1
            else:
                stats["short"] = int(stats["short"]) + 1
        else:
            stats["usable"] = int(stats["usable"]) + 1
            # 三档都由 probe_crouch 量出来的人体剖面定线，不是"够不够高"的一种直觉
            if hides_standing(h):
                stats["a"] = int(stats["a"]) + 1
            elif hides_crouched(h):
                stats["b"] = int(stats["b"]) + 1
            else:
                stats["c"] = int(stats["c"]) + 1
    holder.set_meta(M_DONE, true)
    return stats


## 敌人侧入口：要用掩体点之前先保证这局已经量过。
## 第二次之后只是一次 meta 查询，所以放在 `_find_cover()` 的循环头上没有代价。
static func ensure_surveyed(cp: Node3D) -> void:
    if cp.has_meta(M_USABLE):
        return
    var holder := cp.get_parent() as Node
    if holder == null or holder.has_meta(M_DONE):
        # holder 说查过了而这格没有读数：点位是查完之后才加进来的。
        # 宁可让它"不是掩体"，也不要敌人蹲在一块没量过的空地上。
        if holder != null:
            cp.set_meta(M_USABLE, false)
            cp.set_meta(M_BLOCK_H, 0.0)
            cp.set_meta(M_BLOCK_KEY, "")
        return
    var root := holder.get_parent() as Node
    if root == null:
        return
    survey(root)
