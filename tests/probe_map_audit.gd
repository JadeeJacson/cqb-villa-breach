extends Node3D
## Exploratory map audit, NOT a map acceptance suite. Use tests/run_regression.py --suites map_audit.
## Raw vertices, static AABBs and single rays produce review candidates, not confirmed defects.
## Logs retain native errors; the external runner rejects errors even when Godot exits zero.
## Standing profile matches the real Player collider; closed door leaves are audited separately.
## Usage: python3 tests/run_regression.py --godot /path/to/godot --suites map_audit

const Missions = preload("res://scripts/world/missions.gd")
const NavContract = preload("res://tests/support/nav_audit_contract.gd")

const PLAYER_R := 0.34
const PLAYER_H := 1.80                 # 实际站立胶囊总高；不偷偷缩短探针来消红
const BAND_PASS := 0.06                # 洞内可站位带宽下限：低于这个数就是过不去
const SEED := 20261005                 # 与回归同一份布点种子

var _want: Array[int] = [0, 1, 2, 3]
var _only: Dictionary = {}
var _map_id := -1
var _map_name := ""
var _bodies: Array = []                # {"n","aabb","layer","kind","zone"}
var _nav_pts: Array = []               # 导航格（NavMesh 顶点，0.05m 去重）
var _counts: Dictionary = {}
var _shown: Dictionary = {}
var _findings: Array[Dictionary] = []
var _completed_maps: Array[int] = []
var _fatal_errors: Array[String] = []
var _query_counts: Dictionary = {}
var _query_failures: Array[Dictionary] = []
var _samples: Dictionary = {}
var _completed_checks: Dictionary = {}
var _trace_paths := false
var _caps := {"doors": 40, "cover": 20, "threshold": 20, "navfit": 26, "islands": 26,
        "anchors": 34, "holes": 20, "edges": 34, "overlap": 36, "swing": 30}


func _ready() -> void:
    _parse_args()
    _run()


func _parse_args() -> void:
    for a in OS.get_cmdline_user_args():
        var s := String(a)
        if s.begins_with("--maps="):
            _want.clear()
            for part in s.substr(7).split(","):
                if not part.is_valid_int() or int(part) < 0 or int(part) >= Missions.count():
                    _fatal("invalid_map=" + part)
                elif not _want.has(int(part)):
                    _want.append(int(part))
            if _want.is_empty():
                _fatal("no_maps_requested")
        elif s.begins_with("--only="):
            for part in s.substr(7).split(","):
                if not _caps.has(String(part)):
                    _fatal("invalid_category=" + part)
                else:
                    _only[String(part)] = true
        elif s == "--trace-paths":
            _trace_paths = true
        else:
            _fatal("invalid_argument=" + s)


func _want_check(cat: String) -> bool:
    return _only.is_empty() or _only.has(cat)


func _run() -> void:
    print("======== 地图几何体检 ========")
    print("胶囊 r=%.2f h=%.2f ｜ 带宽判据 %.2f ｜ 种子 %d" % [PLAYER_R, PLAYER_H, BAND_PASS, SEED])
    if _fatal_errors.is_empty():
        for mid in _want:
            await _audit(int(mid))
    print("")
    print("======== 候选摘要组数（不是确认缺陷总数）========")
    for mid in _want:
        var line := "图 %d %s：" % [int(mid), _Missions_name(int(mid))]
        for cat in ["doors", "threshold", "navfit", "islands", "anchors", "cover", "holes", "edges", "overlap", "swing"]:
            var key := "%d:%s" % [int(mid), String(cat)]
            if _counts.has(key):
                line += " %s=%d" % [String(cat), int(_counts[key])]
        print(line)
    var categories: Array = _caps.keys() if _only.is_empty() else _only.keys()
    categories.sort()
    var report := {"protocol": 1, "requested_categories": categories, "completed_checks": _completed_checks, "requested_maps": _want, "completed_maps": _completed_maps,
        "map_acceptance": "not_assessed", "fatal_errors": _fatal_errors,
        "candidate_groups": _counts, "findings": _findings, "query_counts": _query_counts,
        "query_failures": _query_failures, "samples": _samples,
        "engine_error_gate": "external_runner_required"}
    print("[MAP-AUDIT] " + JSON.stringify(report))
    get_tree().quit(0 if _fatal_errors.is_empty() else 1)


func _fatal(message: String) -> void:
    _fatal_errors.append(message)
    print("[FAIL] audit ", message)


static func _Missions_name(i: int) -> String:
    return String(Missions.at(i)["name"])


# ============================================================
#  一张图的完整流程
# ============================================================

