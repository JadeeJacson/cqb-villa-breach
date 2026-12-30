extends Node3D
## 增援真实工厂的落点契约：同帧重复生成、已有角色占位、让开后恢复、物理稳定。
const Reinforcements = preload("res://scripts/world/reinforcements.gd")

var _checks := 0
var _errors := 0


func _ready() -> void:
    _run.call_deferred()


func _ok(good: bool, label: String) -> void:
    _checks += 1
    if not good:
        _errors += 1
    print("  OK   " if good else "[FAIL] ", label)


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
    var body := StaticBody3D.new()
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collider.shape = shape
    body.add_child(collider)
    body.position = at
    add_child(body)
    return body


func _run() -> void:
    seed(20261014)
    GameState.mission = 0
    GameState.difficulty = GameState.DIFF_STANDARD
    Effects.level_root = self
    _box(Vector3(50, -0.25, 50), Vector3(20, 0.5, 20))
    _box(Vector3(37.5, 1.5, 37.5), Vector3(3, 3, 3))  # 玩家与入口之间的真实视线遮挡
    var region := NavigationRegion3D.new()
    var mesh := NavigationMesh.new()
    mesh.set_vertices(PackedVector3Array([
        Vector3(40, 0, 40), Vector3(60, 0, 40),
        Vector3(60, 0, 60), Vector3(40, 0, 60),
    ]))
    mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
    region.navigation_mesh = mesh
    add_child(region)
    var player := Player.new()
    player.position = Vector3(25, 0, 25)
    add_child(player)
    player.set_process(false)
    player.set_physics_process(false)
    for _sync in 3:
        await get_tree().physics_frame
    NavigationServer3D.map_force_update(get_world_3d().navigation_map)
    var factory := Reinforcements.new()
    add_child(factory)
    factory.setup(self, null, null, [Vector3(50, 0.1, 50)], [], 12, Vector3.ZERO)
    _ok(factory._spawn_one(0), "空入口确实通过距离、遮挡、导航与胶囊检查，真实生成第一人")
    var first: Enemy = null
    if not factory.spawned_ids.is_empty():
        first = instance_from_id(factory.spawned_ids[0]) as Enemy
    if first != null:
        first.set_process(false)
        first.set_physics_process(false)
    _ok(not factory._spawn_one(0) and factory.spawned_ids.size() == 1,
        "同一物理帧不能在第一人身上叠出第二人（未同步占位也算占用）")
    for _sync in 2:
        await get_tree().physics_frame
    _ok(not factory._spawn_one(0) and factory.spawned_ids.size() == 1,
        "物理同步之后仍拒绝被角色胶囊占用的入口")
    if first != null:
        first.position = Vector3(54, 0.1, 50)
    for _sync in 2:
        await get_tree().physics_frame
    _ok(factory._spawn_one(0) and factory.spawned_ids.size() == 2,
        "前一人让开之后恢复生成，不能把整条波次永久堵死")
    var enemies: Array[Enemy] = []
    for id in factory.spawned_ids:
        var e := instance_from_id(id) as Enemy
        if e != null:
            e.set_process(false)
            e.set_physics_process(false)
            enemies.append(e)
    var stable := enemies.size() == 2
    for _tick in 90:
        for e in enemies:
            e._hold(1.0 / 60.0)
            stable = stable and absf(e.position.y) < 0.5
        await get_tree().physics_frame
    _ok(stable, "两名真实生成角色在平地重力/碰撞下保持脚点稳定，不再重叠起飞")
    var platforms_ok := not enemies.is_empty()
    for e in enemies:
        platforms_ok = platforms_ok and (e.platform_floor_layers & (2 | 8)) == 0 \
            and (e.platform_floor_layers & 1) != 0
    _ok(platforms_ok, "角色不把玩家/同伴当移动地台，仍保留地面平台层")
    for e in enemies:
        e.free()
    Effects.level_root = null
    print("[SPAWN] checks=%d failed=%d" % [_checks, _errors])
    get_tree().quit(_errors)