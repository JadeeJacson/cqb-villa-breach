extends Node3D
## 一次性量尺（只打数，不判绿）：别墅这张图的**真实声音衰减阶梯**长什么样。
##
## 为什么要单独量：原 `PLAN_stealth.md` 片 A 的系数表（关一门 0.35 / 两门 0.12 / 开口 0.7 /
## 内外 0.55）是设计值，但"这套东西到底挡不挡得住"取决于三件写文档时不知道的事：
##   ① 13 扇门里有多少真的落在两条房间之间 —— `Rooms.edges()` 会把任一侧归不出房间的门**整条丢掉**
##      （`rooms.gd:92-94`），正大门朝院子那侧就丢，于是"院子里听得见屋里"可能根本没有边可走；
##   ② 归房间用脚底还是耳高（1F/2F 的 AABB 在 y=3.3 重叠，脚底正好压线的二楼哨位会被算进一楼那间）；
##   ③ 有多少房间对是"图上不可达"的 —— 那一档走规矩 1 的保守兜底（系数 1.0），
##      占比高的话说明遮挡的实际收益主要来自兜底而不是算出来的衰减，得如实说。
##
## 用法：godot --headless --path . res://tests/probe_hears.tscn
## 判据搬进 verify.gd 之后这个文件删掉（同 probe_travel / probe_guns 的纪律）。

const LB = preload("res://scripts/world/level_builder.gd")
const Hears = preload("res://scripts/core/hears.gd")
const Rooms = preload("res://scripts/world/rooms.gd")
## 不写 Enemy.HEAR_MOVE_R：headless 下全局类表可能没更新（同各 builder 的纪律）
const EnemyRef = preload("res://scripts/ai/enemy.gd")

var _doors: Array = []
var _edges: Array = []


func _ready() -> void:
    LB.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    LB.bake_nav(self)
    LB.spawn_enemies(self, 20261005, GameState.diff_cfg())

    _doors = get_tree().get_nodes_in_group("doors")
    _edges = Rooms.edges(_doors)

    print("=== 别墅声音传播实测（种子 20261005 · 标准难度）===")
    _report_graph()
    _report_boundary()
    _report_ladder()
    _report_coverage()
    get_tree().quit(0)


func _report_graph() -> void:
    var n_door := 0
    var n_open := 0
    var n_out := 0
    for e in _edges:
        var d: Node = e["door"]
        if d == null:
            n_open += 1
            if String(e["a"]) == Rooms.OUTDOOR or String(e["b"]) == Rooms.OUTDOOR:
                n_out += 1
        else:
            n_door += 1
    print("[图] 门 %d 扇 → 进了图的 %d 扇；窗/楼梯等开口边 %d 条（其中连着院子的 %d 条）" % [
        _doors.size(), n_door, n_open, n_out])
    var rooms_hit := {}
    for e in _edges:
        rooms_hit[String(e["a"])] = true
        rooms_hit[String(e["b"])] = true
    print("[图] 房间表 %d 间，图上连通的有 %d 间" % [Rooms.room_count(), rooms_hit.size()])
    var orphan := ""
    for r in Rooms.TABLE:
        if not rooms_hit.has(String(r[0])):
            orphan += String(r[0]) + " "
    print("[图] 一条边都没有的孤立房间：%s" % (orphan if orphan != "" else "无"))
    var lost := _doors.size() - n_door
    print("[图] 没进图的门 %d 扇（任一侧归不出房间，整条边被 edges() 丢掉）" % lost)


## 脚底归的房间 vs 耳高归的房间：差一个就是一个"人在二楼、声音算成一楼"的错。
func _report_boundary() -> void:
    var pts: Array = []
    for e in get_tree().get_nodes_in_group("enemies"):
        var n := e as Node3D
        pts.append([n.global_position, "哨位 " + n.name])
    pts.append([LB.PLAYER_ENTRY as Vector3, "玩家出生点"])
    var diff := 0
    var outdoor := 0
    for p in pts:
        var pos: Vector3 = p[0]
        var feet := Rooms.room_at(pos)
        var ear := Hears.room_of(pos)
        if ear == Rooms.OUTDOOR:
            outdoor += 1
        if feet != ear:
            diff += 1
            print("  [边界] %s 脚底→「%s」 耳高→「%s」  y=%.2f" % [p[1], feet, ear, pos.y])
    print("[边界] %d 个点：脚底与耳高归属不一致 %d 个、落到院子（归不出房间）%d 个" % [
        pts.size(), diff, outdoor])


