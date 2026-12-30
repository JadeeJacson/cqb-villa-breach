extends Node3D
## 面板墙组件契约：几何/碰撞原子提交、开口射线、碎片预算与复位。

const PanelWall = preload("res://scripts/destruction/panel_wall.gd")

var checks := 0
var failed := 0
var panel_data: Dictionary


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


func make_panel(at: Vector3, budget: int, yaw: float = 0.0) -> Node3D:
    var panel := PanelWall.new()
    panel.max_active_fragments = budget
    add_child(panel)
    panel.position = at
    panel.rotation.y = yaw
    panel.build_from_dict(panel_data)
    return panel


func ray_hits(panel: Node3D) -> bool:
    var from := panel.to_global(Vector3(0, 1.5, -2.0))
    var to := panel.to_global(Vector3(0, 1.5, 2.0))
    var query := PhysicsRayQueryParameters3D.create(from, to, PanelWall.WORLD_LAYER)
    return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func run() -> void:
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/destruction/panel_wall.json"))
    check(parsed is Dictionary, "panel wall data parses")
    if not parsed is Dictionary:
        _complete()
        return
    panel_data = parsed
    var visual := make_panel(Vector3(-6, 0, 0), 24)
    var no_debris := make_panel(Vector3(6, 0, 0), 0)
    var rotated := make_panel(Vector3(0, 0, 8), 24, PI * 0.5)
    await wait_frames(3)
    for panel: Node3D in [visual, no_debris, rotated]:
        check(panel.shards.size() == 9 and panel.bonds.size() == 20, "panel restores nine shards and twenty bonds")
        check(panel.geometry_status().queryable, "initial geometry is committed and queryable")
        check(ray_hits(panel), "intact panel blocks a world-layer ray")
        check(is_instance_valid(panel.get_node_or_null("PanelSkin")), "panel owns a solid skin body")
        check(is_instance_valid(panel.get_node_or_null("PanelSurface")), "panel owns a visible surface")

    var outside: Dictionary = visual.apply_blast(Vector3(100, 100, 100), {"radius": 2.0, "source": "outside"})
    check(outside.accepted and visual.geometry_revision == visual.committed_revision,
        "far blast leaves geometry unchanged")
    var before: Dictionary = visual.ledger()
    var result: Dictionary = visual.apply_blast(visual.to_global(Vector3(0, 0.5, 0)),
        {"radius": 2.2, "source": "component_test"})
    check(result.accepted and not result.direct_ids.is_empty(), "local blast detaches directly touched shards")
    check(visual.geometry_revision > visual.committed_revision, "geometry swap is deferred rather than mid-query")
    await wait_frames(3)
    check(visual.geometry_status().queryable, "post-blast geometry commits after physics synchronization")
    check(visual.ledger().missing_area > before.missing_area, "missing wall area is recorded")
    check(not ray_hits(visual), "opened panel no longer blocks the crossing ray")
    check(visual.ledger().active_fragments > 0, "visual debris budget creates live fragments")
    check(visual.ledger().active_fragments <= visual.max_active_fragments, "fragment count respects visual budget")

    var no_debris_result: Dictionary = no_debris.apply_blast(no_debris.to_global(Vector3(0, 0.5, 0)),
        {"radius": 2.2, "source": "budget_test"})
    await wait_frames(3)
    check(no_debris_result.accepted and no_debris.ledger().active_fragments == 0,
        "zero debris budget suppresses visuals")
    check(is_equal_approx(no_debris.ledger().missing_area, visual.ledger().missing_area),
        "debris budget does not change hole geometry")

    var rotated_result: Dictionary = rotated.apply_blast(rotated.to_global(Vector3(0, 0.5, 0)),
        {"radius": 2.2, "source": "rotated_test"})
    await wait_frames(3)
    check(rotated_result.accepted and not rotated_result.direct_ids.is_empty() and not ray_hits(rotated),
        "rotated panel converts world blast input into its local plane")

    visual.reset_panel()
    await wait_frames(3)
    check(visual.ledger().structure == 9 and visual.ledger().missing_area == 0.0,
        "reset restores the complete structural ledger")
    check(visual.ledger().active_fragments == 0 and ray_hits(visual),
        "reset clears debris and restores collision")
    check(visual.geometry_status().queryable, "reset geometry is queryable after synchronization")

    for panel: Node3D in [visual, no_debris, rotated]:
        panel.queue_free()
    await wait_frames(2)
    _complete()


func _complete() -> void:
    print("[PANEL-WALL] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)
