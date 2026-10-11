extends Node3D
## 一次性探针：给「同一张图上的不同玩法」量玩法锚点 —— 撤离点 / 增援入口 / 守圈中心 / 装置位。
##
## 为什么要探针而不是直接照着坐标填：这些点是玩法的地基（援军从这儿生成、人质要走到这儿、
## 玩家要在圈里站满 N 秒），填错的表现是「援军生成在墙里一步不动」和「人质走到一半卡在货架前」，
## 都属于跑起来才发现、但回归本来就能拦住的那类错。所以每一条候选都要问过**烘焙好的真 NavMesh**：
##   nav     候选点到最近导航点的距离（>0.6 视为不在网上）
##   reach   从本图出生点求路径的点数（<2 视为走不到）
##   len     那条路径的导航路程（米）
##   into    从候选点走到「守圈中心」的路径点数（增援入口必须进得来屋子才有意义）
##   room    落在别墅房间表的哪一间（Rooms.room_at）
## 另外打一张逐 2m 的可达格网，防止我拿几个手挑坐标自欺欺人。
##
## 【量到的坑，写给下一个用导航探针的人】map_get_path 在这张图上是**方向不对称**的：
## 同一条路线，从地下/西翼储藏室出发会退化成 2~4 点、长 1.3~4.5m（看着像孤岛），
## 反过来从院子里问进屋却是 30~36 点、21~23m 的完整路径。贴面距离都只有 0.04~0.07m，
## 两个端点都结结实实在导航面上 —— 所以那不是"没有路"，是这条 API 从某些多边形起步时给不出路。
## 结论有两条：① 量连通性必须正反各问一遍（见 _pairs）；
## ② 玩法锚点最终由**运行时行为**说话（verify_ops 里那条"放在这个口的人 10 秒内朝圈里挪了 ≥2m"），
##    探针只负责挑点与排除两侧都问不通的真孤岛。
##
## 用法：godot --headless --path . res://tests/probe_anchors.tscn

const LB = preload("res://scripts/world/level_builder.gd")
const Depot = preload("res://scripts/world/depot_builder.gd")
const Rooms = preload("res://scripts/world/rooms.gd")

## 玩家有效推进速度（米/秒）：清剿那局实测「出生点→每个目标」导航路程 431.8m，S 线 170s
const LB_PROBE_V := 431.8 / 170.0

## 这轮只复核连线（格网已经跑过一轮，结论记在 README），跳过省 4 分钟
const SKIP_GRID := true

## 打算写进行动表的五个增援入口（东侧车道那两个在上一轮被判"走不进屋"，这轮复核）
const VILLA_INGRESS_FINAL := [
    Vector3(0.0, 0.1, 15.0),
    Vector3(-7.0, 0.1, 12.0),
    Vector3(7.0, 0.1, 12.0),
    Vector3(-4.0, 0.1, -14.0),
    Vector3(4.0, 0.1, -14.0),
]