func _audit(mid: int) -> void:
    _map_id = mid
    _map_name = _Missions_name(mid)
    GameState.mission = mid
    GameState.difficulty = 1
    GameState.level_variant = 0
    GameState.op = 0
    GameState.pending_seed = SEED      # 商场图按种子抽入口，不钉死就是两轮两张图
    GameState.suppressor = false

    var host := Node3D.new()
    host.name = "Level%d" % mid
    add_child(host)
    var map: GDScript = Missions.builder(mid)
    var nav_region: NavigationRegion3D = null
    if map.has_method("initialize"):
        # 新式 builder（motel_ring/classroom）：initialize 一体完成装配+烘焙。
        var built: Dictionary = await map.initialize(host)
        if not built.get("ok", false):
            _fatal("map=%d initialize=%s" % [mid, String(built.get("error", ""))])
            await _dispose_host(host)
            return
        var regions := host.find_children("*", "NavigationRegion3D", true, false)
        nav_region = regions[0] as NavigationRegion3D if regions.size() > 0 else null
    else:
        map.build(host)
        await get_tree().physics_frame
        await get_tree().physics_frame
        map.bake_nav(host)
        nav_region = host.get_meta("nav_region") as NavigationRegion3D
    var ready := await NavContract.wait_for_region(nav_region)
    if not ready["ready"]:
        _fatal("map=%d readiness=%s" % [mid, String(ready["reason"])])
        await _dispose_host(host)
        return
    _samples["%d:readiness" % mid] = ready
    map.spawn_enemies(host, SEED, GameState.diff_cfg())
    map.spawn_hostages(host, SEED)
    map.spawn_evidence(host, SEED)
    # Nav is queryable before spawning. These frames only register new physical colliders.
    for i in 2:
        await get_tree().physics_frame

    _gather(host)
    _gather_nav_points(host)
    var entry := _entry_of(map, host)

    print("")
    print("################ 图 %d「%s」################" % [mid, _map_name])
    print("  静态体 %d ｜ 导航格 %d ｜ 门 %d ｜ 出生点 %s" % [
        _bodies.size(), _nav_pts.size(), get_tree().get_nodes_in_group("doors").size(), _f(entry)])

    # 出生点自己站不站得下、脚下有没有地
    var sp := _space()
    var eh := _capsule_hits(sp, entry, PLAYER_R, PLAYER_H, 1)
    if not eh.is_empty():
        print("  ！出生点 %s 站不下：%s" % [_f(entry), _list(_hits_names(eh))])
    if _ground_y(sp, entry) < -90.0:
        print("  ！出生点 %s 脚下没有地面" % _f(entry))

    _completed_checks[str(mid)] = []
    if _want_check("doors"):
        _check_doors()
        (_completed_checks[str(mid)] as Array).append("doors")
    if _want_check("threshold"):
        _check_thresholds()
        (_completed_checks[str(mid)] as Array).append("threshold")
    if _want_check("navfit"):
        _check_nav_fit()
        (_completed_checks[str(mid)] as Array).append("navfit")
    if _want_check("islands"):
        _check_islands(entry)
        (_completed_checks[str(mid)] as Array).append("islands")
    if _want_check("anchors"):
        _check_anchors(entry, host, map)
        (_completed_checks[str(mid)] as Array).append("anchors")
    if _want_check("cover"):
        _check_cover()
        (_completed_checks[str(mid)] as Array).append("cover")
    if _want_check("holes"):
        _check_holes()
        (_completed_checks[str(mid)] as Array).append("holes")
    if _want_check("edges"):
        _check_edges()
        (_completed_checks[str(mid)] as Array).append("edges")
    if _want_check("overlap"):
        _check_overlap()
        (_completed_checks[str(mid)] as Array).append("overlap")
    if _want_check("swing"):
        _check_swing()
        (_completed_checks[str(mid)] as Array).append("swing")

    _completed_maps.append(mid)
    await _dispose_host(host)


func _dispose_host(host: Node3D) -> void:
    if Effects.level_root == host:
        Effects.level_root = null
    remove_child(host)
    host.queue_free()
    for i in 4:
        await get_tree().physics_frame


func _entry_of(map: GDScript, host: Node3D) -> Vector3:
    if map.has_method("get_player_entry"):
        return map.get_player_entry()
    if map.has_method("get_player_entry_for"):
        # 状态按 initialize 的 root 存（classroom/tv_station 都是）：必须问建图用的
        # host，问 current_scene（探针自己）只会拿到空状态、入口落回原点。
        return map.get_player_entry_for(host)
    return map.PLAYER_ENTRY


func _head(t: String) -> void:
    print("  ── %s" % t)


# ============================================================
#  采集
# ============================================================

func _gather(host: Node3D) -> void:
    _bodies.clear()
    _walk(host, host)


func _walk(host: Node3D, n: Node) -> void:
    for c in n.get_children():
        if c is StaticBody3D:
            var b := c as StaticBody3D
            var ab := _body_aabb(b)
            if ab.size.length() > 0.001:
                _bodies.append({"n": b, "aabb": ab, "layer": int(b.collision_layer),
                        "kind": _kind(b), "zone": _zone(host, b)})
        _walk(host, c)


func _body_aabb(b: StaticBody3D) -> AABB:
    var out := AABB()
    var any := false
    if b == null:
        return out
    for c in b.get_children():
        if c is CollisionShape3D:
            var cs := c as CollisionShape3D
            if cs.shape == null:
                continue
            var sa := _shape_aabb(cs.shape)
            if sa.size.length() <= 0.0001:
                sa = AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.1, 0.1, 0.1))
            var xf := _xform_aabb(cs.global_transform, sa)
            if not any:
                out = xf
                any = true
            else:
                out = out.merge(xf)
    return out


## 形状的外接盒（本地系）。这个构建里 Shape3D 没有 get_aabb()（API 自查实测），
## 所以按具体形状类各算各的；问不到的类返回空盒，由调用方兜掉。
func _shape_aabb(sh: Shape3D) -> AABB:
    if sh is BoxShape3D:
        var s := (sh as BoxShape3D).size
        return AABB(-s * 0.5, s)
    if sh is CapsuleShape3D:
        var cp := sh as CapsuleShape3D
        var h := cp.height
        var r := cp.radius
        return AABB(Vector3(-r, -h * 0.5, -r), Vector3(r * 2.0, h, r * 2.0))
    if sh is CylinderShape3D:
        var cy := sh as CylinderShape3D
        return AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius),
                Vector3(cy.radius * 2.0, cy.height, cy.radius * 2.0))
    if sh is SphereShape3D:
        var rs := (sh as SphereShape3D).radius
        return AABB(Vector3(-rs, -rs, -rs), Vector3(rs * 2.0, rs * 2.0, rs * 2.0))
    if sh is ConvexPolygonShape3D:
        return _points_aabb((sh as ConvexPolygonShape3D).points)
    if sh is ConcavePolygonShape3D:
        return _points_aabb((sh as ConcavePolygonShape3D).faces)
    return AABB()


func _points_aabb(pts: PackedVector3Array) -> AABB:
    if pts.size() == 0:
        return AABB()
    var mn := pts[0]
    var mx := pts[0]
    for p in pts:
        mn = mn.min(p)
        mx = mx.max(p)
    return AABB(mn, mx - mn)


func _xform_aabb(t: Transform3D, a: AABB) -> AABB:
    var out := AABB(t * a.position, Vector3.ZERO)
    for i in 8:
        var c := a.position + Vector3(float(i & 1) * a.size.x,
                float((i >> 1) & 1) * a.size.y, float((i >> 2) & 1) * a.size.z)
        out = out.expand(t * c)
    return out


