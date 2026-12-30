extends Node3D
## 一次性量尺：同一套「走到每个目标要多少米」的口径，分别量别墅与北仓。
## 用来把北仓的 S/A/B 用时上限从"拍脑袋"变成一个按路线长度推出来的数。
## 用法：godot --headless --path . res://tests/probe_travel.tscn

const LB = preload("res://scripts/world/level_builder.gd")
const Depot = preload("res://scripts/world/depot_builder.gd")

var _label := ""
var _map_of := {}
var _entry := Vector3.ZERO


func _ready() -> void:
    await _run("villa", LB, "夜袭别墅")
    await _run("depot", Depot, "北仓")
    get_tree().quit(0)


func _run(name: String, builder: GDScript, tag: String) -> void:
    _label = tag
    _entry = builder.PLAYER_ENTRY
    builder.build(self)
    await get_tree().physics_frame
    await get_tree().physics_frame
    builder.bake_nav(self)
    builder.spawn_enemies(self, 20261005, GameState.diff_cfg())
    builder.spawn_hostages(self, 20261005)
    builder.spawn_evidence(self, 20261005)
    for i in 150:
        await get_tree().physics_frame
    _measure(builder)
    # 拆干净再建下一张图：两张图共用一个 world，导航图必须一张一张来
    for c in get_children():
        c.queue_free()
    await get_tree().physics_frame
    await get_tree().physics_frame


func _measure(builder: GDScript) -> void:
    var map := get_world_3d().navigation_map
    var total := 0.0
    var far := 0.0
    var n := 0
    var targets: Array = []
    for e in get_tree().get_nodes_in_group("enemies"):
        targets.append((e as Node3D).global_position)
    for h in get_tree().get_nodes_in_group("hostages"):
        targets.append((h as Node3D).global_position)
    for ev in get_tree().get_nodes_in_group("evidence"):
        targets.append((ev as Node3D).global_position + Vector3(0, -0.15, 0))
    for t in targets:
        var p := NavigationServer3D.map_get_path(map, _entry, t as Vector3, true)
        if p.size() < 2:
            print("[TRAVEL] %s 走不到 %s" % [_label, str(t)])
            continue
        var d := _len(p)
        total += d
        far = maxf(far, d)
        n += 1
    # 直线"最短一圈"只是下界，真正有意义的是绕开墙与货架之后的路程
    print("[TRAVEL] %s：目标 %d 个，路程合计 %.1fm，最远单个 %.1fm，平均 %.1fm" % [_label, n, total, far, total / maxf(1.0, float(n))])


func _len(path: PackedVector3Array) -> float:
    var d := 0.0
    for i in range(1, path.size()):
        var v: Vector3 = path[i] - path[i - 1]
        v.y = 0.0
        d += v.length()
    return d