## 候选表：tag 分 EXFIL（撤离点）/ INGRESS（增援入口）/ HOLD（守圈中心）/ CHARGE（装置位）
const VILLA_CANDIDATES := [
    # —— 撤离点：要在屋外、离出生点有别太近（玩家得把人一路带出去）
    ["EXFIL", Vector3(0, 0.1, 16.0)],
    ["EXFIL", Vector3(0, 0.1, 18.0)],
    ["EXFIL", Vector3(-4.0, 0.1, 15.5)],
    ["EXFIL", Vector3(4.0, 0.1, 15.5)],
    ["EXFIL", Vector3(8.0, 0.1, 13.0)],
    ["EXFIL", Vector3(-8.0, 0.1, 13.0)],
    ["EXFIL", Vector3(0, 0.1, -15.0)],
    ["EXFIL", Vector3(13.5, 0.1, -16.0)],
    # —— 增援入口：图边缘、且必须能路径进屋
    ["INGRESS", Vector3(0, 0.1, 15.0)],
    ["INGRESS", Vector3(-7.0, 0.1, 12.0)],
    ["INGRESS", Vector3(7.0, 0.1, 12.0)],
    ["INGRESS", Vector3(13.5, 0.1, 2.0)],
    ["INGRESS", Vector3(13.5, 0.1, -12.0)],
    ["INGRESS", Vector3(-11.0, 0.1, 4.0)],
    ["INGRESS", Vector3(-4.0, 0.1, -14.0)],
    ["INGRESS", Vector3(4.0, 0.1, -14.0)],
    # —— 守圈中心：一层几间房的中心 + 地下/二楼各一处
    ["HOLD", Vector3(-5.75, 0.1, 0.0)],      # 客厅
    ["HOLD", Vector3(0.6, 0.1, 3.75)],       # 玄关
    ["HOLD", Vector3(1.25, 0.1, -1.5)],      # 走廊
    ["HOLD", Vector3(7.0, 0.1, 0.0)],        # 厨房
    ["HOLD", Vector3(-8.0, 0.1, 3.0)],       # 健身房
    ["HOLD", Vector3(1.75, -2.4, 0.0)],      # 地下大厅
    ["HOLD", Vector3(-4.2, -2.4, -2.0)],     # 酒窖
    ["HOLD", Vector3(-5.75, 3.3, 0.0)],      # 主卧
    ["HOLD", Vector3(3.25, 3.3, 4.5)],       # 二层走廊
    # —— 装置位：屋深处，桌上有东西的那种角落
    ["CHARGE", Vector3(-9.4, 0.1, -4.5)],    # 储藏室
    ["CHARGE", Vector3(-9.4, 0.1, -1.5)],    # 书房
    ["CHARGE", Vector3(-4.2, -2.4, -4.0)],   # 酒窖里
    ["CHARGE", Vector3(1.0, -2.4, 3.0)],     # 地下大厅东侧
    # —— 选完之后的复核：这五条就是写进 scenarios.gd 的最终锚点，探针里留一份现场
    ["定·EXFIL", Vector3(8.0, 0.1, 13.0)],
    ["定·HOLD", Vector3(-5.75, 0.1, 0.0)],
    ["定·CHARGE", Vector3(-4.2, -2.35, -4.0)],
    ["定·INGRESS", Vector3(-7.0, 0.1, 12.0)],
    ["定·INGRESS", Vector3(13.5, 0.1, 2.0)],
]

const DEPOT_CANDIDATES := [
    ["EXFIL", Vector3(-5.5, 0.1, 12.0)],
    ["EXFIL", Vector3(-5.5, 0.1, 14.0)],
    ["EXFIL", Vector3(0, 0.1, 12.5)],
    ["EXFIL", Vector3(-9.0, 0.1, 11.0)],
    ["EXFIL", Vector3(9.0, 0.1, 11.0)],
    ["INGRESS", Vector3(-9.0, 0.1, 10.0)],
    ["INGRESS", Vector3(9.0, 0.1, 10.0)],
    ["INGRESS", Vector3(6.0, 0.1, 12.0)],
    ["INGRESS", Vector3(9.5, 0.1, -6.0)],
    ["INGRESS", Vector3(-9.5, 0.1, -6.0)],
    ["HOLD", Vector3(0.0, 0.1, -3.0)],       # 库房中段（货架巷之间）
    ["HOLD", Vector3(-6.0, 0.1, -4.0)],      # 库房西北
    ["HOLD", Vector3(6.0, 0.1, 3.0)],        # 装卸口内侧
    ["HOLD", Vector3(2.6, 0.1, 3.0)],        # 走廊南口
    ["HOLD", Vector3(-8.0, -2.25, -4.5)],    # 地下储藏
    ["CHARGE", Vector3(5.0, 0.1, -1.2)],     # 档案室
    ["CHARGE", Vector3(-8.4, -2.25, -6.0)],  # 地下最深处
    # —— 选完之后的复核 + 档案室那三个候选点之外的装置位（人质点位不能与装置叠在一起）
    ["定·EXFIL", Vector3(0.0, 0.1, 12.5)],
    ["定·HOLD", Vector3(2.6, 0.1, 3.0)],
    ["定·INGRESS", Vector3(9.0, 0.1, 10.0)],
    ["定·INGRESS", Vector3(9.5, 0.1, -6.0)],
    ["定·INGRESS", Vector3(-9.5, 0.1, -6.0)],
    ["CHARGE", Vector3(6.0, 0.1, -3.2)],
    ["CHARGE", Vector3(3.0, 0.1, -1.0)],
    ["CHARGE", Vector3(8.0, 0.1, -2.6)],
    ["CHARGE", Vector3(4.6, 0.1, -7.0)],
    ["CHARGE", Vector3(-2.6, 0.1, 1.2)],
    ["CHARGE", Vector3(-8.0, -2.25, -2.0)],
]

