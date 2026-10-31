extends RefCounted
## 声音传播层：把「隔着东西」变成能算、也能在 headless 里断言的纯函数。
##
## 它要补的是这个洞：`sound_bus.gd:19` 写着自己的产品承诺
## 「别墅纵深约 34m，所以步枪枪声全场可闻、抑制器只能糊住一个房间」，
## 而 `enemy.gd:528-530` 判「听到没有」只有一句 `if d > radius: return` ——
## 墙、楼板、关着的门一概不挡。9m 的抑制枪声是**穿两层楼板的球**，那句话在实现里不成立。
##
## 为什么复用 `rooms.gd` 的房间图，而不是逐声源逐听者打射线：
## 室内 CQB 的遮挡本来就是「墙 + 一扇门的开关状态」这种离散结构，房间图算得准，
## 而且能在 headless 里被断言（同 `rooms.gd:8-11` 那段的理由，遮挡剔除已经走过一遍）。
## 一枪 12 个敌人各打一条射线还要每帧重算门状态，量不起，也量不准。
##
## 三条硬规矩，前两条是从 `occlusion.gd:20-24` 抄来的同一条纪律：
##   1. **拿不准就一定不挡**。任一侧归不出房间、或图上没有通路 → 系数 1.0，
##      退化成今天的全知听觉。北仓/商场没有 TABLE，就是这条在兜底：**只会不比今天更差**。
##   2. **踹的那扇门不挡自己**。声源落在某扇门 1.0m 内时该门不计入衰减 ——
##      否则「破门声让 25m 内 AI 警觉上升」（`verify.gd:2869-2897`）会被判成隔门听不见。
##   3. **归房间用耳高，不用脚底**。别墅 1F/2F 的 AABB 在 y=3.3 重叠且按表序取首个命中
##      （`rooms.gd:14-19` 明写「故意允许重叠」），站在二楼的人脚底正压在 3.3 上会被算进一楼那间。
##      往上抬 `EYE_ABOVE` 就落回自己那层的带里。这条到底影响几个哨位，`tests/probe_hears.gd` 量得出来。
##
## 载体（制作人 2026-10-09 拍：「做成别墅的一张潜行变体，不要污染正常模式」）：
## `enabled` 出厂为 **false** —— 关着的时候本文件不参与任何判定，`atten()` 恒 1.0，
## 于是所有老手感与老断言逐字不变（`verify.gd:3887-3892` 那条「但听觉本身没被削弱」
## 正好是"默认档＝距离即听到"的哨兵，不需要改写它）。

const Rooms = preload("res://scripts/world/rooms.gd")

## 变体总开关（由 `GameState.stealth` 驱动；热键切换，见 main.gd）
static var enabled := false

## 观察量：回归与探针据此断言"这套东西不是空转"，而不是等真帧后看画面
static var queries := 0
static var conservative := 0        # 走「拿不准就不挡」兜底的次数（图上不可达）
static var edge_builds := 0        # 房间图重算次数（缓存命中率的反面）
static var map_hits := 0            # 传播图记忆化命中次数
static var worst_usec := 0.0

## 归房间时从给定位置往上抬多少（见规矩 3）
const EYE_ABOVE := 1.15

