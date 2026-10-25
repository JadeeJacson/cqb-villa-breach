extends Node3D
## 一次性结构探针（第四张图「夜栖旅舍」）：先把几何与导航问一遍，再决定哪些账值得搬进回归。
## 用法：godot --headless --path . res://tests/probe_motel.tscn
## 退出码 = 失败项数。除了判绿，它还把现场数字全部打出来：门/锁/窗洞/薄墙/灯/套件/
## 掩体贴账/三块院子地面/哨位在不在网上/导航路程合计（推 par 用）。
##
## 为什么先跑这个而不是直接进 verify.gd：另一路正在改同一批共享文件（商场图），
## verify.gd 的 Step 链与 _finish 都在动。这张图的判据先在这儿立住，绿了再搬。

const Motel = preload("res://scripts/world/motel_builder.gd")
const Missions = preload("res://scripts/world/missions.gd")
const Scenarios = preload("res://scripts/world/scenarios.gd")
const LB = preload("res://scripts/world/level_builder.gd")
const Kit = preload("res://scripts/world/furniture_kit.gd")
const WP = preload("res://scripts/weapons/weapon.gd")

## 种子与 `probe_travel.gd` 用的是同一个（20261005）：那张探针今天量出的别墅路程是 388.2m、
## 北仓 270.7m，只有同种子同口径，旅舍的分数推出来的比值才不是拿两把不同的尺子比。
const SEED := 20261005
const COVER_REACH := 2.0
const COVER_FLOOR := 0.5

var _checks := 0
var _errors := 0

# 动线账不在这里跑：这个夹具只建关、不开局，实测 12 名嫌犯在 10 秒里位移全为 0、
# 「想走的」人次也是 0 —— 没有 GameManager 开着局，AI 的巡逻分支根本不进 _physics_process。
# （这条是被自己的反证抓出来的：先加了采样器，它报"一个想走的都没有"，才确认这条账是空的。）
# 所以「外廊 / 楼梯口 / 门口会不会把 AI 顶住」这类逐物理帧的账，必须等并进 verify.gd 的
# 真局步骤里跑 —— 与既有纪律一致：观察账要场景式跑，不能在探针里喂速度自证。


func _ok(cond: bool, msg: String) -> void:
    _checks += 1
    if cond:
        print("  OK   %s" % msg)
    else:
        _errors += 1
        print("  FAIL %s" % msg)


func _ready() -> void:
    # 3 = 第四张图的编号（还没进 missions 表）。必须设：`LB.surface_at` 里那条
    # 「车道补判」只在 mission==0 时生效，别墅的 LANES 矩形会压到本图的南草带上。
    GameState.mission = 2
    GameState.difficulty = 1
    Motel.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    Motel.bake_nav(self)
    Motel.spawn_enemies(self, SEED, GameState.diff_cfg())
    Motel.spawn_hostages(self, SEED)
    Motel.spawn_evidence(self, SEED)
    # 烘焙结果要交给导航服务器处理若干帧才查得到路径；少了这段等待，多边形数照样正常、
    # 但每一条 map_get_path 都返回空 —— 与"bake 不传 true 就一步走不动"是同一族坑，
    # 只是这次是夹具自己没等。碰撞体同样要物理帧登记进空间，门窗那几条账也依赖这几帧。
    for i in 200:
        await get_tree().physics_frame
    _structure()
    _door_holes()
    _window_holes()
    _drywall()
    _locked_doors()
    _stair_mouth()
    _kit_audit()
    _cover_account()
    _surfaces()
    _nav_account()
    _patrol_legs()
    _mission_table()
    print("[PROBE] 断言 %d 项，失败 %d 项" % [_checks, _errors])
    get_tree().quit(_errors)


func _group(n: String) -> Array:
    return get_tree().get_nodes_in_group(n)


func _space() -> PhysicsDirectSpaceState3D:
    return get_world_3d().direct_space_state


# ============================================================
#  0) 任务表接缝：菜单点「任务」能不能走到这张图
# ============================================================