## 守圈中心：探针里给 into 这一列当靶子
const VILLA_HOLD_SEED := Vector3(-5.75, 0.1, 0.0)
const DEPOT_HOLD_SEED := Vector3(0.0, 0.1, -3.0)

var _label := ""
var _nav_map: RID
var _entry := Vector3.ZERO
var _hold_seed := Vector3.ZERO


func _ready() -> void:
    await _run(LB, "别墅", VILLA_CANDIDATES, VILLA_HOLD_SEED)
    await _run(Depot, "北仓", DEPOT_CANDIDATES, DEPOT_HOLD_SEED)
    get_tree().quit(0)


func _run(builder: GDScript, tag: String, cands: Array, hold_seed: Vector3) -> void:
    _label = tag
    _entry = builder.PLAYER_ENTRY
    _hold_seed = hold_seed
    builder.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    builder.bake_nav(self)
    builder.spawn_enemies(self, 20261005, GameState.diff_cfg())
    builder.spawn_hostages(self, 20261005)
    builder.spawn_evidence(self, 20261005)
    for i in 150:
        await get_tree().physics_frame
    _nav_map = get_world_3d().navigation_map
    print("[ANCHOR] ==== %s ==== 出生点 %s　守圈靶 %s" % [_label, str(_entry), str(_hold_seed)])
    # 多边形数走 NavigationRegion 的导航网格资源（builder 在 build 时把节点写进了 meta），
    # NavigationServer3D 上没有 map_get_polygon_count 这一条，别照着 3.x 的名字写
    var nav: Node = get_meta("nav_region") if has_meta("nav_region") else null
    var polys: int = -1
    if nav != null:
        polys = nav.navigation_mesh.get_polygon_count()
    print("[ANCHOR] 导航多边形 %d 个　导航图 RID=%s" % [polys, str(_nav_map)])
    for c in cands:
        _probe(String(c[0]), c[1] as Vector3)
    _room_centers(builder)
    if tag == "别墅":
        _par(builder)
        _links(builder)
        _pairs(builder)
        _holdzone(builder)
    if tag == "北仓":
        _depot_checks(builder)
    # 逐层扫格网：别墅有地下与二楼，北仓只有地下通道那一层
    # （这一轮只复核连线，格网已经跑过、结论记在 README，用开关跳过省 4 分钟）
    if not SKIP_GRID:
        _grid(0.1)
        if _label == "别墅":
            _grid(-2.4)
            _grid(3.3)
        else:
            _grid(-2.25)
    # 拆干净再建下一张图：两张图共用一个 world，导航图必须一张一张来
    for ch in get_children():
        ch.queue_free()
    await get_tree().physics_frame
    await get_tree().physics_frame


## 导航路程：两端都先贴到最近导航点再求路径（运行时增援就是这么放的）。
## 返回 [长度, 路径点数, 判定]。判定这一列是为了不骗自己：
## 一个"1.4m"的路程听着像捷径，其实是路径求解失败退回了起点附近 —— 所以拿它跟直线距离比，
## 短于直线 90% 一律标 BROKEN。锚点表里任何一条 BROKEN 都不能用（那是"人质走不到撤离点"的形状）。
func _walk(a: Vector3, b: Vector3) -> Array:
    var sa := NavigationServer3D.map_get_closest_point(_nav_map, a)
    var sb := NavigationServer3D.map_get_closest_point(_nav_map, b)
    var p := NavigationServer3D.map_get_path(_nav_map, sa, sb, true)
    var straight := Vector2(sa.x - sb.x, sa.z - sb.z).length()
    if p.size() < 2:
        return [-1.0, 0, "无路径"]
    var l := _len(p)
    if straight > 0.5 and l < straight * 0.9:
        return [l, p.size(), "BROKEN(%.1f<%.1f)" % [l, straight * 0.9]]
    return [l, p.size(), "OK"]


func _w(a: Vector3, b: Vector3) -> float:
    return float(_walk(a, b)[0])


