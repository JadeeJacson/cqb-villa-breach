extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var map = load("res://scripts/tdm/cargo_map.gd").new()
    root.add_child(map)
    var result: Dictionary = await map.initialize()
    print("CARGO_INIT ", result)
    var rid: RID = map.nav.get_navigation_map()
    for team in 2:
        for lane in 3:
            for point: Vector3 in map.route_points(team, lane):
                var projected := NavigationServer3D.map_get_closest_point(rid, point)
                var gap := Vector2(point.x - projected.x, point.z - projected.z).length()
                if gap > 0.05:
                    print("OFF_NAV team=", team, " lane=", lane, " point=", point, " closest=", projected, " gap=", gap)
    print("CARGO_DIAG_DONE")
    quit()