func _kind(b: StaticBody3D) -> String:
    if b.has_meta("door"):
        return "门板"
    var k := str(b.get_meta("kit", ""))
    if k != "":
        return "家具[" + k + "]"
    var p := str(b.get_meta("prop", ""))
    if p != "":
        return "道具[" + p + "]"
    var s := str(b.get_meta("surf", ""))
    if s != "":
        return "地面[" + s + "]"
    if bool(b.get_meta("thin_wall", false)):
        return "薄墙"
    return "墙体"


func _zone(host: Node3D, n: Node) -> String:
    var parts: Array[String] = []
    var p := n
    while p != null and p != host:
        var nm := String(p.name)
        if not nm.begins_with("@"):
            parts.push_front(nm)
        p = p.get_parent()
    if parts.is_empty():
        return "主体"
    var lim := 2 if parts.size() > 2 else parts.size()
    return _join(parts.slice(0, lim), "/")


func _gather_nav_points(host: Node3D) -> void:
    _nav_pts.clear()
    var nav: NavigationRegion3D = null
    if host.has_meta("nav_region"):
        nav = host.get_meta("nav_region") as NavigationRegion3D
    if nav == null:
        nav = _first_nav_region(host)
    if nav == null:
        _fatal("map=%d missing_navigation_region" % _map_id)
        return
    var nm: NavigationMesh = nav.navigation_mesh
    var raw: PackedVector3Array = nm.get_vertices()
    var seen := {}
    for local_vertex in raw:
        var v: Vector3 = nav.global_transform * local_vertex
        var key := "%d|%d|%d" % [int(roundf(v.x * 20.0)), int(roundf(v.y * 20.0)), int(roundf(v.z * 20.0))]
        if seen.has(key):
            continue
        seen[key] = true
        _nav_pts.append(v)
    print("  NavMesh 多边形 %d ｜ 顶点 %d（去重后 %d）" % [nm.get_polygon_count(), raw.size(), _nav_pts.size()])


func _first_nav_region(host: Node3D) -> NavigationRegion3D:
    var stack: Array = [host]
    while not stack.is_empty():
        var n := stack.pop_back() as Node
        if n is NavigationRegion3D:
            return n as NavigationRegion3D
        for c in n.get_children():
            stack.append(c)
    return null


# ============================================================
#  物理查询小工具
# ============================================================

func _space() -> PhysicsDirectSpaceState3D:
    return get_world_3d().direct_space_state


func _nav_rid() -> RID:
    return get_world_3d().navigation_map


## 脚底在 feet 的一只胶囊撞到什么（mask 1＝静态几何+家具，不含门板层 4）
func _capsule_hits(sp: PhysicsDirectSpaceState3D, feet: Vector3, r: float, h: float, mask: int) -> Array:
    var q := PhysicsShapeQueryParameters3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = r
    cap.height = h
    q.shape = cap
    q.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (h * 0.5 + 0.02))
    q.collision_mask = mask
    q.collide_with_bodies = true
    q.collide_with_areas = false
    return sp.intersect_shape(q, 8)


## 站位点的脚底标高：以给定 y 往下 1.3m 找地面（找不到给 NaN，由调用方判「没有地面」）。
## 门口探针原来一律用门轴 y 当脚底，地下的门（门槛低于门轴 0.13m）就把地板读成了障碍。
func _feet_y(sp: PhysicsDirectSpaceState3D, at: Vector3) -> float:
    var hit := _ray(sp, Vector3(at.x, at.y + 0.7, at.z), Vector3(at.x, at.y - 1.3, at.z), 1, false)
    if hit.is_empty():
        return NAN
    return (hit["position"] as Vector3).y


## Three states: missing support is neither clear nor blocked. Never treat missing data as success.
func _fit_at(sp: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
    var fy := _feet_y(sp, at)
    if not is_finite(fy):
        return {"status": "no_floor", "hits": []}
    var hits := _capsule_hits(sp, Vector3(at.x, fy, at.z), PLAYER_R, PLAYER_H, 1)
    return {"status": "clear" if hits.is_empty() else "blocked", "hits": hits, "feet_y": fy}


## box 形状在给定姿态下撞到什么（门板扫掠用）
func _box_hits(sp: PhysicsDirectSpaceState3D, center: Vector3, rot_y: float, size: Vector3, mask: int) -> Array:
    var q := PhysicsShapeQueryParameters3D.new()
    var b := BoxShape3D.new()
    b.size = size
    q.shape = b
    q.transform = Transform3D(Basis(Vector3.UP, rot_y), center)
    q.collision_mask = mask
    q.collide_with_bodies = true
    q.collide_with_areas = false
    return sp.intersect_shape(q, 8)


func _ray(sp: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, areas: bool) -> Dictionary:
    var q := PhysicsRayQueryParameters3D.new()
    q.from = from
    q.to = to
    q.collision_mask = mask
    q.collide_with_bodies = true
    q.collide_with_areas = areas
    return sp.intersect_ray(q)


func _f(v: Vector3) -> String:
    return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]


func _join(arr: Array, sep: String) -> String:
    var s := ""
    for i in arr.size():
        s += String(arr[i])
        if i < arr.size() - 1:
            s += sep
    return s


func _list(arr: Array) -> String:
    return _join(arr, "、")


func _hit_names(hits: Array) -> Array:
    var out: Array = []
    for h in hits:
        var nm := _desc(h as Dictionary)
        if not out.has(nm):
            out.append(nm)
    return out


## 一次命中的可读身份：种类 @ 所在容器 中心 顶高
func _desc(hit: Dictionary) -> String:
    var col = hit.get("collider")
    if col == null:
        return "<无实体>"
    for b in _bodies:
        var rec := b as Dictionary
        if rec["n"] == col:
            var ab: AABB = rec["aabb"]
            return "%s@%s 中心%s 顶%.2f" % [String(rec["kind"]), String(rec["zone"]),
                    _f(ab.get_center()), ab.end.y]
    var n := col as Node3D
    if n == null:
        return "<%s>" % str(col)
    return "<%s> %s" % [str(n.get_class()), _f(n.global_position)]


func _hits_names(hits: Array) -> Array:
    return _hit_names(hits)


