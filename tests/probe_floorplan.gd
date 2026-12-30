extends Node3D
## 平面图导出探针 —— 把四张图的几何与布点导成 JSON，交给 tests/tools/draw_floorplan.py
## 画分层俯视图（计划阶段的平面图、地图重构方案、给制作人看图，都基于这一份数据）。
##
## 用法（四张图全导）：
##   cd cqb && ../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . \
##     res://tests/probe_floorplan.tscn -- --maps=0,1,2,3 --out=F:/Dev/Projects/game-lab/_scratch/floorplan
## 只导某张：--maps=2。--out 缺省时写在 res://../_scratch/floorplan/ 对应的绝对路径下。
##
## 建图口径与 probe_map_audit 完全一致（同一种子、同一难度、等同样多的物理帧），
## 这样两张探针看到的永远是同一张图。分类（墙体/家具/道具/地面/薄墙/门板）也沿用它的 meta 口径。

const Missions = preload("res://scripts/world/missions.gd")

const SEED := 20261005

var _want: Array[int] = [0, 1, 2, 3]
var _out := "F:/Dev/Projects/game-lab/_scratch/floorplan"


func _ready() -> void:
    _parse_args()
    _run()


func _parse_args() -> void:
    for a in OS.get_cmdline_user_args():
        var s := String(a)
        if s.begins_with("--maps="):
            _want.clear()
            for part in s.substr(7).split(","):
                _want.append(int(part))
        elif s.begins_with("--out="):
            _out = s.substr(6)


func _run() -> void:
    DirAccess.make_dir_recursive_absolute(_out)
    for mid in _want:
        await _export(int(mid))
    get_tree().quit(0)


func _export(mid: int) -> void:
    GameState.mission = mid
    GameState.difficulty = 1
    GameState.level_variant = 0
    GameState.op = 0
    GameState.pending_seed = SEED
    GameState.suppressor = false

    var host := Node3D.new()
    host.name = "Level%d" % mid
    add_child(host)
    var map: GDScript = Missions.builder(mid)
    map.build(host)
    await get_tree().physics_frame
    await get_tree().physics_frame
    map.bake_nav(host)
    map.spawn_enemies(host, SEED, GameState.diff_cfg())
    map.spawn_hostages(host, SEED)
    map.spawn_evidence(host, SEED)
    for i in 260:
        await get_tree().physics_frame

    var data := {
        "map": mid,
        "seed": SEED,
        "entry": _v(map.get_player_entry() if map.has_method("get_player_entry") else map.PLAYER_ENTRY),
        "bodies": _bodies(host),
        "doors": _doors(),
        "enemies": _nodes("enemies", ["behavior", "kind"]),
        "hostages": _nodes("hostages", []),
        "evidence": _nodes("evidence", []),
        "cover": _nodes("cover_points", []),
        "buddies": _nodes("buddies", []),
    }
    var path := _out + "/map%d.json" % mid
    var f := FileAccess.open(path, FileAccess.WRITE)
    if f == null:
        push_error("cannot write " + path)
    else:
        f.store_string(JSON.stringify(data, "  "))
        f.close()
    print("[floorplan] 图 %d -> %s ｜ 静态体 %d ｜ 门 %d ｜ 敌人 %d ｜ 人质 %d ｜ 物证 %d ｜ 掩体点 %d"
        % [mid, path, (data["bodies"] as Array).size(), (data["doors"] as Array).size(),
            (data["enemies"] as Array).size(), (data["hostages"] as Array).size(),
            (data["evidence"] as Array).size(), (data["cover"] as Array).size()])

    remove_child(host)
    host.queue_free()
    for i in 4:
        await get_tree().physics_frame


# ---------- 几何 ----------

func _bodies(host: Node3D) -> Array:
    var out: Array = []
    _walk(host, host, out)
    return out