const SAME_ROOM := 1.0
## 开到"能看见隔壁地面"以上的门：不挡，但门框总归吃一点
const DOOR_OPEN := 0.8
## 关着的内门：一道就够把步枪齐射压到「一个房间之外」，也够把抑制枪声糊死
const DOOR_CLOSED := 0.35
## 窗这类关不上的平面开口
const OPENING := 0.7
## 楼梯间（2026-10-31 制作人拍板「当 bug 修」）：probe 实测裸步枪穿楼梯 32.2m——
## 竖向大开口按普通开口 ×0.7 算太宽，等于把整栋楼竖向打通。
## 玩法口径「楼梯 = 一扇关不上的门」：折返双段 + 地毯按 0.45 算。单跳步枪 46→20.7m
## （半楼警觉、没人离岗），双跳 B1↔2F 0.20→9.3m，抑制枪单跳 4.1m。
## 要比这更紧就不是系数的事了，该做成玩法（楼梯口哨位）。
const STAIRWELL := 0.45
## 外墙（室内 ↔ 院子）比内门厚
const INDOOR_OUTDOOR := 0.55
## 门算"开着"的开度门槛。视觉那侧的 `visible_from` 注释写 CRACK(0.28) 而默认参数是 0.15
## （`rooms.gd:113-115`），两边不一致；声学这边取 0.28 —— 开一条缝的时候门还挡着大半，
## 该按"半挡"算。这条不一致留给那一路判，我不动他们的文件。
const DOOR_OPEN_FRAC := 0.28
## 声源离这扇门多近就算"在门口发声"（规矩 2）
const AT_DOOR_R := 1.0


## 某条边的衰减系数。exempt ＝ 本次发声的那扇门（不计入衰减）。
static func edge_atten(edge: Dictionary, exempt: Node = null) -> float:
    var a := String(edge["a"])
    var b := String(edge["b"])
    var d: Node = edge["door"]
    if d == null:
        if edge.get("stair", false):
            return STAIRWELL
        if a == Rooms.OUTDOOR or b == Rooms.OUTDOOR:
            return INDOOR_OUTDOOR
        return OPENING
    if exempt != null and d == exempt:
        return SAME_ROOM
    if float(d.get("open_frac")) >= DOOR_OPEN_FRAC:
        return DOOR_OPEN
    return DOOR_CLOSED


## 从 src_room 出发、沿边把声音一层层传出去：每个房间拿到"最省的那条路"的系数积。
## 门的状态由 edges 带进来（door 节点是活的，读它的实时开度）。
##
## 与 `Rooms.visible_from` 不一样的一处：**这里允许绕院子**。
## 视觉那侧不从 OUTDOOR 外扩（`rooms.gd:122`，"从窗外能看见的房间不该是空的"），
## 照搬到声学上会出大问题：别墅 18 条窗边都汇在院子这个点上，不绕院子就有 **71.3% 的房间对
## 图上不可达**（实测 `_scratch/hears1.txt`，271/380 组走兜底），
## 遮挡等于只对少数房间生效，其余全是今天的全知听觉。
## 绕出去的物理也是对的：声音沿外墙拐过来要过两扇窗，各吃一次 0.55 → 0.30，
## 隔着一栋房子的两个外墙面本该听不见。
static func hear_map(src_room: String, edges: Array, exempt: Node = null) -> Dictionary:
    ## 记忆化：一枪打出去，12 个敌人各问一次，而"从这间房能传到哪"跟听者是谁无关。
    ## 探针实测不记忆化时单次 386µs（`_scratch/hears2.txt`）→ 一次枪声 4.6ms，白给。
    var key := "%s|%d|%s" % [src_room, exempt.get_instance_id() if exempt != null else 0, _edges_sig]
    if _maps.has(key):
        map_hits += 1
        return _maps[key]
    var best := {src_room: {"atten": 1.0, "hops": 0}}
    var done := {}
    while true:
        var cur := ""
        var cur_a := 0.0
        for r in best.keys():
            if done.has(r):
                continue
            if cur == "" or float(best[r]["atten"]) > cur_a:
                cur = String(r)
                cur_a = float(best[r]["atten"])
        if cur == "":
            break
        done[cur] = true
        for e in edges:
            var other := ""
            if String(e["a"]) == cur:
                other = String(e["b"])
            elif String(e["b"]) == cur:
                other = String(e["a"])
            else:
                continue
            var coef := edge_atten(e, exempt)
            var cand := cur_a * coef
            if not best.has(other) or cand > float(best[other]["atten"]):
                best[other] = {"atten": cand, "hops": int(best[cur]["hops"]) + 1}
    _maps[key] = best
    return best