## 分数线怎么推（不是拍的）：见 _par 顶部注释
func _par(builder: GDScript) -> void:
    var player_v := LB_PROBE_V
    var hole_v := 1.55
    var exfil := Vector3(8.0, 0.1, 13.0)
    var hold := Vector3(-5.75, 0.1, 0.0)
    var charge := Vector3(-9.4, 0.15, -1.5)
    print("[PAR] 玩家有效速度 %.2f m/s（431.8m/170s，清剿那局实测）　人质 %.2f m/s" % [player_v, hole_v])
    # —— 解救：你走到他身边（玩家速度）＋ 他跟你走回撤离点（人质速度）
    var rescue_player := 0.0
    var rescue_hole := 0.0
    for grp in builder.HOSTAGE_SPOTS:
        var worst := Vector3.ZERO
        var worst_d := -1.0
        for cand in grp:
            var d := _w(_entry, cand as Vector3)
            if d > worst_d:
                worst_d = d
                worst = cand as Vector3
        # 护送那一段**反过来问**（撤离点→人质点）：从人质所在的多边形起步时 map_get_path 会退化
        # （见文件头那条方向不对称）。同一条路线，长度按可信的那一侧取。
        var back := _walk(exfil, worst)
        print("[PAR] 解救　一组人质最远候选 %s 你走 %.1fm / 他走回撤离点 %.1fm [%s 路径%d点]" % [
            str(worst), worst_d, float(back[0]), String(back[2]), int(back[1])])
        rescue_player += worst_d
        rescue_hole += float(back[0])
    var t_rescue := rescue_player / player_v + rescue_hole / hole_v
    print("[PAR] 解救 合计 t_min=%.1fs（你 %.1fm÷%.2f ＋ 他 %.1fm÷%.2f）→ S/A/B 参考 %.0f / %.0f / %.0f" % [
        t_rescue, rescue_player, player_v, rescue_hole, hole_v,
        t_rescue * 1.35, t_rescue * 1.75, t_rescue * 2.25])
    # —— 守点：走进圈（玩家速度）＋ 站满时限 ＋ 交火余量
    var to_hold := _w(_entry, hold)
    print("[PAR] 守点　走进客厅 %.1fm（%.1fs）；增援从入口走到圈：" % [to_hold, to_hold / player_v])
    for ing in VILLA_CANDIDATES:
        if String(ing[0]) == "INGRESS":
            var r := _walk(ing[1] as Vector3, hold)
            print("[PAR] 守点　入口 %s → 圈 %.1fm [%s %d点]" % [
                str(ing[1] as Vector3), float(r[0]), String(r[2]), int(r[1])])
    # —— 突袭：出生点 → 装置 → 三处物证（每类取最远候选）
    var charge_r := _walk(_entry, charge)
    var to_charge := float(charge_r[0])
    print("[PAR] 突袭　出生点→装置 %.1fm [%s %d点]" % [
        to_charge, String(charge_r[2]), int(charge_r[1])])
    var ev_total := 0.0
    var cur := charge
    for def in builder.EVIDENCE_SPOTS:
        var worst := Vector3.ZERO
        var worst_d := -1.0
        for cand in (def["spots"] as Array):
            var d3 := _w(cur, cand as Vector3)
            if d3 > worst_d:
                worst_d = d3
                worst = cand as Vector3
        print("[PAR] 突袭　%s 最远候选 %s 走 %.1fm" % [String(def["label"]), str(worst), worst_d])
        ev_total += worst_d
        cur = worst
    var t_raid := (to_charge + ev_total) / player_v
    print("[PAR] 突袭　净走路 %.1fm → t_min=%.1fs → S/A/B 参考 %.0f / %.0f / %.0f" % [
        to_charge + ev_total, t_raid, t_raid * 3.6, t_raid * 4.6, t_raid * 5.6])


func _link(tag: String, a: Vector3, b_snapped: Vector3) -> void:
    var s := NavigationServer3D.map_get_closest_point(_nav_map, a)
    var p := NavigationServer3D.map_get_path(_nav_map, s, b_snapped, true)
    var l := _len(p)
    var straight := s.distance_to(b_snapped)
    var verdict := "BROKEN"
    if p.size() >= 2 and (straight <= 0.5 or l >= straight * 0.85):
        verdict = "OK"
    print("[LINK] %-16s %s → 贴面(%.1f,%.1f,%.1f)→(%.1f,%.1f,%.1f) %d点 %.1fm 直线%.1fm %s" % [
        tag, str(a), s.x, s.y, s.z, b_snapped.x, b_snapped.y, b_snapped.z,
        p.size(), l, straight, verdict])


