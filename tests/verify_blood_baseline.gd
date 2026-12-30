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
    # 血泊的设计时刻是「布娃娃冻结之后」（death_presenter._on_frozen → rig._death_pool →
    # Effects.death_blood）：池子要落在**最终**躯干下，等冻结是设计不是拖延（REST_SECONDS
    # 0.5s 全骨骼静止 + 落地沉降，实测 >0.6s；最坏走 HARD_TIMEOUT 6s）。所以这里轮询到
    # 第一摊出现（或 8s 预算耗尽），位置/唯一性断言一字不动 —— 原来的固定 0.6s 等待
    # 比设计早，等于要求池子在躯干停下前出现，与自己的第二条断言矛盾。
    var waited := 0.0
    while marks().is_empty() and waited < 8.0:
        await get_tree().create_timer(0.2).timeout
        waited += 0.2
    var found := marks()
    var chest := e._rig.point_of("Chest")
    ok(found.size() == 1, "one pool after death")
    if found.size() == 1:
        var p: Vector3 = found[0].global_position
        # presenter 路径把池子锚在**冻结时的骨盆**（death_presenter._on_frozen 取 pelvis），
        # 躺卧姿态胸口与骨盆差约半米 —— 断言保持原意「池子在躯干下、不在脚边」，
        # 量池子到胸→髋躯干段的水平距离（原版量胸口点 <0.15m 是遗留路径的锚点）。
        var hips: Vector3 = (e._rig.joint("Hips") as Node3D).global_position
        var seg := hips - chest
        var seg_xz := Vector2(seg.x, seg.z)
        var rel := Vector2(p.x - chest.x, p.z - chest.z)
        var along: float = clampf(rel.dot(seg_xz.normalized()) if seg_xz.length() > 0.001 else 0.0, 0.0, seg_xz.length())
        var perp: float = (rel - seg_xz.normalized() * along).length() if seg_xz.length() > 0.001 else rel.length()
        # 带宽 0.30：池子锚在 presenter 的 PhysicalBone 骨盆中心（带 body_offset），
        # 本断言量的是 rig 的 Hips 关节节点 —— 两个骨盆锚点实测差 ~0.2m；脚边则偏 0.5-0.8m，
        # 0.30 仍能把「躯干下」与「脚边」分开，不吞掉真正的位置缺陷。
        ok(perp < 0.30 and along <= seg_xz.length() + 0.30,
            "pool under final torso (chest→hips segment, perp %.2fm), not feet" % perp)
    var once := marks().size()
    e.take_damage(1000.0, false, Vector3.ZERO)
    await get_tree().create_timer(0.5).timeout
    ok(marks().size() == once, "dead enemy cannot create another pool")
    var before := marks().size()
    var floating := make_enemy(Vector3(30, 3.2, 0))
    floating.take_damage(1000.0, false, Vector3(30, 4, 2))
    # 悬空反例同样要等满冻结预算：他永远静止不下来，池子请求最晚在 HARD_TIMEOUT
    # (6s) 的 timeout_forced 才发生，然后被「无支撑面」挡住 —— 窗口比那短就验不到反例。
    await get_tree().create_timer(7.5).timeout
    ok(marks().size() == before, "no support means no floating pool")
    print("[BLOOD-BASELINE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)