## 命中列表里的「门所在那一堵墙」要摘掉：门板本来就嵌在墙厚里，扫掠时第一帧就贴着自己的
## 墙段，报出来全是噪声。判据是这堵墙的外接盒套住了门轴上方 0.5m 那个点。
func _is_own_wall(hit: Dictionary, anchor: Vector3) -> bool:
    var col = hit.get("collider")
    for b in _bodies:
        var rec := b as Dictionary
        if rec["n"] == col:
            var ab: AABB = (rec["aabb"] as AABB).grow(0.06)
            return ab.has_point(anchor)
    return false


func _hit_names_excl(hits: Array, anchor: Vector3) -> Array:
    var out: Array = []
    for h in hits:
        var hd := h as Dictionary
        if _is_own_wall(hd, anchor):
            continue
        var nm := _desc(hd)
        if not out.has(nm):
            out.append(nm)
    return out


func _say(cat: String, msg: String) -> void:
    _findings.append({"map": _map_id, "category": cat, "classification": "candidate", "message": msg})
    var key := "%d:%s" % [_map_id, cat]
    _counts[key] = int(_counts.get(key, 0)) + 1
    var shown := int(_shown.get(key, 0))
    var cap := int(_caps.get(cat, 20))
    if shown < cap:
        _shown[key] = shown + 1
        print("     · %s" % msg)
    elif shown == cap:
        _shown[key] = shown + 1
        print("     · …（%s 类还有更多，只列前 %d 条）" % [cat, cap])


# ============================================================
#  一、门口净空
# ============================================================

func _check_doors() -> void:
    _head("一、门口净空：洞内可站位带宽 + 门内外 0.5/1.0m")
    var sp := _space()
    var ds := get_tree().get_nodes_in_group("doors")
    var clear_all := 0
    var impassable := 0
    for d in ds:
        var door := d as Door
        if door == null or not door.is_inside_tree():
            continue
        var w := float(door.get("_width"))
        var br := float(door.get("_base_rot"))
        var bas := Basis(Vector3.UP, br)
        var u: Vector3 = bas.x
        var nr: Vector3 = bas.z
        var hinge := door.global_position
        var mid := hinge + u * (w * 0.5)

        # 洞内：胶囊中心沿门洞方向平移，量「能连续站下的带宽」；脚底标高逐点现问地面
        var run := 0.0
        var best := 0.0
        var no_ground := false
        var t := 0.04
        while t <= w - 0.04:
            var fit := _fit_at(sp, hinge + u * t)
            if fit["status"] == "clear":
                run += 0.08
                if run > best:
                    best = run
            else:
                run = 0.0
            t += 0.08
        if is_nan(_feet_y(sp, mid)):
            no_ground = true
        if best >= w - 0.75:
            clear_all += 1

        var msgs: Array[String] = []
        if no_ground:
            impassable += 1
            msgs.append("洞口里没有地面（悬空门洞）")
        elif best < BAND_PASS:
            impassable += 1
            var bn := _hit_names(_fit_at(sp, mid)["hits"])
            msgs.append("洞内带宽 %.2fm（门宽 %.2f）（待角色穿门复核），采样碰撞物：%s" % [best, w, _list(bn)])
        elif best < 0.15:
            msgs.append("洞内只剩 %.2fm 可站位，很挤" % best)
        for depth in [-1.0, -0.5, 0.5, 1.0]:
            var p: Vector3 = mid + nr * depth
            var fy := _feet_y(sp, p)
            if is_nan(fy):
                msgs.append("门侧 %.1fm 未找到支撑面，不能算可站位" % depth)
                continue
            var hs := _capsule_hits(sp, Vector3(p.x, fy, p.z), PLAYER_R, PLAYER_H, 1)
            if hs.is_empty():
                continue
            # 小体积复测只是定位线索，不代表玩家可以缩小体积穿门。
            var hard := not _capsule_hits(sp, Vector3(p.x, fy, p.z), 0.18, 1.2, 1).is_empty()
            var lab := "里"
            if depth > 0.0:
                lab = "外"
            msgs.append("%s %.1fm 站不下%s：%s" % [lab, absf(depth), "" if hard else "（仅标准体积碰撞）", _list(_hit_names(hs))])
        if msgs.is_empty():
            continue
        _say("doors", "门 %s 宽%.2f ｜ %s" % [_f(hinge), w, _join(msgs, "；")])
    print("     门 %d 扇：完全通畅 %d ｜ 过不去 %d" % [ds.size(), clear_all, impassable])


# ============================================================
#  二、门槛高差
# ============================================================

func _check_thresholds() -> void:
    _head("二、门槛：洞口两侧地面高差 >0.12m 的坎")
    var sp := _space()
    for d in get_tree().get_nodes_in_group("doors"):
        var door := d as Door
        if door == null:
            continue
        var w := float(door.get("_width"))
        var br := float(door.get("_base_rot"))
        var bas := Basis(Vector3.UP, br)
        var nr: Vector3 = bas.z
        var mid := door.global_position + bas.x * (w * 0.5)
        var a := _ground_y(sp, mid - nr * 0.45)
        var b := _ground_y(sp, mid + nr * 0.45)
        if a < -90.0 or b < -90.0:
            var sa := "无地面"
            if a > -90.0:
                sa = "%.2f" % a
            var sb := "无地面"
            if b > -90.0:
                sb = "%.2f" % b
            _say("threshold", "门 %s 一侧根本没有地面（%s / %s）" % [_f(mid), sa, sb])
            continue
        if absf(a - b) > 0.12:
            _say("threshold", "门 %s 两侧高差 %.2fm（%.2f ↔ %.2f）" % [_f(mid), absf(a - b), a, b])


func _ground_y(sp: PhysicsDirectSpaceState3D, at: Vector3) -> float:
    for mask in [1, 1 | 4]:
        var hit := _ray(sp, at + Vector3.UP * 1.2, at + Vector3.DOWN * 1.6, mask, false)
        if not hit.is_empty():
            return (hit["position"] as Vector3).y
    return -100.0


# ============================================================
#  三、导航格能不能站下玩家
# ============================================================

