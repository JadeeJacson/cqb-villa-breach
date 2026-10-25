extends RefCounted
## 噩梦档（vigilant）人质看守布点：纯几何 helper，节点创建留在各图 builder。
## 入口只有一个 arrange(root, hostages, make_guard) —— 其余档不调用这里，
## 人质照旧跪绑在原锚点（与「vigilant 键只出现在噩梦行」是同一道门）。
##
## 门后人质位 = 最近门洞中心 + 朝房间内 HOSTAGE_DOOR_D（开门视线上，第一眼看到）；
## 看守位 = 人质正后方 GUARD_BEHIND（人质挡枪线）。
## 派生点全部过 navmesh 吸附 + 胶囊碰撞，任何一步失败回退原锚点
## —— 宁可人盾摆不成，也不把人质/看守卡进家具里。
const DOOR_SEARCH_R := 12.0     # 找"这个房间那道门"的搜索半径（与 enemy.POST_DOOR_R 同源）
const HOSTAGE_DOOR_D := 1.1     # 人质离门洞中心多远：门后一步，开门第一眼
const GUARD_BEHIND := 0.55      # 看守在人质身后多远：人质胶囊 0.30，留半个身位挡枪线
const SNAP_MAX := 0.5           # navmesh 吸附容差：派生点离网面比这远就认为站不住


## 对已摆好位置的 TIED 人质列表（builder 刚 new 出来、还没 add_child 的）：
## 决定最终站位与看守位，并生成看守。返回生成的看守数。
## make_guard: Callable -> Node（各图传自己的 Enemy 子类工厂，villa 用 villa_mission_enemy）。
static func arrange(root: Node3D, hostages: Array, make_guard: Callable) -> int:
    var made := 0
    for h in hostages:
        var hh: Hostage = h as Hostage
        if hh == null or hh.state != Hostage.State.TIED:
            continue
        hh.stand_bound = true
        var plan := plan_for(root, hh.position)
        hh.position = plan["hostage"]
        var g: Node = make_guard.call()
        var ge := g as Enemy
        if ge == null:
            push_warning("HostageGuards: make_guard 工厂返回的不是 Enemy，看守未生成")
            continue
        ge.position = plan["guard"]
        ge.rotation.y = plan["yaw"]
        g.set_meta("shield_guard", true)
        # 绑定双向：看守死人质自动解绑（hostage._on_enemy_died）
        ge.set("hostage", hh)
        hh.guard = g
        # 看守是"表外明写"的据守者：hold + 哨位就是脚下，听见任何动静都不离岗
        ge.behavior = "hold"
        ge.patrol_points = [ge.position]
        root.add_child(g)
        made += 1
    return made


## 纯几何（可单测）：给一个人质锚点，算 {hostage, guard, yaw}。
## 找不到合适的门、或派生点站不住 → 原地布防（人质留在锚点，看守站他背后）。
static func plan_for(root: Node3D, at: Vector3) -> Dictionary:
    var door := _nearest_door_center(root, at)
    var into := Vector3.ZERO
    if door != Vector3.INF:
        into = Vector3(at.x - door.x, 0.0, at.z - door.z)
    if into.length() < 0.35:
        into = Vector3.BACK          # 门就在锚点上：随便朝屋里（回退路径会用原锚点）
    into = into.normalized()

    var h_pos := at
    if door != Vector3.INF:
        var cand := Vector3(door.x + into.x * HOSTAGE_DOOR_D, at.y,
                door.z + into.z * HOSTAGE_DOOR_D)
        var snapped := _snap(root, cand)
        if snapped != Vector3.INF and _capsule_free(root, snapped):
            h_pos = snapped

    # 看守：人质正后方；站不住就侧后 45° 两试，再不行贴 0.35m（几乎背靠背，仍挡枪线）
    var g_pos := Vector3.INF
    for off in [into * GUARD_BEHIND,
            (into + Vector3(-into.z, 0.0, into.x) * 0.7).normalized() * GUARD_BEHIND,
            (into + Vector3(into.z, 0.0, -into.x) * 0.7).normalized() * GUARD_BEHIND,
            into * 0.35]:
        var cand: Vector3 = h_pos + off
        var snapped := _snap(root, cand)
        if snapped != Vector3.INF and _capsule_free(root, snapped):
            g_pos = snapped
            break
    if g_pos == Vector3.INF:
        g_pos = h_pos + into * 0.35

    # 看守面向门（人质背对门）—— 开门第一眼：人质的脸，然后是他从人质肩后伸出的枪
    var yaw := 0.0
    if door != Vector3.INF:
        var to_door := Vector3(door.x - g_pos.x, 0.0, door.z - g_pos.z)
        if to_door.length_squared() > 0.04:
            yaw = atan2(to_door.x, to_door.z) + PI
    return {"hostage": h_pos, "guard": g_pos, "yaw": yaw}


## 同层最近那道门的洞中心（地面高度）。门组 group="doors"，与 enemy.nearest_door 同一套约定，
## 但这里拿不到 Enemy 实例（纯静态），楼层判定按高度差 2.2m 收口。
static func _nearest_door_center(root: Node3D, at: Vector3) -> Vector3:
    var best := Vector3.INF
    var best_d := DOOR_SEARCH_R
    var tree := root.get_tree()
    if tree == null:
        return Vector3.INF
    for n in tree.get_nodes_in_group("doors"):
        var d := n as Node3D
        if d == null:
            continue
        if absf(d.global_position.y - at.y) > 2.2:
            continue
        var c := d.call("opening_center") as Vector3
        if c == null:
            continue
        var dd := Vector2(c.x - at.x, c.z - at.z).length()
        if dd < best_d:
            best_d = dd
            best = c
    return best


## navmesh 吸附：离最近网点超过 SNAP_MAX 认为站不住（家具顶/墙里/网外）
static func _snap(root: Node3D, at: Vector3) -> Vector3:
    var map := root.get_world_3d().navigation_map
    var p := NavigationServer3D.map_get_closest_point(map, at)
    if Vector2(p.x - at.x, p.z - at.z).length() > SNAP_MAX or absf(p.y - at.y) > 0.8:
        return Vector3.INF
    return p


## 胶囊占位检查（墙 1 + 家具 4）：villa.fit_error 同款判据 —— 摆得进去才算这个点成立
static func _capsule_free(root: Node3D, at: Vector3) -> bool:
    var cap := CapsuleShape3D.new()
    cap.radius = 0.34
    cap.height = 1.8
    var q := PhysicsShapeQueryParameters3D.new()
    q.shape = cap
    q.collision_mask = 1 | 4
    q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.93)
    return root.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