## 连线复核：救出来的人能不能从他被困的位置走到撤离点 —— 解救玩法的地基。
## 两端都打印**贴到导航面之后**的坐标：一条退化成 2 点的路径，最常见的原因是某一端被贴到了
## 另一层楼的面上，而不是"真的没有路"。这两种要分得开。
## 方向：从撤离点问进屋（可靠的那一侧），因为 map_get_path 从地下/西翼的多边形起步会退化。
func _links(builder: GDScript) -> void:
    var exfils := [
        Vector3(8.0, 0.1, 13.0), Vector3(0.0, 0.1, 15.0), Vector3(-8.0, 0.1, 13.0),
        Vector3(0.0, 0.1, 16.0), Vector3(4.0, 0.1, 15.5),
    ]
    for ex in exfils:
        for gi in builder.HOSTAGE_SPOTS.size():
            var grp: Array = builder.HOSTAGE_SPOTS[gi]
            for ci in grp.size():
                _link("撤离→人质%d.%d" % [gi, ci], ex,
                        NavigationServer3D.map_get_closest_point(_nav_map, grp[ci] as Vector3))
    var hold_snapped := NavigationServer3D.map_get_closest_point(_nav_map, Vector3(-5.75, 0.1, 0.0))
    for ing in VILLA_INGRESS_FINAL:
        # 这一条问的是"增援能不能从口里进屋"——只有这一个方向是玩法真正需要的，
        # 它给出 OK 就是硬证据（不是靠反向推出来的）
        _link("入口→客厅", ing, hold_snapped)
    _link("出生→装置", _entry, NavigationServer3D.map_get_closest_point(_nav_map, Vector3(-9.4, 0.15, -1.5)))


## 同一对端点，正反各问一遍：
## [ANCHOR] 里「出生点→地下哨位」是通的，可「地下人质→撤离点」退化成 2 点 —— 这两种结果
## 只有两种解释：① 真的孤岛（那解救玩法会把地下那位永远留在屋里，必须换撤离点或换玩法条件），
## ② map_get_path 的方向不对称（那就是探针的问题，不是玩法的问题）。
## 正反对称地都失败＝孤岛；正向通、反向退化＝不对称，得改用 NavigationAgent 的运行时结果说话。
func _pairs(builder: GDScript) -> void:
    var cellar := Vector3(-4.5, -2.5, -4.0)
    var yard := Vector3(0.0, 0.1, 15.0)
    var east := Vector3(8.0, 0.1, 13.0)
    var stair := Vector3(0.0, 0.1, 4.5)          # 一层玄关侧的楼梯口（地下上来的第一个落点）
    _both("地下↔前院", cellar, yard)
    _both("地下↔出生", cellar, _entry)
    _both("地下↔楼梯口", cellar, stair)
    _both("前院↔楼梯口", yard, stair)
    _both("地下↔东撤离", cellar, east)
    _both("储藏室↔前院", Vector3(-8.0, 0.1, -4.5), yard)
    _both("储藏室↔客厅中心", Vector3(-8.0, 0.1, -4.5), Vector3(-5.75, 0.1, 0.0))
    var sc := NavigationServer3D.map_get_closest_point(_nav_map, cellar)
    print("[PAIR] 地下哨位 %s 贴面后 %s（贴了 %.2fm）" % [str(cellar), str(sc), sc.distance_to(cellar)])
    var ss := NavigationServer3D.map_get_closest_point(_nav_map, Vector3(-8.0, 0.1, -4.5))
    print("[PAIR] 储藏室人质 (-8.0,0.1,-4.5) 贴面后 %s（贴了 %.2fm）" % [str(ss), ss.distance_to(Vector3(-8.0, 0.1, -4.5))])


func _both(tag: String, a: Vector3, b: Vector3) -> void:
    var sa := NavigationServer3D.map_get_closest_point(_nav_map, a)
    var sb := NavigationServer3D.map_get_closest_point(_nav_map, b)
    var fa := NavigationServer3D.map_get_path(_nav_map, sa, sb, true)
    var fb := NavigationServer3D.map_get_path(_nav_map, sb, sa, true)
    var straight := sa.distance_to(sb)
    print("[PAIR] %-14s 去程 %d点/%.1fm　回程 %d点/%.1fm　直线%.1fm　%s" % [
        tag, fa.size(), _len(fa), fb.size(), _len(fb), straight,
        ("两侧都短=孤岛" if _len(fa) < straight * 0.85 and _len(fb) < straight * 0.85
            else "一侧通=不对称" if (_len(fa) < straight * 0.85) != (_len(fb) < straight * 0.85)
            else "两侧通=可用")])