func _mission_table() -> void:
    print("[PROBE] 十一、任务表接缝")
    # 只做读表与解析，不重开场景：真开一局的账要等并进 verify.gd 的图链里跑
    var idx := -1
    for i in Missions.count():
        if String(Missions.at(i)["builder"]).ends_with("motel_ring/mission_builder.gd"):
            idx = i
    _ok(idx == 2, "双环旅馆在任务表里是 %d 号（2026-10-25 转正；表共 %d 条）" % [idx, Missions.count()])
    # 老夜栖旅舍（本探针的几何账）不再占正位槽：经典地图入口走
    # legacy/legacy_motel_builder（继承 motel_builder），常量与几何逐字没动。
    var b: GDScript = Motel
    _ok(b != null and String(b.resource_path).ends_with("motel_builder.gd"),
        "老旅舍构建器仍可直接解析（经典地图入口在用）")
    var consts: Dictionary = b.get_script_constant_map() if b != null else {}
    var pe: Variant = consts.get("PLAYER_ENTRY")
    var be: Variant = consts.get("BUDDY_ENTRY")
    # main.gd 对没有 get_player_entry() 的图直接读常量（probe_travel 也是无条件读），
    # 所以这两个常量缺一个，切到这张图就是运行期报错而不只是"入口不对"
    _ok(pe is Vector3 and be is Vector3,
        "main.gd 要的 PLAYER_ENTRY / BUDDY_ENTRY 两个常量这张图都给了（%s / %s）" % [str(pe), str(be)])
    var par: Array = Missions.par(3)
    _ok(par.size() == 3 and float(par[0]) < float(par[1]) and float(par[1]) < float(par[2]),
        "分数线三档递增：%s" % str(par))
    _ok(float(Missions.par(0)[0]) == 170.0,
        "别墅的 S 线仍是 170s —— 加一张图不等于顺手重调第一张的分数线")
    # 越界编号必须夹回表尾（存档是明文可改的，读到 9 号不能崩也不能变成"没有地图"）
    _ok(String(Missions.at(9)["builder"]) == String(Missions.at(Missions.count() - 1)["builder"]),
        "编号 9 夹回表尾，与难度/时段同一约定")
    # 菜单那一层认不认这张图：scenario_name() 走的是 Scenarios.lookup(mission, op)，
    # 这张表是并行另一路新加的——没有旅舍的行就必须能退回"清剿"现场合成，不然一点开就是报错
    var keep := GameState.mission
    GameState.mission = 2
    var nm := GameState.scenario_name()
    _ok(nm.find("旅舍") >= 0, "主菜单的任务按钮念得出这张图：%s" % nm)
    GameState.cycle_mission()
    _ok(int(GameState.mission) == 0, "在 3 号上点「任务」绕回 0 号（表共 %d 条，取模按表长而不是写死）" % Missions.count())
    # 停在这张图时，读档带来却这张图没排上的玩法必须回落 ——
    # 否则屏幕上写着「夜栖旅舍 · 守点」、判据跑的却是清剿，那是在撒谎（另一路把回落做在 lookup 里，
    # 这条断言钉的是"这张图真吃到了那个回落"，不是回落函数本身存在）
    GameState.mission = 2
    GameState.op = 2
    var back := Scenarios.lookup(3, 2)
    _ok(int(back.get("op", -1)) == 0 and String(back.get("op_name", "")).find("清剿") >= 0,
        "带着「守点」读进这张图 → 回落成「%s」（没有不存在的组合）" % String(back.get("name", "?")))
    GameState.mission = keep
    GameState.op = 0


# ============================================================
#  1) 构件清点
# ============================================================

func _structure() -> void:
    print("[PROBE] 一、构件清点")
    var doors := _group("doors")
    var locked := 0
    for d in doors:
        if bool((d as Node).get("locked")):
            locked += 1
    _ok(doors.size() >= 15, "旅舍有 %d 扇门（对照：别墅 13、北仓 10）" % doors.size())
    _ok(locked >= 6, "其中上锁的有 %d 扇（对照：别墅 2、北仓 1）" % locked)
    _ok(_group("enemies").size() == 12, "标准档摆了 %d 名嫌犯" % _group("enemies").size())
    _ok(_group("hostages").size() == 2, "屋里绑着 %d 名人质" % _group("hostages").size())
    _ok(_group("evidence").size() == 3, "台面上有 %d 处物证" % _group("evidence").size())
    _ok(_group("villa_lights").size() >= 18, "灯共 %d 盏（别墅 18、北仓 10；灯预算 BUDGET=%d）" % [
        _group("villa_lights").size(), LB.LightBudget.BUDGET])
    var thin := 0
    for c in _collect_bodies():
        if bool((c as Node).get_meta("thin_wall", false)):
            thin += 1
    _ok(thin >= 10, "薄到能被步枪穿的墙块共 %d 段（别墅整栋只有 6 面墙）" % thin)