## 脚底 or 耳高？见规矩 3。归不出任何房间（院子的车、车库、围墙外）按「院子」算 ——
## 与 `Rooms.edges()` 把门/窗朝外那一侧标成 OUTDOOR 是同一条口径，
## 这样"屋里 ↔ 院里"至少有窗那条边可走，而不是变成"未知→兜底全知"。
static func room_of(p: Vector3) -> String:
    var r := Rooms.room_at(p + Vector3.UP * EYE_ABOVE)
    return r if r != "" else Rooms.OUTDOOR


## 运行时入口：给定 doors（`get_nodes_in_group("doors")`）、声源、听者，返回衰减与路径长度。
## {"atten": 系数, "hops": 跨过几条边, "why": 走兜底的原因（""＝正常算出｜"off"＝总开关关着）}
static func propagate(doors: Array, src: Vector3, lst: Vector3, exempt: Node = null) -> Dictionary:
    if not enabled:
        return {"atten": 1.0, "hops": 0, "why": "off"}
    var t0 := Time.get_ticks_usec()
    var res := _propagate(doors, src, lst, exempt)
    worst_usec = maxf(worst_usec, float(Time.get_ticks_usec() - t0))
    return res


static func _propagate(doors: Array, src: Vector3, lst: Vector3, exempt: Node = null) -> Dictionary:
    queries += 1
    var sr := room_of(src)
    var lr := room_of(lst)
    if sr == lr:
        return {"atten": SAME_ROOM, "hops": 0, "why": ""}        # 同一间（含都在院子）
    var es := edges_cached(doors)
    if exempt == null:
        exempt = door_at(src, es)
    var m := hear_map(sr, es, exempt)
    if not m.has(lr):
        conservative += 1
        return {"atten": 1.0, "hops": 0, "why": "no_path"}
    var r: Dictionary = m[lr]
    return {"atten": float(r["atten"]), "hops": int(r["hops"]), "why": ""}


## 这次发声的半径折算到听者那侧实际还剩多少米。消费侧只需要这一句。
static func eff_radius(doors: Array, src: Vector3, lst: Vector3, radius: float, exempt: Node = null) -> float:
    return radius * float(propagate(doors, src, lst, exempt)["atten"])


## 声源落在哪扇门 1.0m 内 —— 那扇门不计入衰减（规矩 2）。
## edges 里带的是 door 节点本身，所以直接拿它的世界坐标比距离。
static func door_at(src: Vector3, edges: Array) -> Node:
    var best: Node = null
    var best_d := AT_DOOR_R
    for e in edges:
        var d: Node = e["door"]
        if d == null:
            continue
        var dd := src.distance_to((d as Node3D).global_position)
        if dd < best_d:
            best_d = dd
            best = d
    return best


## 房间图缓存：门不会自己搬家，只有开度会变 —— 所以按"门数 + 开度量化"做签名。
## 签名没变就复用上一次 `Rooms.edges()` 的结果（那条函数每扇门要做两次 room_at 探测，
## 一枪 12 个敌人各算一遍就是 300 多次房间归属查询，白给的性能）。
static var _edges: Array = []
static var _edges_sig := ""
static var _maps := {}


static func edges_cached(doors: Array) -> Array:
    var sig := "%d" % doors.size()
    for d in doors:
        var node := d as Node3D
        if node == null:
            continue
        sig += "%d" % clampi(int(float(node.get("open_frac")) * 64.0), 0, 64)
    if sig != _edges_sig:
        _edges = Rooms.edges(doors)
        _edges_sig = sig
        edge_builds += 1
        _maps.clear()                 # 门一开一合，所有"从这间房能传到哪"都作废
    return _edges


static func invalidate() -> void:
    _edges_sig = ""
    _edges = []
    _maps.clear()