func _check_nav_fit() -> void:
    _head("三、导航顶点胶囊碰撞候选（顶点不等于可站脚点）")
    var sp := _space()
    var by_blocker := {}
    var bad_cells := 0
    var hard_cells := 0
    for p in _nav_pts:
        var v := p as Vector3
        var feet: Vector3 = v + Vector3.DOWN * 0.02
        var hits := _capsule_hits(sp, feet, PLAYER_R, PLAYER_H, 1)
        if hits.is_empty():
            continue
        bad_cells += 1
        # 小体积复测只用于候选排序；玩家胶囊转身不会变窄，不能据此声称可以侧身通过。
        var hard := not _capsule_hits(sp, feet, 0.18, 1.2, 1).is_empty()
        if hard:
            hard_cells += 1
        for h in hits:
            var key := _desc(h as Dictionary)
            var rec = by_blocker.get(key)
            if rec == null:
                by_blocker[key] = {"n": 1, "hard": 1 if hard else 0, "at": _f(v)}
            else:
                rec["n"] = int(rec["n"]) + 1
                if hard:
                    rec["hard"] = int(rec["hard"]) + 1
    print("     导航格 %d 个，站不下 %d 个（其中硬堵 %d 个）" % [_nav_pts.size(), bad_cells, hard_cells])
    for rec in _ranked(by_blocker, 26):
        _say("navfit", "挡 %d 格（硬堵 %d）｜ %s ｜ 例 %s" % [
            int(rec["n"]), int(rec.get("hard", 0)), String(rec["k"]), String(rec["at"])])


func _by_count(a, b) -> bool:
    return int(a["n"]) > int(b["n"])


## 把 {键: {"n":..,"at":..}} 汇成带身份的记录并按命中数从大到小排
func _ranked(by: Dictionary, cap: int) -> Array:
    var arr: Array = []
    for k in by.keys():
        var rec := by[k] as Dictionary
        arr.append({"k": String(k), "n": int(rec["n"]), "at": String(rec.get("at", "")),
                "depth": float(rec.get("depth", 0.0)), "zone": String(rec.get("zone", ""))})
    arr.sort_custom(_by_count)
    return arr.slice(0, cap)


# ============================================================
#  四、导航孤岛
# ============================================================

func _check_islands(entry: Vector3) -> void:
    _head("四、孤岛：出生点走不到的导航格（1.6m 群聚）")
    var map := _nav_rid()
    var s0 := _nav_origin(_space(), entry)
    if not s0.is_finite():
        return
    var lat := _lattice(_nav_pts, 1.15)
    var dead: Array = []
    var one_way := 0
    for p in lat:
        var v := p as Vector3
        if _reachable(map, s0, v, 0.9):
            continue
        if _reachable(map, v, s0, 0.9):
            one_way += 1
        dead.append(v)
    _samples["%d:islands" % _map_id] = {"sampled_vertices": lat.size(), "unreached": dead.size(), "reverse_only": one_way}
    print("     采样导航格 %d（1.15m 点阵）｜ 走不到 %d（其中回程能通 %d＝方向不对称）" % [lat.size(), dead.size(), one_way])
    var groups := {}
    for p in dead:
        var v := p as Vector3
        var key := "%d|%d|%d" % [int(floorf(v.x / 1.6)), int(floorf(v.y / 1.4)), int(floorf(v.z / 1.6))]
        var g = groups.get(key)
        if g == null:
            groups[key] = {"n": 1, "sum": v, "min": v, "max": v}
        else:
            g["n"] = int(g["n"]) + 1
            g["sum"] = (g["sum"] as Vector3) + v
            g["min"] = (g["min"] as Vector3).min(v)
            g["max"] = (g["max"] as Vector3).max(v)
    var arr: Array = []
    for k in groups.keys():
        var g2 = groups[k]
        var n := int(g2["n"])
        var c := (g2["sum"] as Vector3) / float(n)
        arr.append({"n": n, "k": _f(c), "at": "%s ↔ %s" % [_f(g2["min"]), _f(g2["max"])], "c": c})
    arr.sort_custom(_by_count)
    for rec in arr.slice(0, 26):
        _say("islands", "不可达采样组 %d 点 中心%s 范围 %s" % [int(rec["n"]), String(rec["k"]), String(rec["at"])])

    # One ray is a localization clue, not proof of why the route fails (or that no obstacle exists).
    var live: Array = []
    for p in lat:
        var vv := p as Vector3
        if not dead.has(vv):
            live.append(vv)
    var sp := _space()
    for rec2 in arr.slice(0, 12):
        var c2 := rec2["c"] as Vector3
        var nearest := Vector3.INF
        var nd := 1e9
        for q in live:
            var qq := q as Vector3
            var d := qq.distance_to(c2)
            if d < nd:
                nd = d
                nearest = qq
        if nearest == Vector3.INF:
            print("     > 群 %s：整片没有一个能走到的邻近格，无从比起点" % String(rec2["k"]))
            continue
        var hit := _ray(sp, c2 + Vector3.UP * 0.55, nearest + Vector3.UP * 0.55, 1 | 4, false)
        if hit.is_empty():
            print("     > 断点 %s → %s（%.2fm）本射线未命中；阻断原因待复核" % [
                _f(c2), _f(nearest), nd])
        else:
            print("     > 断点 %s → %s（%.2fm）射线命中 %s @%s（未证明其切断整条路线）" % [
                _f(c2), _f(nearest), nd, _desc(hit), _f(hit["position"])])


## Check both endpoints and retain uncertain outcomes; native errors remain in the external log.
func _reachable(map: RID, from: Vector3, to: Vector3, tol: float) -> bool:
    if _trace_paths:
        print("[NAV_QUERY] map=", _map_id, " from=", from, " to=", to)
    var result := NavContract.route(map, from, to, tol)
    var key := "%d:%s" % [_map_id, String(result["status"])]
    _query_counts[key] = int(_query_counts.get(key, 0)) + 1
    if result["status"] != "reachable":
        var example := result.duplicate()
        example.merge({"map": _map_id, "from": _f(from), "to": _f(to), "tolerance": tol})
        _query_failures.append(example)
    return result["status"] == "reachable"


func _lattice(pts: Array, step: float) -> Array:
    var out: Array = []
    var seen := {}
    for p in pts:
        var v := p as Vector3
        var key := "%d|%d|%d" % [int(floorf(v.x / step)), int(floorf(v.y / step)), int(floorf(v.z / step))]
        if seen.has(key):
            continue
        seen[key] = true
        out.append(v)
    return out