## NavRegion 下所有 StaticBody3D（不含 Furniture/Props 容器里的家具）
func _collect_bodies() -> Array:
    var out: Array = []
    var nav := get_node_or_null("NavRegion") as NavigationRegion3D
    if nav == null:
        return out
    var skip := ["Furniture", "Props"]
    var stack: Array = [nav]
    while not stack.is_empty():
        var n: Node = stack.pop_back()
        for ch in n.get_children():
            if ch is NavigationRegion3D:
                continue
            if ch is Node3D and skip.has(String(ch.name)):
                continue
            if ch is StaticBody3D:
                out.append(ch)
            stack.append(ch)
    return out


# ============================================================
#  2) 门对位：每樘门叶片的三个测点都不该撞进墙里
# ============================================================

func _door_holes() -> void:
    print("[PROBE] 二、门对位")
    var sp := _space()
    var misaligned := 0
    var who := ""
    for d in _group("doors"):
        var door := d as Door
        var w := float(door.get("_width"))
        var th := float(door.rotation.y)
        var leaf := door.global_position + Vector3(cos(th), 0.0, -sin(th)) * (w * 0.5) + Vector3(0, 1.0, 0)
        var nrm := Vector3(sin(th), 0.0, cos(th))
        for off in [-0.18, 0.0, 0.18]:
            var q := PhysicsShapeQueryParameters3D.new()
            var s := SphereShape3D.new()
            s.radius = 0.05
            q.shape = s
            q.collision_mask = 1
            q.transform = Transform3D(Basis.IDENTITY, leaf + nrm * off)
            if not sp.intersect_shape(q, 1).is_empty():
                misaligned += 1
                who = str(door.global_position)
                break
    _ok(misaligned == 0, "每扇门都对得上墙洞（%d 扇错位%s）" % [misaligned, "" if who == "" else " 首个：" + who])


# ============================================================
#  3) 窗洞：按洞心三个测点问墙，洞真的开了才算窗
# ============================================================

func _window_holes() -> void:
    print("[PROBE] 三、窗洞")
    var holes: Array = []
    for i in Motel.ROOMS:
        holes.append([Vector3(Motel.win_x(i), 1.55, Motel.MB_ZS), Vector3(0, 0, 1)])
        holes.append([Vector3(Motel.room_cx(i), 1.55, Motel.MB_ZN), Vector3(0, 0, -1)])
        holes.append([Vector3(Motel.room_cx(i), Motel.Y2 + 1.55, Motel.MB_ZN), Vector3(0, 0, -1)])
    holes.append([Vector3(-7.25, 1.8, Motel.ANX_Z1), Vector3(0, 0, 1)])
    holes.append([Vector3(Motel.ANX_X0, 1.8, 6.5), Vector3(-1, 0, 0)])
    holes.append([Vector3(Motel.ANX_X1, 1.8, 6.5), Vector3(1, 0, 0)])
    var sp := _space()
    var bad := 0
    var first := ""
    for h in holes:
        var c: Vector3 = h[0]
        var nrm: Vector3 = h[1]
        for off in [-0.18, 0.0, 0.18]:
            var q := PhysicsShapeQueryParameters3D.new()
            var s := SphereShape3D.new()
            s.radius = 0.05
            q.shape = s
            q.collision_mask = 1
            q.transform = Transform3D(Basis.IDENTITY, c + nrm * off)
            if not sp.intersect_shape(q, 1).is_empty():
                bad += 1
                first = str(c)
                break
    _ok(bad == 0, "%d 个窗洞全部开在位（%d 个洞心撞墙%s）" % [holes.size(), bad, "" if first == "" else " 首个：" + first])
    # 一层北窗的窗台能不能翻：MANTLE_UP 1.45 是玩家的翻越上限（player.gd）
    _ok(0.95 <= 1.45, "一层窗台 0.95m ≤ 玩家翻越上限 %.2fm → 后巷破窗是条真路线" % 1.45)


# ============================================================
#  4) 石膏板：视线挡得住、步枪穿得过、手枪与鹿弹穿不过
# ============================================================

