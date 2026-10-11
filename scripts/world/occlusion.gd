extends Node3D
## 房间 / 门洞式遮挡剔除（路线图第三阶段性能项）。
## 不注册 class_name（headless 全局类表不重建），由 level_builder / verify 用 preload 引用。
##
## 做法：把家具与院子装饰按位置归到房间（Rooms），每 TICK 问一次"玩家在哪个房间、
## 沿开着的那扇门与窗能看见哪些房间"，看不见的那批房间里的网格 `visible = false`。
##
## 三条硬规则，都是"宁可少剔，不可剔错"：
##   1. 只碰 Furniture / Props 两个容器里的几何体 —— **墙、楼板、屋顶永远不隐藏**。
##      隐藏一堵墙就等于在房子上开个洞，玩家会直接看见本不该看见的房间。
##   2. 角色（敌人 / 队友 / 人质）与判定体积、碰撞体一概不碰 —— 只关网格的 visible，
##      物理与射线照常，AI 视觉、子弹穿门都不受影响。
##   3. 归不到任何房间的东西（院子的车、车库、围墙）永不隐藏；玩家在户外时也整栋不剔 ——
##      从窗外能看见的房间不该是空的。

const TICK := 0.2
const CONTAINERS := ["Furniture", "Props"]
const Rooms = preload("res://scripts/world/rooms.gd")

## 制作人 2026-10-07 判：「家具在我看它们时才加载出来，还一闪一闪」——这层省的毫秒不值那个体感。
## 默认关掉（机制与回归都留着，要重新打开只改这一句）。关掉时 refresh() 会把之前关掉的网格全部放回来。
static var enabled := false

## 观察量（回归据此断言"这套东西不是空转"）
static var recomputes := 0
static var peak_hidden := 0
static var hidden_now := 0
static var cullable := 0
static var worst_usec := 0.0

var _acc := 0.0
var _by_room := {}            # 房间名 -> Array[GeometryInstance3D]
var _edges_cache: Array = []


func _ready() -> void:
    collect()


## 归类只在关卡建好时做一次：家具不会自己搬家，门才会开合。
func collect() -> void:
    _by_room.clear()
    cullable = 0
    var root := get_parent()
    if root == null:
        return
    var nav := root.get_node_or_null("NavRegion")
    for cname in CONTAINERS:
        var cont := nav.get_node_or_null(NodePath(cname)) if nav != null else root.find_child(cname, true, false)
        if cont == null:
            continue
        for gi in _meshes_under(cont):
            var room := Rooms.room_at(gi.global_position)
            if room == "":
                continue                # 规则 3：拿不准的一律不剔
            if not _by_room.has(room):
                _by_room[room] = []
            _by_room[room].append(gi)
            cullable += 1


func _meshes_under(n: Node) -> Array:
    var out: Array = []
    var stack: Array[Node] = [n]
    while not stack.is_empty():
        var cur: Node = stack.pop_back()
        for c in cur.get_children():
            if c is GeometryInstance3D:
                out.append(c)
            stack.append(c)
    return out


func _physics_process(delta: float) -> void:
    _acc += delta
    if _acc < TICK:
        return
    _acc = 0.0
    var p := get_tree().get_first_node_in_group("player") as Node3D
    if p != null:
        refresh(p.global_position)


## 算一次可见集合并应用，返回这一轮隐藏了几个网格。
## 公开是因为回归要能直接问它"站在这儿该剔多少"，而不是靠等真帧后看画面。
func refresh(at: Vector3) -> int:
    var t0 := Time.get_ticks_usec()
    recomputes += 1
    if not enabled:
        # 关掉不等于"什么都不做"：以前关掉之前已经剔掉的那些必须放回来，
        # 否则家具会永久停在黑着的状态，看起来就像"东西没加载出来"。
        if hidden_now > 0:
            _show_all()
        worst_usec = maxf(worst_usec, float(Time.get_ticks_usec() - t0))
        return 0
    _edges_cache = Rooms.edges(get_tree().get_nodes_in_group("doors"))
    var seed := Rooms.room_at(at)
    var visible := {}
    var cull := seed != "" and seed != Rooms.OUTDOOR
    if cull:
        visible = Rooms.visible_from(seed, _edges_cache)
    var hidden := 0
    for room in _by_room.keys():
        var show := (not cull) or visible.has(room)
        for gi in _by_room[room]:
            if not is_instance_valid(gi):
                continue
            gi.visible = show
            if not show:
                hidden += 1
    hidden_now = hidden
    peak_hidden = maxi(peak_hidden, hidden)
    worst_usec = maxf(worst_usec, float(Time.get_ticks_usec() - t0))
    return hidden


## 把所有归过类的网格全部放回来（关档 / 回归收尾时用）
func _show_all() -> void:
    for room in _by_room.keys():
        for gi in _by_room[room]:
            if is_instance_valid(gi):
                gi.visible = true
    hidden_now = 0


## 回归用：某一间房被隐藏了没有
func room_hidden_count(room: String) -> int:
    if not _by_room.has(room):
        return -1
    var n := 0
    for gi in _by_room[room]:
        if is_instance_valid(gi) and not gi.visible:
            n += 1
    return n


func rooms_known() -> Array:
    return _by_room.keys()


func mesh_count_in(room: String) -> int:
    return (_by_room.get(room, []) as Array).size()
