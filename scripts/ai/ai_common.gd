extends RefCounted
## ai_common.gd —— enemy/buddy 两个 AI 的**公共驾驶件**（5.1「抽公共 ai_common.gd」第一批）。
##
## 收编范围（2026-10-14）：避让采纳+顶住让路（steer）、卡住自救（unstuck_step）、
## 空位探针（clear_side / gap_at）、让路侧选择（yield_side）—— 这五段在两个文件里
## 是逐字相同的拷贝（buddy.gd 里三处「同 enemy.gd」注释自证）。
##
## 铁律：**搬家不改一个数值、不改一个分支顺序、不改一次状态写回的时机** ——
## verify 782 项 + probe_buddy 72 项是等价校验网，拆完逐项对比。
## 只收「逐字相同」的逻辑；任何一版独有的分支（enemy 的 giveup 放弃路径、
## buddy 的卡门开门尾段）都留在调用方，通过参数/返回值衔接。

# ---- 两边逐字相同的常量，从 enemy.gd / buddy.gd 收编到此（只此一份）----
const AVOID_KEEP_MIN := 0.25   # 避让安全速度低于想要的这个比例就当没解出解，退回原方向
const AVOID_STALL := 0.6       # 顶住同伴走不动超过这么久就开始让路
const AVOID_GIVE := 0.55       # 一次让路要持续这么久（一帧的侧身立刻被下一帧的顶人抵消）
const UNSTUCK_T := 0.75        # 攒够这么久「想走却走不动」就探真空位
const UNSTUCK_GIVE := 0.55     # 一次探位要持续这么久
const UNSTUCK_PROBE := 1.0     # 探左右有多少空位（胯部和胸口各打一条，取较近的）
const GIVEUP_AT_DISABLE := -1.0   # unstuck_step 的 giveup_at 传这个 = 没有"放弃路径"分支


## 避让采纳 + 顶住让路。
## 输入：dir 已归一的水平行进方向；want 是本帧"想去"的速度（dir*speed）；
##   avoid_fresh/avoid_vel 是引擎避让回调刚回的那条安全速度；
##   stall/give/side_now 是调用方的持续状态（本函数纯计算，不存状态，算完写回）；
##   priority 是导航避让优先级（时机按它错开，让优先级低的先让）；
##   velocity 是物理体当前速度（判 free_flow 用）；yield_side 是顶住时该往哪侧让。
## 返回 {want, stall, give, side_now} —— want 由调用方写进 velocity。
static func steer(dir: Vector3, speed: float, delta: float, want: Vector3,
        avoid_fresh: bool, avoid_vel: Vector3,
        stall: float, give: float, side_now: float,
        priority: float, velocity: Vector3, yield_side: float) -> Dictionary:
    if avoid_fresh and avoid_vel.length() >= AVOID_KEEP_MIN * speed:
        want = Vector3(avoid_vel.x, 0.0, avoid_vel.z)
    if speed > 0.3:
        # 上一帧被顶到走不动就攒时间，攒够（按避让优先级错开时机）就侧身让开半边——
        # 但让路得持续一段，不是顶住时抖一下：实测一帧的侧身立刻被下一帧的顶人抵消，
        # 两个人能这样耗六七秒。走通了就自己收，免得一直侧着飘。
        var free_flow := Vector3(velocity.x, 0.0, velocity.z).length() > 0.7 * speed
        if give > 0.0 and free_flow:
            give = 0.0
        if give > 0.0:
            give -= delta
            stall = 0.0
            want = (dir * 0.25 + dir.cross(Vector3.UP) * side_now).normalized() * speed
        elif free_flow:
            stall = 0.0
        else:
            stall += delta
            if stall > AVOID_STALL * priority:
                side_now = yield_side
                give = AVOID_GIVE
                stall = 0.0
                want = (dir * 0.25 + dir.cross(Vector3.UP) * side_now).normalized() * speed
    return {"want": want, "stall": stall, "give": give, "side_now": side_now}