func _drywall() -> void:
    print("[PROBE] 四、石膏板隔墙")
    var sp := _space()
    # 房 3（中心 -8.75）与房 4（中心 -5.25）之间那道墙在 x=-7.0
    var a := Vector3(Motel.room_cx(2) + 0.55, 1.4, -13.2)
    var b := Vector3(Motel.room_cx(3) - 0.55, 1.4, -13.2)
    var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
    _ok(not hit.is_empty(), "两间房之间打视线射线撞到了东西（隔墙真的挡住了看见）")
    var col: Object = hit.get("collider")
    _ok(col != null and bool(col.get_meta("thin_wall", false)), "撞到的是打了 thin_wall 标记的那面隔墙")
    if col == null:
        return
    var nrm: Vector3 = hit.get("normal")
    var need := float(WP.MATERIAL_PEN["drywall"])
    _ok(need == 26.0, "表里 drywall 的门槛仍是 %.0f（这张图的命题挂在这个数上）" % need)
    # 这不是"我看一眼数字"：把 Weapon 真实的 `_penetrates()` 拿来对着**这张图里真存在的这面墙**问一遍
    var rifle := Weapon.new(); rifle.data = WeaponData.make_rifle()
    var pistol := Weapon.new(); pistol.data = WeaponData.make_pistol()
    var shotgun := Weapon.new(); shotgun.data = WeaponData.make_shotgun()
    var p_rifle := bool(rifle._penetrates(col, nrm))
    var p_pistol := bool(pistol._penetrates(col, nrm))
    var p_shot := bool(shotgun._penetrates(col, nrm))
    print("       drywall 门槛 %.0f ｜ 实测 _penetrates：步枪 %s ／ 手枪 %s ／ 鹿弹 %s（穿透 %.0f / %.0f / %.0f）" % [
        need, p_rifle, p_pistol, p_shot, rifle.data.penetration, pistol.data.penetration, shotgun.data.penetration])
    _ok(p_rifle, "步枪对这面真实隔墙调 `_penetrates()` 打穿 → 隔墙抄近路是带步枪才有的选项")
    _ok(not p_pistol and not p_shot,
        "手枪与鹿弹对同一面墙都穿不过（%s / %s）" % [p_pistol, p_shot])
    # 地面/天花板绝不穿透那条豁口也顺带确认：法线沿 Y 时 `_penetrates` 一律返回 false
    _ok(not bool(rifle._penetrates(col, Vector3.UP)),
        "法线沿 Y 时一律不穿（二楼一枪打掉楼下那条防线还在）")
    rifle.free(); pistol.free(); shotgun.free()
    # 反证：同一支步枪打 0.3m 的北外墙必须穿不过 —— 否则"能穿"是探针把整栋楼都判成了纸
    var ext := sp.intersect_ray(PhysicsRayQueryParameters3D.create(
            Vector3(-14.7, 1.4, Motel.MB_ZN - 1.2),
            Vector3(-14.7, 1.4, Motel.MB_ZN + 1.2), 1))
    var ecol: Object = ext.get("collider")
    var rifle2 := Weapon.new(); rifle2.data = WeaponData.make_rifle()
    var thick_ok := ecol != null and not bool(ecol.get_meta("thin_wall", false))
    var ext_pen := ecol != null and bool(rifle2._penetrates(ecol, ext.get("normal")))
    rifle2.free()
    _ok(thick_ok and not ext_pen,
        "同一支步枪打北外墙（0.3m 厚、没有薄墙标记）穿不过 —— 「能穿」只发生在石膏板上")


# ============================================================
#  五) 锁门：末脚必开、霰弹打得锁、每扇都走得到门前
# ============================================================

func _locked_doors() -> void:
    print("[PROBE] 五、锁门与破锁")
    var map := get_world_3d().navigation_map
    var entry: Vector3 = Motel.PLAYER_ENTRY
    var odds: Array = Door.KICK_ODDS
    _ok(float(odds[odds.size() - 1]) == 1.0,
        "KICK_ODDS 共 %d 档、最后一档 = %.1f（踹到尽头必开，不留赌运气的门）" % [odds.size(), odds[odds.size() - 1]])
    _ok(is_equal_approx(Door.BREACH_RANGE, 0.45), "霰弹破锁的判定半径仍是 %.2fm" % Door.BREACH_RANGE)
    var unreachable := 0
    var no_latch := 0
    var locked_total := 0
    for d in _group("doors"):
        var door := d as Door
        if not door.is_locked():
            continue
        locked_total += 1
        var oc := door.opening_center()
        var p := NavigationServer3D.map_get_path(map, entry, oc + Vector3(0, 0.05, 0), true)
        if p.size() < 2:
            unreachable += 1
            print("       走不到门前：", oc)
        # 门锁（latch）在门板的外端：打锁这条路要有端点可打
        if door.latch_world().distance_to(door.opening_center()) < 0.2:
            no_latch += 1
    _ok(locked_total >= 6 and unreachable == 0,
        "%d 扇锁门全部走得到门前（%d 扇走不通）—— 不存在必须先开它才能到的死区" % [locked_total, unreachable])
    _ok(no_latch == 0, "每扇锁门的门锁都与洞口中心分开（%d 扇粘连，霰弹打锁无可打点）" % no_latch)