## Validate the actual entry and support before connectivity sampling. A bad origin aborts dependent
## checks with a fixture error; it is never replaced with a convenient reachable point.
func _nav_origin(sp: PhysicsDirectSpaceState3D, entry: Vector3) -> Vector3:
    var map := _nav_rid()
    var s0 := NavigationServer3D.map_get_closest_point(map, entry + Vector3.UP * 0.2)
    var support := _fit_at(sp, s0)
    var fit: bool = support["status"] == "clear"
    var supported: bool = support.has("feet_y") and absf(s0.y - float(support["feet_y"])) <= 0.5
    if fit and supported and s0.distance_to(entry) <= 2.0:
        return s0
    _fatal("map=%d invalid_entry=%s snap=%s gap=%.2f clear=%s supported=%s; origin not replaced" % [
        _map_id, _f(entry), _f(s0), s0.distance_to(entry), str(fit), str(supported)])
    return Vector3.INF


# ============================================================
#  五、锚点可达性
# ============================================================

func _check_anchors(entry: Vector3, host: Node3D, builder: GDScript) -> void:
    _head("五、锚点可达：哨位/人质/物证/掩体点/门两侧")
    var map := _nav_rid()
    var sp := _space()
    var s0 := _nav_origin(sp, entry)
    if not s0.is_finite():
        return
    var anchors: Array = []
    _collect_grouped(anchors, "enemies", "哨位")
    # 哨位**表**也要整张问一遍：group 里只有被 9m 圈与洗牌挑中的那十几个，
    # 没被挑中的格子今年一次都没查过 —— 北仓那个刷在梯井口正上方的 (-8.6,0.1,-6.8) 就是这么漏的。
    if builder != null and "SPAWNS" in builder:
        for i in builder.SPAWNS.size():
            anchors.append({"t": "表内哨位[%d]" % i, "p": builder.SPAWNS[i]["pos"] as Vector3})
    _collect_grouped(anchors, "hostages", "人质")
    _collect_grouped(anchors, "cover_points", "掩体点")
    _collect_scripted(anchors, host, "evidence.gd", "物证")
    for d in get_tree().get_nodes_in_group("doors"):
        var door := d as Door
        if door == null:
            continue
        var w := float(door.get("_width"))
        var bas := Basis(Vector3.UP, float(door.get("_base_rot")))
        var mid := door.global_position + bas.x * (w * 0.5)
        anchors.append({"t": "门里", "p": mid - bas.z * 0.7})
        anchors.append({"t": "门外", "p": mid + bas.z * 0.7})

    var off_mesh := 0
    var unreached := 0
    var both_ways := 0
    var floating := 0
    for a in anchors:
        var rec := a as Dictionary
        var p := rec["p"] as Vector3
        var t := String(rec["t"])
        # 先问脚下有没有地面：北仓那个哨位 (-8.6,0.1,-6.8) 刷在梯井口正上方，
        # 水平吸附偏得很少、去回程也"通"（吸附到的是台阶顶），于是 2026-10-11 之前
        # 整本锚点账一条都没报它 —— 人站在那儿其实悬空 2.3m。判据与「六、悬空导航格」同一条尺子。
        # 这条直接 print 不走 _say：anchors 一类命中动辄上百条会被截到前 34 条，
        # 而"悬空"是稀有且要紧的事，不能被淹掉（商场那 2 条就是这么被埋的）。
        if _ray(sp, p + Vector3.UP * 0.6, p + Vector3.DOWN * 2.2, 1 | 4, false).is_empty():
            floating += 1
            print("     · %s %s 脚下 2.2m 内没有地面＝悬空（与「六、悬空导航格」同一把尺子）" % [t, _f(p)])
        # 物证那把尺子放宽到 2.0m：玩家拾取用的是一条 2.4m 的准心射线（player.gd:504），
        # 摆在车头上／高柜上的东西本来就不要求"站到脚下"，只要求"走得到一个够得着的位置"。
        var tol := 2.0 if t == "物证" else 0.9
        var snap := NavigationServer3D.map_get_closest_point(map, p + Vector3.UP * 0.1)
        var err := Vector2(snap.x - p.x, snap.z - p.z).length()
        if err > 0.55:
            off_mesh += 1
            _say("anchors", "%s %s 不在导航面上（水平吸附偏 %.2fm）" % [t, _f(p), err])
            continue
        var fwd_ok := _reachable(map, s0, snap, tol)
        var back_ok := _reachable(map, snap, s0, tol)
        if not fwd_ok:
            unreached += 1
            if not back_ok:
                both_ways += 1
                _say("anchors", "%s %s 两次路径均未达（采样/查询/几何原因待分辨）" % [t, _f(p)])
            else:
                _say("anchors", "%s %s 去程走不到（回程通，map_get_path 方向不对称）" % [t, _f(p)])
        elif not back_ok:
            _say("anchors", "%s %s 走得到但回不来（回程残段）" % [t, _f(p)])
    _samples["%d:anchors" % _map_id] = {"anchors": anchors.size(), "off_mesh": off_mesh, "unreached": unreached, "both_unreached": both_ways, "no_floor_ray": floating}
    print("     锚点 %d：不在网上 %d ｜ 走不到 %d（正反都不通 %d）｜ 脚下没地面 %d" % [
        anchors.size(), off_mesh, unreached, both_ways, floating])

    # 每层楼能不能上去
    var by_level := {}
    for p in _nav_pts:
        var v := p as Vector3
        var key := "%.1f" % [roundf(v.y * 2.0) / 2.0]
        var rec2 = by_level.get(key)
        if rec2 == null:
            by_level[key] = {"n": 1, "ok": 0}
        else:
            rec2["n"] = int(rec2["n"]) + 1
    for p in _lattice(_nav_pts, 2.0):
        var v2 := p as Vector3
        var key2 := "%.1f" % [roundf(v2.y * 2.0) / 2.0]
        var rec3 = by_level.get(key2)
        if rec3 != null and _reachable(map, s0, v2, 0.9):
            rec3["ok"] = int(rec3["ok"]) + 1
    var lk := by_level.keys()
    lk.sort()
    for k in lk:
        var rec4 = by_level[k]
        print("     层高 y=%s：导航格 %d ｜ 2m 采样里走得到 %d" % [
            String(k), int(rec4["n"]), int(rec4["ok"])])
        if int(rec4["ok"]) == 0 and int(rec4["n"]) >= 4:
            _say("anchors", "y=%s 有 %d 个导航顶点，当前采样未验证可达（不能据此判整层不可达）" % [String(k), int(rec4["n"])])