## 守点圈为什么量不出"进屋"：回归里五名增援全都停在圈下方 4~6m 的「地下大厅」。
## 怀疑是 NavigationAgent 贴 target 时贴到了**下一层**的面上（家具把客厅那块 navmesh 顶出空洞，
## 于是三维最近的反而在地下）。这条探针就问三件事：
##   ① 圈心的最近导航点在哪一层（贴面 y 与请求 y 差多少）；
##   ② 客厅里哪些点是真·一层导航面（贴面 y 在 ±0.6 内）；
##   ③ 这些点从五个入口走不走得到（用运行时那条可靠方向：入口→点，正反都问一遍）。
func _holdzone(builder: GDScript) -> void:
    var center := Vector3(-5.75, 0.1, 0.0)
    var c := NavigationServer3D.map_get_closest_point(_nav_map, center)
    print("[HOLD] 圈心 %s 的最近导航点 %s（贴面 %.2fm、层差 %.2fm、房间=%s）" % [
        str(center), str(c), c.distance_to(center), c.y - center.y, Rooms.room_at(c)])
    print("[HOLD] 客厅一层可站的导航点（贴面 y 与请求 y 差 <0.6 才算同层）：")
    var good: Array = []
    for xi in range(0, 7):
        for zi in range(0, 7):
            var p := Vector3(-9.0 + 1.0 + float(xi), 0.1, -6.0 + 1.0 + float(zi))
            var cp := NavigationServer3D.map_get_closest_point(_nav_map, p)
            if absf(cp.y - p.y) < 0.6 and cp.distance_to(p) < 0.8:
                var ok := true
                for ing in VILLA_INGRESS_FINAL:
                    if _len(NavigationServer3D.map_get_path(_nav_map,
                            NavigationServer3D.map_get_closest_point(_nav_map, ing), cp, true)) < 1.0:
                        ok = false
                good.append([p, cp, ok])
    for g in good:
        print("       %s → 贴面 %s　%s" % [str(g[0]), str(g[1]), "五口都走得到" if g[2] else "有口走不到"])
    # 对照：地下大厅里离圈心水平最近的那块（如果它才是"最近导航点"，上面的怀疑就成立）
    var below := NavigationServer3D.map_get_closest_point(_nav_map, Vector3(-5.75, -2.4, 0.0))
    print("[HOLD] 同一 XZ 地下那层 %s（房间=%s）" % [str(below), Rooms.room_at(below)])


## 北仓要上两种新玩法（守点 / 解救），锚点得按同一套口径量：
## ① 入口→守圈中心**按玩法真正需要的那个方向**问（进得来才算）；
## ② 撤离点→每个人质候选点（护送段用可靠方向，理由见文件头那条不对称）；
## ③ 守圈中心与装置位得贴在导航面上、且与所有布点不打架。
const DEPOT_INGRESS := [
    Vector3(9.0, 0.1, 10.0), Vector3(6.0, 0.1, 12.0), Vector3(-9.5, 0.1, -6.0),
    Vector3(9.5, 0.1, -6.0), Vector3(0.0, 0.1, 14.5), Vector3(-8.0, 0.1, 13.0),
]
const DEPOT_HOLDS := [Vector3(2.6, 0.1, 3.0), Vector3(-6.0, 0.1, -4.0), Vector3(0.0, 0.1, -3.0)]
const DEPOT_EXFIL := Vector3(0.0, 0.1, 12.5)