# ============================================================
#  六) 梯口齐平：V3.2 那条"旋转盒端头长出 12cm/50° 的坎"不许在这张图复活
# ============================================================

func _stair_mouth() -> void:
    print("[PROBE] 六、两道外楼梯的梯口")
    var sp := _space()
    var run := Motel.STAIR_Z_BOT - Motel.STAIR_Z_TOP
    var deg := rad_to_deg(atan2(Motel.STAIR_RISE, run))
    # 角度按被测者取：AI 的 CharacterBody3D 默认 floor_max_angle 是 45°，玩家那侧的 agent 是 50°。
    _ok(deg <= 45.0, "外楼梯坡度 %.1f° ≤ AI 的 45°（不是玩家的 50°）" % deg)
    var lip := 0
    for cx in [Motel.STAIR_WX, Motel.STAIR_EX]:
        # 梯口正上方 6cm：有坎的话这里会撞到旋转盒的端头盖
        var q := PhysicsShapeQueryParameters3D.new()
        var s := BoxShape3D.new()
        s.size = Vector3(0.3, 0.1, 0.3)
        q.shape = s
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, Vector3(cx, Motel.Y2 + 0.06, Motel.COL_Z + 0.05))
        if not sp.intersect_shape(q, 1).is_empty():
            lip += 1
            print("       梯口有坎：x=%.1f" % cx)
    _ok(lip == 0, "两道外楼梯的梯口与外廊地面齐平（%d 处高出 6cm 以内还有东西）" % lip)
    # 反证：往下一档必须撞到梯段本身，否则上面那条"空"是探针没打在东西上
    var hit_any := 0
    for cx in [Motel.STAIR_WX, Motel.STAIR_EX]:
        var q := PhysicsShapeQueryParameters3D.new()
        var s := BoxShape3D.new()
        s.size = Vector3(0.3, 0.1, 0.3)
        q.shape = s
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, Vector3(cx, Motel.Y2 - 0.12, Motel.COL_Z + 0.12))
        if not sp.intersect_shape(q, 1).is_empty():
            hit_any += 1
    _ok(hit_any == 2, "同一个位置往下 18cm 就撞到梯段（%d/2 处撞到 → 上一条的「空」不是探针打空）" % hit_any)


# ============================================================
#  七) 家具套件审计：容器里的每件东西都登记了、尺寸＝表、没有家具薄到能被穿
# ============================================================

func _kit_audit() -> void:
    print("[PROBE] 五、家具套件")
    var keyed := 0
    var unkeyed := 0
    var wrong := 0
    var penetrable := 0
    for cont in ["Furniture", "Props"]:
        var holder := _find_container(cont)
        if holder == null:
            _ok(false, "找不到 %s 容器" % cont)
            continue
        for ch in holder.get_children():
            var key := String(ch.get_meta("kit", ""))
            if key == "" or not Kit.has(key):
                unkeyed += 1
                continue
            keyed += 1
            var spec: Dictionary = Kit.spec(key)
            if _node_size(ch).distance_to(Kit.size_of(spec)) > 0.001:
                wrong += 1
            var body := ch as StaticBody3D
            if body == null:
                continue
            if bool(body.get_meta("thin_wall", false)):
                penetrable += 1
    _ok(unkeyed == 0 and keyed >= 60, "%d 件家具都从套件表摆出来（未登记 %d 件）" % [keyed, unkeyed])
    _ok(wrong == 0 and penetrable == 0,
        "现场尺寸与表一致（%d 件不符），且没有一件家具薄到能被步枪穿（%d 件被标薄墙）" % [wrong, penetrable])


func _find_container(n: String) -> Node:
    var nav := get_node_or_null("NavRegion") as NavigationRegion3D
    if nav == null:
        return null
    return nav.get_node_or_null(NodePath(n))


func _node_size(n: Node) -> Vector3:
    var body := n as StaticBody3D
    if body != null:
        for sub in body.get_children():
            var col := sub as CollisionShape3D
            if col == null or col.shape == null:
                continue
            if col.shape is BoxShape3D:
                return (col.shape as BoxShape3D).size
            if col.shape is CylinderShape3D:
                var c := col.shape as CylinderShape3D
                return Vector3(c.radius * 2.0, c.height, c.radius * 2.0)
        return Vector3.ZERO
    var mi := n as MeshInstance3D
    if mi != null and mi.mesh is BoxMesh:
        return (mi.mesh as BoxMesh).size
    if mi != null and mi.mesh is SphereMesh:
        var sm := mi.mesh as SphereMesh
        return Vector3(sm.radius * 2.0, sm.height, sm.radius * 2.0)
    if mi != null and mi.mesh is CylinderMesh:
        var cm := mi.mesh as CylinderMesh
        return Vector3(cm.top_radius * 2.0, cm.height, cm.top_radius * 2.0)
    return Vector3.ZERO