func _collect_grouped(out: Array, group: String, label: String) -> void:
    for n in get_tree().get_nodes_in_group(group):
        if n is Node3D:
            out.append({"t": label, "p": (n as Node3D).global_position})


func _collect_scripted(out: Array, n: Node, suffix: String, label: String) -> void:
    for c in n.get_children():
        var sc := c.get_script() as Script
        if sc != null and String(sc.resource_path).ends_with(suffix):
            if c is Node3D:
                out.append({"t": label, "p": (c as Node3D).global_position})
        _collect_scripted(out, c, suffix, label)


# ============================================================
#  六、悬空导航格
# ============================================================

func _check_cover() -> void:
    _head("十、掩体点：格点本身有没有被家具/墙吞掉，旁边贴没贴到东西")
    var sp := _space()
    var buried := 0
    var naked := 0
    var cps := get_tree().get_nodes_in_group("cover_points")
    for cp in cps:
        var n := cp as Node3D
        if n == null:
            continue
        var at := n.global_position
        var q := PhysicsShapeQueryParameters3D.new()
        var sh := SphereShape3D.new()
        sh.radius = 0.16
        q.shape = sh
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.6)
        var hits := sp.intersect_shape(q, 1)
        if not hits.is_empty():
            buried += 1
            _say("cover", "掩体点 %s 被吞：%s" % [_f(at), _desc(hits[0] as Dictionary)])
            continue
        # 没被吞还得「贴得住」：半径 2.0m 内、同层（顶面与本格地面差 ≤0.5m）要有一件能蹲的东西
        var q2 := PhysicsShapeQueryParameters3D.new()
        var sh2 := SphereShape3D.new()
        sh2.radius = 2.0
        q2.shape = sh2
        q2.collision_mask = 1
        q2.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.45)
        var near := sp.intersect_shape(q2, 8)
        var usable := 0
        for h in near:
            var hd := h as Dictionary
            if str(_desc(hd)).begins_with("地面"):
                continue
            usable += 1
        if usable == 0:
            naked += 1
            _say("cover", "掩体点 %s 两米内没有可蹲的东西（孤格）" % _f(at))
    print("     掩体点 %d 个：被吞 %d ｜ 孤格 %d" % [cps.size(), buried, naked])


func _check_holes() -> void:
    _head("六、悬空导航格（脚下 2.2m 内没有地面）")
    var sp := _space()
    var floating := 0
    for p in _nav_pts:
        var v := p as Vector3
        var hit := _ray(sp, v + Vector3.UP * 0.6, v + Vector3.DOWN * 2.2, 1 | 4, false)
        if hit.is_empty():
            floating += 1
            _say("holes", "导航格 %s 脚下 2.2m 内没有地面" % _f(v))
    print("     导航格 %d 个，悬空 %d 个" % [_nav_pts.size(), floating])


# ============================================================
#  七、无护栏边缘 / 掉出世界
# ============================================================

func _check_edges() -> void:
    _head("七、边缘：导航面尽头有没有栏杆/矮墙，掉下去落不落得住")
    var sp := _space()
    var map := _nav_rid()
    var probe := _lattice(_nav_pts, 0.9)
    var dirs: Array = [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK,
            Vector3(1, 0, 1).normalized(), Vector3(1, 0, -1).normalized(),
            Vector3(-1, 0, 1).normalized(), Vector3(-1, 0, -1).normalized()]
    var open_drops := 0
    var void_fall := 0
    var groups := {}
    for p in probe:
        var v := p as Vector3
        for dr in dirs:
            var d := dr as Vector3
            var ahead := v + d * 0.55
            var snap := NavigationServer3D.map_get_closest_point(map, ahead + Vector3.UP * 0.1)
            if Vector2(snap.x - ahead.x, snap.z - ahead.z).length() <= 0.4 and absf(snap.y - v.y) < 0.9:
                continue                            # 前面还是同层导航面，不是边缘
            var g := _ray(sp, ahead + Vector3.UP * 0.25, ahead + Vector3.DOWN * 3.0, 1 | 4, false)
            if not g.is_empty() and (g["position"] as Vector3).y > v.y - 0.65:
                continue                            # 地面还在，只是导航没铺过去
            var bar := _ray(sp, v + Vector3.UP * 0.55, ahead + Vector3.UP * 0.55, 1 | 4, false)
            if not bar.is_empty():
                continue                            # 有拦得住身体的东西
            open_drops += 1
            var deep := _ray(sp, ahead + Vector3.UP * 0.25, ahead + Vector3.DOWN * 40.0, 1 | 4, false)
            if deep.is_empty():
                void_fall += 1
                _say("edges", "无护栏 %s ｜ 往外 0.55m 掉下去 40m 内什么都没有＝掉出世界" % _f(v))
                continue
            var depth := v.y - (deep["position"] as Vector3).y
            var key := "%d|%d|%d" % [int(floorf(v.x / 2.0)), int(floorf(v.y / 1.5)), int(floorf(v.z / 2.0))]
            var grp = groups.get(key)
            if grp == null:
                groups[key] = {"n": 1, "at": _f(v), "depth": depth}
            else:
                grp["n"] = int(grp["n"]) + 1
                if depth > float(grp["depth"]):
                    grp["depth"] = depth
    print("     采样 %d 格 ｜ 无护栏边缘测点 %d ｜ 掉出世界的测点 %d" % [probe.size(), open_drops, void_fall])
    for rec in _ranked(groups, 26):
        _say("edges", "无护栏落差群 %d 点 中心%s 最大落差 %.1fm" % [
            int(rec["n"]), String(rec["at"]), float(rec["depth"])])


# ============================================================
#  八、穿插与共面
# ============================================================