## 卡住自救：让过一轮路还是走不动，挡在前面的就不是同伴 —— 矮家具只到胸口射线以下、
## NavMesh 又常在墙角贴着边。探一个真空位挪过去；giveup_at > 0 且还走不动就报放弃
## （调用方负责 _nav_active=false 与自己的计数器——giveup 的落地动作两边不同）。
## 返回 {want_override: Vector3(可能为零向量=不改), stuck_total, unstuck, unstuck_dir,
##       fired: bool(这一帧触发了探位), giveup: bool}
static func unstuck_step(dir: Vector3, speed: float, delta: float, velocity: Vector3,
        stuck_total: float, unstuck: float, unstuck_dir: Vector3,
        clear_side_fn: Callable, giveup_at: float) -> Dictionary:
    var out := {"want_override": Vector3.ZERO, "stuck_total": stuck_total,
        "unstuck": unstuck, "unstuck_dir": unstuck_dir, "fired": false, "giveup": false}
    var flowing := speed > 0.3 and Vector3(velocity.x, 0.0, velocity.z).length() > 0.7 * speed
    stuck_total = 0.0 if (flowing or speed <= 0.3) else stuck_total + delta
    var want_override := Vector3.ZERO
    var has_override := false
    if unstuck > 0.0:
        unstuck -= delta
        if not flowing:
            want_override = unstuck_dir * speed
            has_override = true
    elif stuck_total > UNSTUCK_T:
        unstuck = UNSTUCK_GIVE
        unstuck_dir = clear_side_fn.call(dir)
        want_override = unstuck_dir * speed
        has_override = true
        out["fired"] = true
    if giveup_at > 0.0 and stuck_total > giveup_at:
        unstuck = 0.0
        stuck_total = 0.0
        out["giveup"] = true
    out["want_override"] = want_override if has_override else Vector3.ZERO
    out["has_override"] = has_override
    out["stuck_total"] = stuck_total
    out["unstuck"] = unstuck
    out["unstuck_dir"] = unstuck_dir
    return out


## 站着不动的那些帧也得把物理走完（_hold/_decelerate 的公共前提说明，无逻辑）。
## ---- 空位探针 ----

## 左右斜前和身后各探一遍，挑最空的（斜前方加分，别一卡住就全在原地后退）。
static func clear_side(pos: Vector3, dir: Vector3, gap_fn: Callable) -> Vector3:
    var lateral := dir.cross(Vector3.UP)
    var best := -dir
    var best_score := float(gap_fn.call(-dir))
    for s in [1.0, -1.0]:
        var cand: Vector3 = (dir * 0.45 + lateral * s).normalized()
        var score := float(gap_fn.call(cand)) + 0.2
        if score > best_score:
            best_score = score
            best = cand
    return best


## 胯部＋胸口两个高度都探：只看胸口会漏掉把 AI 顶住的那些矮东西。
static func gap_h2(space: PhysicsDirectSpaceState3D, pos: Vector3, side: Vector3,
        exclude_rid: RID) -> float:
    var low := gap_at(space, pos + Vector3(0, 0.35, 0), side, exclude_rid)
    var high := gap_at(space, pos + Vector3(0, 1.0, 0), side, exclude_rid)
    return minf(low, high)


static func gap_at(space: PhysicsDirectSpaceState3D, from: Vector3, side: Vector3,
        exclude_rid: RID) -> float:
    var q := PhysicsRayQueryParameters3D.create(from, from + side * UNSTUCK_PROBE, 1 | 2 | 4 | 8)
    q.exclude = [exclude_rid]
    var hit: Dictionary = space.intersect_ray(q)
    return UNSTUCK_PROBE if hit.is_empty() else from.distance_to(hit.position)


## 顶住之后往哪一侧让：优先顺着避让系统那条安全速度的横向分量走（弱到不能整条采纳时，
## 它指的方向通常还是唯一走得通的缝）；它什么都没说才退回各自随机定的一侧。
static func yield_side(dir: Vector3, avoid_vel: Vector3, fallback: float) -> float:
    var lateral := avoid_vel - dir * avoid_vel.dot(dir)
    if lateral.length() < 0.05:
        return fallback
    return 1.0 if lateral.dot(dir.cross(Vector3.UP)) > 0.0 else -1.0


## Shared blocked-door lookup. Never use decorative/aim yaw when travel is known.
static func blocking_door(body: CharacterBody3D, walk_dir: Vector3, reach: float = 1.5) -> Door:
    for i in body.get_slide_collision_count():
        var collider := body.get_slide_collision(i).get_collider()
        if collider != null and collider.has_meta("door"):
            var contact := collider.get_meta("door") as Door
            if contact != null: return contact
    var forward := Vector3(walk_dir.x, 0.0, walk_dir.z)
    if forward.length_squared() < .001: forward = -body.global_transform.basis.z
    var origin := body.global_position + Vector3.UP
    var query := PhysicsRayQueryParameters3D.create(origin, origin + forward.normalized() * reach, 1 | 4)
    var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
    if not hit.is_empty() and hit.collider.has_meta("door"):
        return hit.collider.get_meta("door") as Door
    return null