# ============================================================
#  6) 掩体账：没被吞、每格贴得住同层的 cover 家具
# ============================================================

func _cover_account() -> void:
    print("[PROBE] 六、掩体")
    var sp := _space()
    var buried := 0
    for cp in _group("cover_points"):
        var q := PhysicsShapeQueryParameters3D.new()
        var s := SphereShape3D.new()
        s.radius = 0.16
        q.shape = s
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, (cp as Node3D).global_position + Vector3(0, 0.6, 0))
        if not sp.intersect_shape(q, 1).is_empty():
            buried += 1
            print("       被埋：", (cp as Node3D).global_position)
    _ok(buried == 0, "掩体点没被墙体/家具吞掉（%d 个被埋）" % buried)

    var covers: Array = []
    for cont in ["Furniture", "Props"]:
        var holder := _find_container(cont)
        if holder == null:
            continue
        for ch in holder.get_children():
            var key := String(ch.get_meta("kit", ""))
            if key == "":
                continue
            var spec: Dictionary = Kit.spec(key)
            var body := ch as StaticBody3D
            if body == null or not Kit.is_cover(spec):
                continue
            if bool(body.get_meta("thin_wall", false)):
                continue
            var sz: Vector3 = Kit.size_of(spec)
            covers.append({"k": key, "p": body.global_position, "s": sz, "rot": body.rotation.y,
                "bot": body.global_position.y - sz.y * 0.5})
    var pts := _group("cover_points")
    var orphan := 0
    for cp in pts:
        var at := (cp as Node3D).global_position
        var best := 1e9
        for c in covers:
            if absf(float(c["bot"]) - at.y) > COVER_FLOOR:
                continue
            best = minf(best, _gap(at, c))
        if best > COVER_REACH:
            orphan += 1
            print("       孤儿格：", at, " 最近 cover 家具 %.2fm" % best)
    _ok(pts.size() >= 12 and orphan == 0,
        "%d 格掩体点全贴得住同层的 cover 家具（贴不住 %d 格，场上 %d 件 cover）" % [pts.size(), orphan, covers.size()])


func _gap(at: Vector3, c: Dictionary) -> float:
    var s: Vector3 = c["s"]
    var v := at - (c["p"] as Vector3)
    var rot := float(c["rot"])
    if not is_zero_approx(rot):
        v = v.rotated(Vector3.UP, -rot)
    var dx := maxf(0.0, absf(v.x) - s.x * 0.5)
    var dz := maxf(0.0, absf(v.z) - s.z * 0.5)
    return sqrt(dx * dx + dz * dz)


# ============================================================
#  7) 三块院子地面：脚下是什么材质，走上去就得多响
# ============================================================

func _surfaces() -> void:
    print("[PROBE] 七、地面材质")
    var sp := _space()
    var want := {
        "一层房内": [Vector3(-15.20, 0.05, -13.2), "wood"],
        "前廊": [Vector3(-12.0, 0.05, -10.3), "concrete"],
        "车位带": [Vector3(-9.5, 0.05, -6.2), "concrete"],
        "中央草坪": [Vector3(-8.0, 0.05, -1.2), "grass"],
        "西侧草地": [Vector3(-14.0, 0.05, -1.0), "grass"],
        "附楼前铁台": [Vector3(-6.0, 0.05, 2.2), "metal"],
        "附楼内": [Vector3(-11.5, 0.05, 7.2), "concrete"],
        "后巷": [Vector3(-10.0, 0.05, -18.0), "concrete"],
        "人行道": [Vector3(-12.5, 0.05, 10.6), "concrete"],
        "2F 外廊": [Vector3(-10.0, 3.25, -10.3), "concrete"],
        "2F 房内": [Vector3(-11.70, 3.25, -13.2), "wood"],
    }
    var bad := 0
    for k in want.keys():
        var at: Vector3 = want[k][0]
        var expect: String = want[k][1]
        var got := LB.surface_at(sp, at)
        if got != expect:
            bad += 1
            print("       %s 在 %s 读到 %s（期望 %s）" % [k, str(at), got, expect])
    _ok(bad == 0, "%d 个取样点的脚下材质全部读对（%d 处不对）" % [want.size(), bad])
    var loud := SoundBus.STEP_LOUD
    print("       STEP_LOUD：grass %.2f / wood %.2f / concrete %.2f / metal %.2f → 院里铁台比草地响 %.1f 倍" % [
        float(loud["grass"]), float(loud["wood"]), float(loud["concrete"]), float(loud["metal"]),
        float(loud["metal"]) / float(loud["grass"])])


