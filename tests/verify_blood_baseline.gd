extends Node3D
var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()
func make_enemy(pos: Vector3) -> Enemy:
    var e := Enemy.new()
    e.position = pos
    add_child(e)
    e.set_process(false)
    e.set_physics_process(false)
    return e
func marks() -> Array[Node]:
    var out: Array[Node] = []
    for n in get_children():
        if n is MeshInstance3D and n.mesh is CylinderMesh:
            out.append(n)
    for n in get_tree().get_nodes_in_group("blood_pool"):
        out.append(n)
    return out
func run() -> void:
    seed(20261015)
    Effects.level_root = self
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(8, 0.2, 8)
    shape.shape = box
    floor_body.add_child(shape)
    floor_body.position.y = -0.1
    add_child(floor_body)
    var e := make_enemy(Vector3.ZERO)
    await get_tree().physics_frame
    await get_tree().physics_frame
    e.take_damage(1000.0, false, Vector3(0, 1, 2))
    await get_tree().create_timer(0.6).timeout
    var found := marks()
    var chest := e._rig.point_of("Chest")
    ok(found.size() == 1, "one pool after death")
    if found.size() == 1:
        var p: Vector3 = found[0].global_position
        ok(Vector2(p.x - chest.x, p.z - chest.z).length() < 0.15, "pool under final torso, not feet")
    var once := marks().size()
    e.take_damage(1000.0, false, Vector3.ZERO)
    await get_tree().create_timer(0.5).timeout
    ok(marks().size() == once, "dead enemy cannot create another pool")
    var before := marks().size()
    var floating := make_enemy(Vector3(30, 3.2, 0))
    floating.take_damage(1000.0, false, Vector3(30, 4, 2))
    await get_tree().create_timer(0.6).timeout
    ok(marks().size() == before, "no support means no floating pool")
    print("[BLOOD-BASELINE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
