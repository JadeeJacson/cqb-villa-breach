extends RefCounted
## 房间划分与门洞连通图 —— 给 occlusion.gd 用的纯数据 / 纯函数层。
## 与 light_budget.gd 同样故意不注册 class_name：headless 跑回归时全局类表不会重建，
## 用 preload 引用才一定解析得到。
##
## 为什么不直接用引擎的 GPU 遮挡剔除：室内 CQB 的遮挡本来就是
## 「墙 + 一扇门的开关状态」这种离散结构，用房间图算得准，而且能在 headless 里被断言
## （GPU occlusion 要真渲染器，量不到，只能靠窗口模式肉眼判）。
##
## AABB 是从 level_builder 的内墙 / 楼板坐标推出来的，故意**允许重叠**：查找按表序取第一个命中，
## 所以小的、特殊的房间要排在大房间前面（储藏室在客厅之前、地下储藏 / 酒窖在大厅之前）。
## 落在任何房间之外的东西（院子的车、围墙、车库）归属为 ""，剔除器对 "" 永不隐藏 ——
## 拿不准就一定不剔，这是这套系统唯一的硬规则。

const OUTDOOR := "OUTDOOR"
const BreachWiring = preload("res://scripts/destruction/breach_wiring.gd")

## name, x0, x1, z0, z1, y0, y1
const TABLE := [
    # 地下室（先小后大）
    ["地下储藏", -6.0, -2.5, 2.0, 6.0, -3.0, 0.1],
    ["酒窖", -6.0, -2.5, -6.0, 2.0, -3.0, 0.1],
    ["地下大厅", -2.5, 6.0, -6.0, 6.0, -3.0, 0.1],
    # 一层
    ["储藏室", -12, -6.8, -6.0, -3.0, -0.5, 3.3],
    ["书房", -12, -6.8, -3.0, 0.0, -0.5, 3.3],
    ["健身房", -12, -6.8, 0.0, 6.0, -0.5, 3.3],
    ["工作间", 9.5, 13.0, 0.0, 2.0, -0.5, 2.9],
    ["玄关", -2.5, 3.7, 1.5, 6.0, -0.5, 3.3],
    ["走廊", -2.5, 5.0, -6.0, 3.0, -0.5, 3.3],
    ["厨房", 5.0, 9.0, -6.0, 6.0, -0.5, 3.3],
    ["客厅", -9.0, -2.5, -6.0, 6.0, -0.5, 3.3],
    # 二层
    ["卫生间", -2.5, 2.0, -6.0, 3.0, 3.0, 6.3],
    ["次卧A", 2.0, 5.5, -6.0, 3.0, 3.0, 6.3],
    ["次卧B", 5.5, 9.0, -6.0, 3.0, 3.0, 6.3],
    ["二层走廊", -2.5, 9.0, 3.0, 6.0, 3.0, 6.3],
    ["主卧", -9.0, -2.5, -6.0, 6.0, 3.0, 6.3],
    # 阁楼
    ["阁楼卧室", -12, 9, -6.0, 0.0, 6.0, 9.5],
    ["阁楼储物", -12, 9, 0.0, 3.0, 6.0, 9.5],
    ["阁楼楼梯", -12, 9, 3.0, 6.0, 6.0, 9.5],
]

## 窗 / 开口在关卡建造时登记进来（见 LevelBuilder._window）：
## {"pos": 窗中心世界坐标, "out": 朝外的水平法线}。窗是「永远通」的边，不受门开关影响。
static var windows: Array = []

## 楼梯间是永远通的竖向开口（没有门能把它关上）。不登记的话，站在地下室会把整栋一层的
## 家具剔掉 —— 而玩家顺着楼梯往上走时明明看得见走廊。这对房间对是硬编码的：
## 别墅只有这两处层间交通。
const STAIR_EDGES := [["地下大厅", "走廊"], ["走廊", "二层走廊"]]


static func reset_windows() -> void:
    windows.clear()


static func room_at(p: Vector3) -> String:
    for r in TABLE:
        if p.x >= float(r[1]) and p.x <= float(r[2]) and p.z >= float(r[3]) and p.z <= float(r[4]) \
                and p.y >= float(r[5]) and p.y <= float(r[6]):
            return String(r[0])
    return ""


static func has_room(name: String) -> bool:
    for r in TABLE:
        if String(r[0]) == name:
            return true
    return false


static func room_count() -> int:
    return TABLE.size()


## 连通边：{"a": 房间, "b": 房间, "door": Door 或 null（null＝窗/开口，永远通）}
## 门两侧的归属拿门自己的法线各探 0.6m —— 不另抄一份邻接表，抄了总会有对不上的一天。
static func edges(doors: Array) -> Array:
    var out: Array = []
    for d in doors:
        var door := d as Node3D
        if door == null:
            continue
        var n := door.global_transform.basis.z
        n.y = 0.0
        if n.length_squared() < 0.01:
            continue
        n = n.normalized()
        var mid := door.global_position + Vector3.UP * 1.05
        var a := room_at(mid + n * 0.6)
        var b := room_at(mid - n * 0.6)
        if a == "" or b == "" or a == b:
            continue
        out.append({"a": a, "b": b, "door": door})
    for w in windows:
        var c: Vector3 = (w as Dictionary).get("pos", Vector3.INF)
        var outward: Vector3 = (w as Dictionary).get("out", Vector3.ZERO)
        if c == Vector3.INF or outward == Vector3.ZERO:
            continue
        var a2 := room_at(c + outward * 0.6)
        var b2 := room_at(c - outward * 0.6)
        if a2 == b2:
            continue                        # 同一间房的两面窗，或建歪了：不建边
        out.append({"a": a2 if a2 != "" else OUTDOOR, "b": b2 if b2 != "" else OUTDOOR, "door": null})
    for se in STAIR_EDGES:
        if has_room(String(se[0])) and has_room(String(se[1])):
            out.append({"a": String(se[0]), "b": String(se[1]), "door": null, "stair": true})
    # 墙体破坏丰富化（用途维度）：破洞登记成开口边（door=null → OPENING 衰减），
    # 声音沿新洞口传播——破墙制造诱饵/声东击西的听觉基础。
    # BreachWiring 关闭时 hearing_edges 逐字返回原数组，老手感不变。
    out = BreachWiring.hearing_edges(out)
    return out


## 从 seed 房间出发、沿"开着"的边能看见哪些房间。
## 门开到 CRACK（28°≈ 开度 0.28）以上就算通：那时你已经能从缝里看见隔壁的地面 ——
## 这是玩法事实，不是保守不保守的取舍。
static func visible_from(seed: String, es: Array, open_frac_min: float = 0.15) -> Dictionary:
    var seen := {}
    if seed == "" or seed == OUTDOOR:
        seen[OUTDOOR] = true
        return seen
    seen[seed] = true
    var queue: Array = [seed]
    while not queue.is_empty():
        var cur: String = queue.pop_front()
        if cur == OUTDOOR:
            continue                        # 院子是汇聚点：不再从它往外扩
        for e in es:
            var other := ""
            if String(e["a"]) == cur:
                other = String(e["b"])
            elif String(e["b"]) == cur:
                other = String(e["a"])
            else:
                continue
            if seen.has(other):
                continue
            var door: Node = e["door"]
            if door != null and float(door.get("open_frac")) < open_frac_min:
                continue
            seen[other] = true
            queue.append(other)
    return seen