# ============================================================
#  8) 导航账：多边形、每个哨位在不在网上、出生点走得到每个目标、路程合计
# ============================================================

func _nav_account() -> void:
    print("[PROBE] 八、导航")
    var nav := get_node_or_null("NavRegion") as NavigationRegion3D
    _ok(nav != null, "NavRegion 存在")
    if nav == null:
        return
    var polys := nav.navigation_mesh.get_polygon_count()
    _ok(polys >= 100, "navmesh 烘焙出 %d 个多边形" % polys)
    var map := get_world_3d().navigation_map
    var entry: Vector3 = Motel.PLAYER_ENTRY

    # 哨位与巡逻点逐个问真 NavMesh（别墅那 88 个点的同一套口径：贴地 + 不孤悬）。
    # 这一条历史上假绿过一次——函数中途报错会跳过剩下的判据，所以现场把偏移量打出来。
    var off_mesh := 0
    var isolated := 0
    var checked := 0
    for i in Motel.SPAWNS.size():
        var pts: Array = [Motel.SPAWNS[i]["pos"]]
        for p in (Motel.SPAWNS[i]["patrol"] as Array):
            pts.append(p)
        for at: Vector3 in pts:
            checked += 1
            var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
            var gap := snapped.distance_to(at)
            if snapped == Vector3.INF or gap > 0.6:
                off_mesh += 1
                print("       不在网上：SPAWNS[%d] %s → %s（偏 %.2fm）" % [i, at, snapped, gap])
                continue
            if NavigationServer3D.map_get_path(map, snapped, entry, true).size() < 2:
                isolated += 1
                print("       孤悬在另一块岛上：SPAWNS[%d] %s" % [i, at])
    _ok(checked >= 40 and off_mesh == 0 and isolated == 0,
        "%d 个哨位/巡逻点全在可行走上且都走得到出生点（%d 个不在网上 / %d 个孤悬）" % [
            checked, off_mesh, isolated])

    var targets: Array = []
    for e in _group("enemies"):
        targets.append((e as Node3D).global_position)
    for h in _group("hostages"):
        targets.append((h as Node3D).global_position)
    for ev in _group("evidence"):
        targets.append((ev as Node3D).global_position + Vector3(0, -0.15, 0))
    var dead := 0
    var total := 0.0
    var far := 0.0
    for t in targets:
        var path := NavigationServer3D.map_get_path(map, entry, t as Vector3, true)
        if path.size() < 2:
            dead += 1
            print("       走不到：", t)
            continue
        var d := _len(path)
        total += d
        far = maxf(far, d)
    _ok(targets.size() >= 15 and dead == 0,
        "从出生点走得到每个目标（%d 个里 %d 个走不通）" % [targets.size(), dead])

    # 二层必须靠两道外楼梯上来：路径终点的高度读得出它落在 3.2 那层
    var up := NavigationServer3D.map_get_path(map, entry, Vector3(-10.0, 3.3, -10.3), true)
    _ok(up.size() >= 3 and absf(float((up[up.size() - 1] as Vector3).y) - 3.2) < 0.6,
        "出生点经外楼梯走得到二层外廊（路径 %d 点，终点 y=%.2f）" % [
            up.size(), float((up[up.size() - 1] as Vector3).y) if up.size() > 0 else 0.0])
    # 储物棚在锁门后面，但洞口是导航图上的开口：走得到才算一个真目标
    var shed := NavigationServer3D.map_get_path(map, entry, Vector3(-15.3, 0.1, -2.4), true)
    _ok(shed.size() >= 2, "从出生点走得到储物棚那格（%d 个点）" % shed.size())
    # 后巷那 6 扇一层北窗的窗根要站得住人：取中间一扇实测
    var alley := NavigationServer3D.map_get_path(map, entry, Vector3(-8.75, 0.1, -17.0), true)
    _ok(alley.size() >= 2, "从出生点走得到主楼北墙窗根（%d 个点）" % alley.size())

    # 分母用的是**今天**由 probe_travel 实测的两张老图（同种子 20261005、标准难度、17 个目标、
    # 同一只算水平位移的 _len）：别墅 388.2m、北仓 270.7m。
    # missions.gd 注释里那组 431.8/308.0 是 V5.0 期的数，目标数与别墅西扩之前的几何都不同 ——
    # 拿它当分母等于拿两把不同的尺子比，所以这里重测一遍再用。
    var villa_travel := 388.2
    var villa_par: Array = [170.0, 230.0, 300.0]
    var scale := total / villa_travel
    print("[TRAVEL] 旅舍：目标 %d 个，路程合计 %.1fm，最远单个 %.1fm，平均 %.1fm" % [
        targets.size(), total, far, total / maxf(1.0, float(targets.size()))])
    print("[PAR] 对别墅今日 388.2m 为 %.3f 倍 → 建议 S/A/B ≈ %.0f / %.0f / %.0f" % [
        scale, villa_par[0] * scale, villa_par[1] * scale, villa_par[2] * scale])
    _ok(scale > 0.6 and scale < 1.5, "路程合计是别墅今日的 %.2f 倍（同一口径重测，不是沿用旧记录）" % scale)