func _check_overlap() -> void:
    _head("八、AABB 宽相交/共面候选（不证明实际碰撞或可见面闪烁）")
    var list: Array = []
    for b in _bodies:
        var rec := b as Dictionary
        var ab: AABB = rec["aabb"]
        if int(rec["layer"]) != 1:
            continue
        if ab.get_volume() <= 0.00001:
            continue
        list.append(rec)
    var cells := {}
    var step := 1.0
    for i in list.size():
        var ab2: AABB = list[i]["aabb"]
        var x0 := int(floorf(ab2.position.x / step))
        var x1 := int(floorf(ab2.end.x / step))
        var z0 := int(floorf(ab2.position.z / step))
        var z1 := int(floorf(ab2.end.z / step))
        for cx in range(x0, x1 + 1):
            for cz in range(z0, z1 + 1):
                var ckey := "%d_%d" % [cx, cz]
                if not cells.has(ckey):
                    cells[ckey] = []
                (cells[ckey] as Array).append(i)
    var seen := {}
    var clip := {}
    var zfight := {}
    for ckey in cells.keys():
        var arr: Array = cells[ckey]
        for ai in arr:
            for bi in arr:
                var a := int(ai)
                var bb := int(bi)
                if a >= bb:
                    continue
                var pk := "%d_%d" % [a, bb]
                if seen.has(pk):
                    continue
                seen[pk] = true
                var ra: Dictionary = list[a]
                var rb: Dictionary = list[bb]
                var ia: AABB = (ra["aabb"] as AABB).intersection(rb["aabb"] as AABB)
                if not ia.has_volume():
                    continue
                var least := minf(ia.size.x, minf(ia.size.y, ia.size.z))
                if least > 0.05:
                    var ck := "%s ↔ %s" % [String(ra["kind"]), String(rb["kind"])]
                    if not clip.has(ck):
                        clip[ck] = {"n": 1, "depth": least, "at": _f(ia.position), "zone": String(ra["zone"])}
                    else:
                        clip[ck]["n"] = int(clip[ck]["n"]) + 1
                        if least > float(clip[ck]["depth"]):
                            clip[ck]["depth"] = least
                            clip[ck]["at"] = _f(ia.position)
                    continue
                var zp := _zplane(ra, rb)
                if zp != "":
                    var zk := "%s ↔ %s ｜%s" % [String(ra["kind"]), String(rb["kind"]), zp]
                    if not zfight.has(zk):
                        zfight[zk] = {"n": 1, "at": _f((ra["aabb"] as AABB).get_center())}
                    else:
                        zfight[zk]["n"] = int(zfight[zk]["n"]) + 1
    print("     参与比对的静态体 %d ｜ 相交对 %d" % [list.size(), seen.size()])
    for rec in _ranked(clip, 18):
        _say("overlap", "AABB 相交候选 %d 对 ｜ %s ｜ 最深 %.2fm 在 %s（容器 %s）" % [
            int(rec["n"]), String(rec["k"]), float(rec["depth"]), String(rec["at"]), String(rec["zone"])])
    for rec in _ranked(zfight, 18):
        _say("overlap", "AABB 共面候选 %d 对 ｜ %s ｜ 例 %s" % [int(rec["n"]), String(rec["k"]), String(rec["at"])])


## AABB face coincidence only; rendered triangle planes/materials are not inspected here.
func _zplane(ra: Dictionary, rb: Dictionary) -> String:
    var a: AABB = ra["aabb"]
    var b: AABB = rb["aabb"]
    if a.size.y <= 0.45 and b.size.y <= 0.45 and absf(a.end.y - b.end.y) < 0.008:
        var ox := _span(a.position.x, a.end.x, b.position.x, b.end.x)
        var oz := _span(a.position.z, a.end.z, b.position.z, b.end.z)
        if ox > 0.05 and oz > 0.05:
            return "顶面齐平，重叠 %.2f×%.2f m²" % [ox, oz]
    # 侧面：薄在 X 的两块墙，X 的同一侧面对齐，且 YZ 上有实质重叠
    if a.size.x <= 0.45 and b.size.x <= 0.45:
        if absf(a.end.x - b.end.x) < 0.008 or absf(a.position.x - b.position.x) < 0.008:
            var oy := _span(a.position.y, a.end.y, b.position.y, b.end.y)
            var oz2 := _span(a.position.z, a.end.z, b.position.z, b.end.z)
            if oy > 0.4 and oz2 > 0.05:
                return "X 侧面齐平，重叠 %.2f×%.2f m²" % [oy, oz2]
    if a.size.z <= 0.45 and b.size.z <= 0.45:
        if absf(a.end.z - b.end.z) < 0.008 or absf(a.position.z - b.position.z) < 0.008:
            var oy2 := _span(a.position.y, a.end.y, b.position.y, b.end.y)
            var ox2 := _span(a.position.x, a.end.x, b.position.x, b.end.x)
            if oy2 > 0.4 and ox2 > 0.05:
                return "Z 侧面齐平，重叠 %.2f×%.2f m²" % [oy2, ox2]
    return ""


func _span(a0: float, a1: float, b0: float, b1: float) -> float:
    return minf(a1, b1) - maxf(a0, b0)


# ============================================================
#  九、门板扫掠
# ============================================================

func _check_swing() -> void:
    _head("九、门板扫掠：开到 50°/100° 时被什么挡住")
    var sp := _space()
    var full := deg_to_rad(100.0)
    for d in get_tree().get_nodes_in_group("doors"):
        var door := d as Door
        if door == null:
            continue
        var w := float(door.get("_width"))
        var br := float(door.get("_base_rot"))
        var os := float(door.get("_open_sign"))
        var hinge := door.global_position
        for frac in [0.5, 0.95]:
            for side in [1.0, -1.0]:
                var ang: float = br + full * float(frac) * os * float(side)
                var ctr: Vector3 = hinge + Basis(Vector3.UP, ang) * Vector3(w * 0.5, 1.1, 0.0)
                var hits := _box_hits(sp, ctr, ang, Vector3(w, 1.96, 0.08), 1)
                var nm := _hit_names_excl(hits, hinge + Vector3.UP * 0.5)
                if nm.is_empty():
                    continue
                _say("swing", "门 %s 开 %.0f°（侧 %+.0f）撞：%s" % [
                    _f(hinge), rad_to_deg(full * float(frac)), float(side), _list(nm)])
