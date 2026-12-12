extends Node3D
## TDM 三图竞技场契约：逐图真建真烧导航，验出生池（≥8 贴导航、不叠）、
## 航路（≥2 点、逐点可达）、观战位在图上方。一张图一套检查，全部通过才算过。

const TdmMapsFactory = preload("res://scripts/tdm/tdm_maps.gd")

var checks := 0
var failed := 0


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func wait_frames(count: int) -> void:
    for frame in count:
        await get_tree().physics_frame


func run() -> void:
    var maps: Array = TdmMapsFactory.catalog()
    check(maps.size() >= 3, "factory catalog covers three arenas")
    for row in maps:
        var map_id := String(row.id)
        print("[TEST] map ", map_id)
        var game := TdmMapsFactory.build(map_id)
        add_child(game)
        var started := Time.get_ticks_msec()
        var result: Dictionary = await game.initialize()
        check(bool(result.get("ready", false)), map_id + " initializes: " + str(result.get("reason", "")))
        if not bool(result.get("ready", false)):
            game.free()
            continue
        print("[TEST] map ", map_id, " built in ", Time.get_ticks_msec() - started, "ms")
        check(game.nav != null and game.nav.enabled, map_id + " nav region present and enabled")
        var rid: RID = game.nav.get_navigation_map()
        var pools: Array = []
        for team in 2:
            var points: Array = game.spawn_points(team)
            pools.append(points)
            check(points.size() >= 8, map_id + " spawn pool team " + str(team) + " >=8 (got " + str(points.size()) + ")")
            for point: Vector3 in points:
                var snapped := NavigationServer3D.map_get_closest_point(rid, point)
                check(snapped.distance_to(point) < 0.3, map_id + " spawn on navigable deck " + str(point))
            for lane in 3:
                var route: Array = game.route_points(team, lane)
                check(route.size() >= 2, map_id + " lane has route " + str(team) + "/" + str(lane))
                var origin: Vector3 = route[0] if not route.is_empty() else Vector3.ZERO
                for point: Vector3 in route:
                    var path := NavigationServer3D.map_get_path(rid, origin, point, true)
                    check(not path.is_empty() and path[-1].distance_to(point) < 0.45,
                        map_id + " lane reachable " + str(team) + "/" + str(lane) + " " + str(point))
                    origin = point
        for a in pools[0].size():
            for b in pools[1].size():
                check(pools[0][a].distance_to(pools[1][b]) > 3.0,
                    map_id + " team pools separated " + str(a) + "/" + str(b))
        for team in 2:
            var list: Array = pools[team]
            for a in list.size():
                for b in range(a + 1, list.size()):
                    check(list[a].distance_to(list[b]) >= 1.0, map_id + " spawns not packed")
        # 2026-12-08 制作人第 4 条：二楼要有复活点。四张图里只有双环旅馆真有二层
        # （f2 标高 3.3），所以只对它钉这条；点全部来自导航吸附，贴不上二层的带会返回空，
        # 这条就会红 —— 也就是「二楼其实没有可走的面」被当场抓住。
        if map_id == "motel":
            var upper := 0
            for team in 2:
                for point: Vector3 in pools[team]:
                    if point.y > 2.0:
                        upper += 1
            check(upper >= 6, "motel has second-floor spawn points (got " + str(upper) + ")")
            print("[TEST] motel second-floor spawn points: ", upper)
        # 个人战专属池（双环旅馆适配器提供）：≥10 个候选、全部贴导航、落在核心区
        # （|x|≤16 且 |z|≤13：庭院/一层客房/大堂/东休息厅，不含两端边缘带）、彼此 ≥2m。
        if game.has_method("ffa_spawn_points"):
            var ffa_points: Array = game.ffa_spawn_points()
            check(ffa_points.size() >= 10,
                map_id + " ffa spawn pool >=10 (got " + str(ffa_points.size()) + ")")
            var in_core := true
            var on_nav := true
            for point: Vector3 in ffa_points:
                var snap := NavigationServer3D.map_get_closest_point(rid, point)
                if Vector2(snap.x - point.x, snap.z - point.z).length() >= 0.3:
                    on_nav = false
                if absf(point.x) > 16.0 or absf(point.z) > 13.0:
                    in_core = false
            check(on_nav, map_id + " ffa pool all on navigable floor")
            check(in_core, map_id + " ffa pool stays in the core (court/rooms/lobby/lounge)")
            var packed := false
            for a in ffa_points.size():
                for b in range(a + 1, ffa_points.size()):
                    if ffa_points[a].distance_to(ffa_points[b]) < 2.0:
                        packed = true
            check(not packed, map_id + " ffa spawns not packed (<2m)")
            var far := 0
            for point: Vector3 in ffa_points:
                if point.distance_to(Vector3(0, 0, 0)) <= 13.0:
                    far += 1
            check(far >= ffa_points.size() * 0.5, map_id + " ffa pool centered on the courtyard")
        var over: Transform3D = game.overview_transform()
        check(over.origin.y > 8.0, map_id + " overview above the field")
        var zones: Array = game.hardpoint_points()
        check(zones.size() == 3, map_id + " three hardpoint zones")
        for z: Vector3 in zones:
            var zsnap := NavigationServer3D.map_get_closest_point(rid, z)
            # 只钉水平偏移：导航面与蓝图 y 常差 0.2-0.3（体素量化，合法），
            # 水平大偏移才说明点落进了实体/墙里（旧值 0,0,0 落货箱即此类）。
            var zh := Vector2(zsnap.x - z.x, zsnap.z - z.z).length()
            check(zh < 0.35, map_id + " hardpoint zone on navigable floor " + str(z)
                + " (h=" + str(zh) + ")")
        var breakable: Node3D = null
        var breakables := 0
        for child in game.get_children():
            if child.has_meta("breakable"):
                breakables += 1
                if breakable == null:
                    breakable = child
        check(breakables >= 6, map_id + " breakables placed (got " + str(breakables) + ")")
        if breakable != null:
            breakable.hit_by_bullet(10.0, Vector3(0, 0, 1), breakable.global_position + Vector3.UP * 0.4)
            check(bool(breakable.broken), map_id + " breakable shatters under fire")
        # 2026-12-08 制作人第 5 条：5v5 的窗玻璃可碎可穿。四张图里只有双环旅馆有真玻璃，
        # 其余三张一块都不该有（运输船的"窗"是不透明金属板，北仓/货运中转场没有窗）。
        var glass_panes := 0
        var tagged := 0
        var pane_body: StaticBody3D = null
        for node in game.find_children("*", "StaticBody3D", true, false):
            if not node.has_meta("glass_fx"):
                continue
            glass_panes += 1
            if String(node.get_meta("pen_mat", "")) == "glass" and bool(node.get_meta("thin_wall", false)):
                tagged += 1
            if pane_body == null:
                pane_body = node as StaticBody3D
        if map_id == "motel":
            check(glass_panes >= 20, "motel windows carry breakable glass (panes=" + str(glass_panes) + ")")
            check(tagged == glass_panes, "every motel pane is penetrable glass (pen_mat + thin_wall)")
            if pane_body != null:
                var fx: Node = pane_body.get_meta("glass_fx")
                fx.shatter(pane_body.global_position, Vector3(0, 0, 1))
                check(bool(fx.broken) and pane_body.collision_layer == 0,
                    "a shattered pane opens the hole (layer 0)")
        else:
            check(glass_panes == 0, map_id + " has no breakable glass panes (got " + str(glass_panes) + ")")
        game.free()
        await wait_frames(2)
    print("[TDM-MAPS] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