## Open a closed/narrow blocker; close a fully open leaf obstructing another path.
## A civilian can operate a handle but never receives tactical lock-breaching power.
static func resolve_blocking_door(body: CharacterBody3D, walk_dir: Vector3, can_breach: bool = true) -> Dictionary:
    var door := blocking_door(body, walk_dir)
    if door == null: return {"door": null, "action": &"none", "retreat": Vector3.ZERO}
    if door.locked and not can_breach:
        return {"door": door, "action": &"locked", "retreat": Vector3.ZERO}
    var action := door.ai_clear_way(body.global_position)
    if action == &"close" and not door.is_busy and door.doorway_occupied():
        # Closing a narrow leaf was refused by the occupancy guard. Continue
        # pushing the existing leaf, instead of repeatedly requesting that close.
        door.ai_open(body.global_position)
        action = &"open"
    elif action == &"none" and door.is_open:
        # A fully-open leaf can obstruct a different corridor than its portal.
        door.ai_close()
        action = &"close" if door.is_busy else &"wait_clear"
    var retreat := Vector3.ZERO
    if action == &"wait_clear" or (door.is_busy and door.has_meta("ai_open_from") and door._panel_pose_occupied(move_toward(door._a, door._target, door._rate / 60.0), body)):
        retreat = door_retreat(body, door)
    return {"door": door, "action": action, "retreat": retreat}


## Physical back/side-step only: check real capsule sweep and floor support.
## No teleports, collision toggles, nav target deletion, or fake reached flag.
static func door_retreat(body: CharacterBody3D, door: Door) -> Vector3:
    var away := body.global_position - door.opening_center()
    away.y = 0
    if away.length_squared() < .001: away = body.global_transform.basis.z
    away = away.normalized()
    var space := body.get_world_3d().direct_space_state
    for side: Vector3 in [away, Vector3(away.z,0,-away.x), Vector3(-away.z,0,away.x)]:
        if body.test_move(body.global_transform, side * 1.0): continue
        var end := body.global_position + side * 1.0
        var ray := PhysicsRayQueryParameters3D.create(end + Vector3.UP * .35, end + Vector3.DOWN * .6, 1)
        var floor_hit := space.intersect_ray(ray)
        if floor_hit.is_empty(): continue
        if (floor_hit.normal as Vector3).y < .7: continue
        return side
    return Vector3.ZERO


## Advance the deliberate door back-step independently of ordinary RVO free-flow
## cancellation. A single successful centimetre must not cancel the retreat.
## Stop after 0.9m actual displacement; collision/gravity remain authoritative.
static func step_door_retreat(body: CharacterBody3D, direction: Vector3, origin: Vector3, speed: float, delta: float) -> bool:
    var remaining := .9 - maxf(0.0,(body.global_position-origin).dot(direction))
    if remaining <= .025: return false
    var want := direction * minf(maxf(speed,1.5),remaining/maxf(delta,.001))
    if body.get("_nav") != null: body.get("_nav").velocity = want
    body.velocity.x = want.x;body.velocity.z = want.z
    body.velocity.y -= 18.0 * delta
    body.move_and_slide()
    return (body.global_position-origin).dot(direction) < .875


## 点可视原语（P4-3 F2）：from→to 直线无遮挡（命中点距目标 ≤0.35m 算通，
## 近到 0.2m 内直接算通）。Enemy._sees_point 用它；「看人」的身份判定
## （如 Buddy 要求命中体就是目标本人）是另一层语义，不在这里。
static func ray_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int) -> bool:
    var d := to - from
    var dist := d.length()
    if dist < 0.2:
        return true
    var q := PhysicsRayQueryParameters3D.create(from, to, mask)
    var hit := space.intersect_ray(q)
    if hit.is_empty():
        return true
    return (hit["position"] as Vector3).distance_to(from) > dist - 0.35


## step_door_retreat 的通用版（躲雷用）：沿 direction 从 origin 最多撤 max_dist。
## 同样是独立于导航的直给速度步进，碰撞/重力为准；到达距离上限返回 false。
static func step_flee(body: CharacterBody3D, direction: Vector3, origin: Vector3, max_dist: float, speed: float, delta: float) -> bool:
    var remaining := max_dist - maxf(0.0,(body.global_position-origin).dot(direction))
    if remaining <= .025: return false
    var want := direction * minf(maxf(speed,1.5),remaining/maxf(delta,.001))
    if body.get("_nav") != null: body.get("_nav").velocity = want
    body.velocity.x = want.x;body.velocity.z = want.z
    body.velocity.y -= 18.0 * delta
    body.move_and_slide()
    return (body.global_position-origin).dot(direction) < max_dist - .025