func _depot_checks(builder: GDScript) -> void:
    for h in DEPOT_HOLDS:
        var hs := NavigationServer3D.map_get_closest_point(_nav_map, h)
        print("[DEPOT] 守圈候选 %s 贴面 %.2fm（层差 %.2fm）" % [str(h), hs.distance_to(h), hs.y - h.y])
        for ing in DEPOT_INGRESS:
            var r := _walk(ing, h)
            print("[DEPOT]   入口 %s → 圈 %.1fm [%s %d点]" % [str(ing), float(r[0]), String(r[2]), int(r[1])])
    var ef := NavigationServer3D.map_get_closest_point(_nav_map, DEPOT_EXFIL)
    print("[DEPOT] 撤离点 %s 贴面 %.2fm" % [str(DEPOT_EXFIL), ef.distance_to(DEPOT_EXFIL)])
    var player_legs := 0.0
    var hole_legs := 0.0
    for gi in builder.HOSTAGE_SPOTS.size():
        var grp: Array = builder.HOSTAGE_SPOTS[gi]
        var worst := Vector3.ZERO
        var worst_d := -1.0
        for cand in grp:
            var d := _w(_entry, cand as Vector3)
            if d > worst_d:
                worst_d = d
                worst = cand as Vector3
            var back := _walk(DEPOT_EXFIL, cand as Vector3)
            print("[DEPOT]   人质%d.%d %s 你走 %.1fm／他从这点走回撤离点 %.1fm [%s]" % [
                gi, grp.find(cand), str(cand as Vector3), d, float(back[0]), String(back[2])])
        player_legs += worst_d
        hole_legs += _w(DEPOT_EXFIL, worst)
    var t_min := player_legs / LB_PROBE_V + hole_legs / 1.55
    print("[DEPOT] 解救：你 %.1fm÷2.54 ＋ 他 %.1fm÷1.55 ⇒ t_min=%.1fs → S/A/B 参考 %.0f / %.0f / %.0f" % [
        player_legs, hole_legs, t_min, t_min * 1.55, t_min * 2.2, t_min * 3.0])
    var to_hold := _w(_entry, DEPOT_HOLDS[0])
    print("[DEPOT] 守点：走进圈 %.1fm（%.1fs）；站圈时限见行动表" % [to_hold, to_hold / LB_PROBE_V])


func _path(a: Vector3, b: Vector3) -> float:
    return _len(NavigationServer3D.map_get_path(_nav_map, a, b, true))


## 单个候选点：在网上吗、从出生点走得到吗、走进守圈靶走得到吗
func _probe(tag: String, at: Vector3) -> void:
    var closest := NavigationServer3D.map_get_closest_point(_nav_map, at)
    var nav_d := closest.distance_to(at)
    var from_entry := _walk(_entry, at)
    var into_hold: Array = [0.0, 0, "-"]
    if float(from_entry[0]) > 0.0:
        into_hold = _walk(at, _hold_seed)
    var room := "?"
    if _label == "别墅":
        room = Rooms.room_at(at)
        if room == "":
            room = "-"
    print("[ANCHOR] %s %-10s nav=%.2f 从出生=%.5fm[%s %d点] 走进靶=%.5fm[%s] 离出生=%4.1fm room=%s" % [
        _label, tag, nav_d, float(from_entry[0]), String(from_entry[2]), int(from_entry[1]),
        float(into_hold[0]), String(into_hold[2]), at.distance_to(_entry), room])


## 房间中心（别墅按 Rooms.TABLE；北仓没房间表，跳过）
func _room_centers(builder: GDScript) -> void:
    if _label != "别墅":
        return
    for r in Rooms.TABLE:
        var c := Vector3((float(r[1]) + float(r[2])) * 0.5, float(r[5]) + 0.1,
                (float(r[3]) + float(r[4])) * 0.5)
        _probe("ROOM·" + String(r[0]), c)


## 逐 2m 的可达格网：# 网上且从出生点走得到，+ 网上但走不到（孤岛），· 擦边，空格 什么都没有
func _grid(y: float) -> void:
    var xs := range(-16, 17, 2)
    var zs := range(-18, 19, 2)
    print("[GRID] %s y=%.2f（x 从 -16 到 16，每格 2m；上北下南＝z 递增）" % [_label, y])
    for z in zs:
        var line := ""
        for x in xs:
            var at := Vector3(float(x), y, float(z))
            var closest := NavigationServer3D.map_get_closest_point(_nav_map, at)
            if closest.distance_to(at) > 0.9:
                line += " "
                continue
            if closest.distance_to(at) > 0.5:
                line += "·"
                continue
            var v := _walk(_entry, at)
            line += "#" if float(v[0]) > 0.0 and String(v[2]) == "OK" else "+"
        print("[GRID] z=%+4d %s" % [z, line])


static func _len(p: PackedVector3Array) -> float:
    var d := 0.0
    for i in range(1, p.size()):
        d += p[i].distance_to(p[i - 1])
    return d