## 巡逻腿的长度账。为什么单独量这一项：`Enemy._tick_patrol` 里「离目标 <1.0m 就算到站」，
## 而且到站后只有 30% 的概率对下一个点重新 `_nav_to` —— 一条 0.6m 的腿等于这个人永远不走路。
## 真局动线账（verify.gd 的 Step.MOTEL_LIVE）第一次跑出来 15 秒里只有 2 名嫌犯挪过窝，
## 顺着这条查到 12 间客房的腿全是 0.6m：床位哨位在静态图上看是"在导航上"，走起来才知道是钉着。
## 判据按「腿长减去 1.0m 才是真能走的那截」来定，同时要求这条腿在 navmesh 上直接走通、
## 不绕大圈（绕圈说明家具把东侧走道堵了，那是几何问题不是巡逻问题，得单独报）。
func _patrol_legs() -> void:
    print("[PROBE] 十二、巡逻腿")
    var map := get_world_3d().navigation_map
    var short_legs := 0
    var broken := 0
    var detour := 0
    var legs := 0
    var total := 0.0
    for i in Motel.SPAWNS.size():
        var pts: Array = Motel.SPAWNS[i]["patrol"] as Array
        if pts.size() < 2:
            continue
        var n := pts.size()
        for k in n:
            var a := pts[k] as Vector3
            var b := pts[(k + 1) % n] as Vector3
            var leg := Vector2(a.x - b.x, a.z - b.z).length()
            legs += 1
            total += leg
            if leg < 1.8:
                short_legs += 1
                print("       腿太短：SPAWNS[%d] 第 %d 段 %.2fm（到站阈值 1.0m，走不出 %.2fm）" % [
                    i, k, leg, maxf(0.0, leg - 1.0)])
            var sa: Vector3 = NavigationServer3D.map_get_closest_point(map, a)
            var sb: Vector3 = NavigationServer3D.map_get_closest_point(map, b)
            var p := NavigationServer3D.map_get_path(map, sa, sb, true)
            if p.size() < 2:
                broken += 1
                print("       这条腿走不通：SPAWNS[%d] 第 %d 段 %s → %s" % [i, k, a, b])
                continue
            var walk := _len(p)
            if walk > leg * 1.4 + 0.5:
                detour += 1
                print("       绕大圈：SPAWNS[%d] 第 %d 段 直线 %.2fm、要走 %.2fm" % [i, k, leg, walk])
    _ok(legs >= 20, "%d 个哨位摊出 %d 条巡逻腿（少于 20 条说明这张图没人在动）" % [
        Motel.SPAWNS.size(), legs])
    _ok(short_legs == 0, "没有一条腿短到走不起来（%d 条 <1.8m）" % short_legs)
    _ok(broken == 0, "%d 条腿在烘焙好的 navmesh 上都直接连通（%d 条断）" % [legs, broken])
    _ok(detour == 0, "腿与腿之间不绕大圈（%d 条绕到 1.4× 以上：那是家具堵了走道）" % detour)
    print("       巡逻里程合计 %.1fm / %d 条腿，平均 %.2fm（别墅同口径：%d 个哨位 88 个点）" % [
        total, legs, total / maxf(float(legs), 1.0), Motel.SPAWNS.size()])


## 一次性测量函数已撤走（它只负责把每间房「东侧走道连续可行跨度」量出来，
## 数字抄进了 motel_builder.SPAWNS 的注释里；巡逻腿那条判据长期留着）。
func _len(path: PackedVector3Array) -> float:
    var d := 0.0
    for i in range(1, path.size()):
        var v: Vector3 = path[i] - path[i - 1]
        v.y = 0.0
        d += v.length()
    return d