## 系数表落到这张图上，各档实际剩多少米。
func _report_ladder() -> void:
    Hears.enabled = true
    var targets := [
        ["同间", "客厅", "客厅"],
        ["→玄关", "客厅", "玄关"],
        ["→主卧", "客厅", "主卧"],
        ["→地下", "走廊", "地下大厅"],
        ["→院子", "玄关", Rooms.OUTDOOR],
        ["→厨房", "书房", "厨房"],
        ["→次卧A", "主卧", "次卧A"],
    ]
    print("")
    print("[阶梯] 每格＝有效半径(系数,跨过几条边)；[no_path] 表示图上仍不可达、走了保守兜底")
    print("        对照量：HEAR_MOVE_R=%.0fm（超出就只转身不挪步）· 起疑 30 · 戒备 70 · 别墅纵深 34m" % EnemyRef.HEAR_MOVE_R)
    print("        列名里的「→X」是以客厅/走廊为声源的另一间，hN＝实际跨了几条边（不是我设的『几道门』）")
    var cases := [
        ["蹲着最轻一步(草地)", SoundBus.FOOTCROUCH, 0.85 * 0.6],
        ["蹲着一步(木地板)", SoundBus.FOOTCROUCH, 0.85],
        ["走一步(木地板)", SoundBus.FOOTWALK, 1.0],
        ["奔跑一步", SoundBus.FOOTSPRINT, 1.0],
        ["抑制步枪 VK-9", SoundBus.GUNSHOT_SUPPRESSED, 0.78],
        ["抑制步枪 默认", SoundBus.GUNSHOT_SUPPRESSED, 1.0],
        ["裸步枪", SoundBus.GUNSHOT, 1.0],
        ["踹门", SoundBus.DOOR_KICK, 1.0],
    ]
    for c in cases:
        var base := SoundBus.radius_of(c[1]) * clampf(float(c[2]), 0.02, 4.0)
        var line := "  %-18s 裸%5.1fm │" % [c[0], base]
        for t in targets:
            var p := Hears.propagate(_doors, _point(String(t[1])), _point(String(t[2])), null)
            var tag := ""
            if String(p["why"]) != "":
                tag = "[" + String(p["why"]) + "]"
            line += " %s%4.1fm(×%.2f,h%d)%s" % [t[0], base * float(p["atten"]), float(p["atten"]), int(p["hops"]), tag]
        print(line)
    Hears.enabled = false


## 整图扫一遍：多少房间对靠"算出来的衰减"、多少走保守兜底。
func _report_coverage() -> void:
    Hears.enabled = true
    Hears.queries = 0
    Hears.conservative = 0
    Hears.edge_builds = 0
    Hears.worst_usec = 0.0
    var names: Array = []
    for r in Rooms.TABLE:
        var nm := String(r[0])
        if not names.has(nm):
            names.append(nm)
    names.append(Rooms.OUTDOOR)
    var pairs := 0
    var blocked_hard := 0
    var passthru := 0
    var no_path := 0
    var by_room := {}                # 房间 -> 它有多少组配对走不了
    for a in names:
        for b in names:
            if String(a) == String(b):
                continue
            pairs += 1
            var p := Hears.propagate(_doors, _point(String(a)), _point(String(b)), null)
            var at := float(p["atten"])
            if at <= 0.05:
                blocked_hard += 1
            if at >= 0.999:
                passthru += 1
            if String(p["why"]) == "no_path":
                no_path += 1
                by_room[String(a)] = int(by_room.get(String(a), 0)) + 1
    print("")
    print("[覆盖] 房间对 %d 组：算出来 ≤0.05（基本听不见）%d 组；系数仍为 1.0（兜底）%d 组；其中图上不可达 %d 组" % [
        pairs, blocked_hard, passthru, no_path])
    var worst := ""
    var ks := by_room.keys()
    ks.sort()
    for k in ks:
        if int(by_room[k]) > 0:
            worst += "%s(%d) " % [k, int(by_room[k])]
    print("[覆盖] 走不通的房间，按罪名排：%s" % (worst if worst != "" else "无"))
    print("[覆盖] 兜底占比 %.1f%%（%d / %d）" % [
        100.0 * float(Hears.conservative) / maxf(float(Hears.queries), 1.0), Hears.conservative, Hears.queries])
    print("[性能] queries %d 次、房间图重算 %d 次、传播图命中 %d 次、单次最坏 %.1fµs" % [
        Hears.queries, Hears.edge_builds, Hears.map_hits, Hears.worst_usec])
    _report_fanout()
    Hears.enabled = false


## 一枪打出去的真实开销：12 个敌人各问一次，这才是 `_on_heard` 里那一行的代价。
func _report_fanout() -> void:
    var es := get_tree().get_nodes_in_group("enemies")
    if es.size() < 4:
        return
    Hears.queries = 0
    Hears.map_hits = 0
    Hears.worst_usec = 0.0
    var src: Vector3 = _point("客厅")
    var t0 := Time.get_ticks_usec()
    for e in es:
        Hears.eff_radius(_doors, src, (e as Node3D).global_position, SoundBus.radius_of(SoundBus.GUNSHOT))
    var cold := float(Time.get_ticks_usec() - t0)
    t0 = Time.get_ticks_usec()
    for e in es:
        Hears.eff_radius(_doors, src, (e as Node3D).global_position, SoundBus.radius_of(SoundBus.GUNSHOT))
    var warm := float(Time.get_ticks_usec() - t0)
    print("[扇出] 一声枪响问 %d 个敌人：首声 %.0fµs（含建图）、再来一声 %.0fµs（命中记忆化，%d/%d）" % [
        es.size(), cold, warm, Hears.map_hits, Hears.queries])


## 房间里一个代表点：拿 AABB 中心、y 取底面（人站着的位置，耳高由 room_of 抬）。
func _point(room: String) -> Vector3:
    if room == Rooms.OUTDOOR:
        return Vector3(0.0, 0.2, 12.0)
    for r in Rooms.TABLE:
        if String(r[0]) != room:
            continue
        return Vector3((float(r[1]) + float(r[2])) * 0.5, float(r[5]) + 0.05, (float(r[3]) + float(r[4])) * 0.5)
    return Vector3.INF