## 按**形状**逐个导出，不按碰撞体整盒合并：一面墙挖了门洞、一块楼板留了梯井，
## 合并成一个 AABB 就全看不到了（第一版就这么错的，别墅阁楼梯井被楼板"盖住"的假象
## 就是这么来的）。每个 CollisionShape3D 出一条记录。
func _walk(host: Node3D, n: Node, out: Array) -> void:
    for c in n.get_children():
        if c is StaticBody3D:
            var b := c as StaticBody3D
            var k := _kind(b)
            var zn := _zone(host, b)
            var ly := int(b.collision_layer)
            var nm := String(b.name)
            for cs in b.get_children():
                if cs is CollisionShape3D and (cs as CollisionShape3D).shape != null:
                    var ab := _xform(cs.global_transform, _shape_aabb((cs as CollisionShape3D).shape))
                    if ab.size.length() > 0.001:
                        out.append({
                            "n": nm,
                            "zone": zn,
                            "kind": k,
                            "layer": ly,
                            "aabb": [ab.position.x, ab.position.y, ab.position.z,
                                ab.size.x, ab.size.y, ab.size.z],
                        })
        _walk(host, c, out)


func _aabb(b: StaticBody3D) -> AABB:
    var out := AABB()
    var any := false
    for c in b.get_children():
        if c is CollisionShape3D:
            var cs := c as CollisionShape3D
            if cs.shape == null:
                continue
            var sa := _shape_aabb(cs.shape)
            if sa.size.length() <= 0.0001:
                sa = AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.1, 0.1, 0.1))
            var xf := _xform(cs.global_transform, sa)
            out = xf if not any else out.merge(xf)
            any = true
    return out


func _shape_aabb(sh: Shape3D) -> AABB:
    if sh is BoxShape3D:
        var s := (sh as BoxShape3D).size
        return AABB(-s * 0.5, s)
    if sh is CapsuleShape3D:
        var cap := sh as CapsuleShape3D
        var r := cap.radius
        var h := cap.height * 0.5
        return AABB(Vector3(-r, -h, -r), Vector3(2 * r, 2 * h, 2 * r))
    if sh is CylinderShape3D:
        var cy := sh as CylinderShape3D
        return AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius),
            Vector3(2 * cy.radius, cy.height, 2 * cy.radius))
    if sh is SphereShape3D:
        var r2 := (sh as SphereShape3D).radius
        return AABB(Vector3(-r2, -r2, -r2), Vector3(2 * r2, 2 * r2, 2 * r2))
    return AABB()


func _xform(t: Transform3D, a: AABB) -> AABB:
    # 轴对齐近似：把 8 个角变过去取包络（与体检探针同口径）
    var out := AABB()
    var any := false
    for i in 8:
        var corner := a.position + Vector3(
            a.size.x if (i & 1) else 0.0,
            a.size.y if (i & 2) else 0.0,
            a.size.z if (i & 4) else 0.0)
        var p := t * corner
        out = AABB(p, Vector3.ZERO) if not any else out.expand(p)
        any = true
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
    return "/".join(parts.slice(0, lim))


# ---------- 布点 ----------

func _doors() -> Array:
    var out: Array = []
    for n in get_tree().get_nodes_in_group("doors"):
        var d := n as Door
        if d == null:
            continue
        var c: Vector3 = d.opening_center()
        var yaw := float(d.get("_base_rot")) if d.get("_base_rot") != null else d.rotation.y
        var w := float(d.get("_width")) if d.get("_width") != null else 0.9
        out.append({"c": _v(c), "yaw": yaw, "w": w, "locked": bool(d.is_locked()),
            "n": String(d.name)})
    return out


func _nodes(group: String, extra: Array) -> Array:
    var out: Array = []
    for n in get_tree().get_nodes_in_group(group):
        var e := {"p": _v(n.global_position), "n": String(n.name)}
        for k in extra:
            e[k] = n.get(k)
        out.append(e)
    return out


func _v(v3: Vector3) -> Array:
    return [snappedf(v3.x, 0.01), snappedf(v3.y, 0.01), snappedf(v3.z, 0.01)]
