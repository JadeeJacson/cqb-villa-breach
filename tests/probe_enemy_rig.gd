extends Node3D
## 敌人接入关节树后的集成探针。重点验三件事：
##   1) 判定框真的挂在关节上，不再是根节点的固定坐标
##   2) 跪下/倒地后头部判定跟着降下来（旧版会停在 1.58m 的站立高度）
##   3) 枪挂在右手上之后，枪口依然准确指向目标（躯干+手臂的俯仰没被算两遍）
## 用法：godot --headless --path . res://tests/probe_enemy_rig.tscn

var _pass := 0
var _fail := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
    if ok:
        _pass += 1
        print("  [ok] %s %s" % [label, detail])
    else:
        _fail += 1
        print("  [FAIL] %s %s" % [label, detail])


func _ready() -> void:
    _floor()
    var e := Enemy.new()
    e.kind = Enemy.Kind.RIFLE
    e.name = "TestEnemy"
    add_child(e)
    await get_tree().physics_frame
    await get_tree().process_frame
    await _settle(e, 0.6)

    print("=== 关节树接入 ===")
    var rig: HumanoidRig = e.get("_rig")
    _check("敌人带上了关节树", rig != null)
    if rig == null:
        _quit()
        return
    _check("20 个关节", rig.joints.size() == 20, "实际 %d" % rig.joints.size())
    _check("眼睛挂在头关节下", rig.joint("Head").get_child_count() >= 2,
        "头关节下 %d 个子节点" % rig.joint("Head").get_child_count())
    _check("枪挂在右手上（不是钉在胸口）", rig.joint("Hand_R").has_node("WeaponMount"))

    print("=== 判定框挂在关节上 ===")
    var boxes: Array = e.get_meta("hitboxes", [])
    _check("装了 10 个判定框", boxes.size() == 10, "实际 %d" % boxes.size())
    var on_joint := 0
    for b in boxes:
        var p := (b as Area3D).get_parent()
        if p is Node3D and rig.joints.values().has(p):
            on_joint += 1
    _check("全部挂在关节下", on_joint == boxes.size(),
        "%d/%d" % [on_joint, boxes.size()])

    print("=== 头部判定跟着头走 ===")
    var head_box := _find_box(boxes, Hitboxes.HEAD)
    _check("找到头部判定框", head_box != null)
    if head_box != null:
        # 注意量的是**碰撞形状**的世界坐标：Area3D 节点本身挂在关节原点，
        # 偏移写在子 CollisionShape3D 上。
        var y0 := _shape_pos(head_box).y
        var head_y: float = rig.point_of("Head").y
        _check("头框贴着头关节", absf(y0 - (head_y + 0.13)) < 0.03,
            "框 %.3f / 头 %.3f (期望框=头+0.13)" % [y0, head_y])
        var _h0 := y0

        print("=== 关键回归：跪下后头部判定必须降下来 ===")
        e.call("_surrender")
        await _settle(e, 1.2)
        var y1 := _shape_pos(head_box).y
        _check("跪下后头框明显降低", y1 < _h0 - 0.25,
            "%.3f -> %.3f (降 %.3f)" % [_h0, y1, _h0 - y1])
        _check("跪姿头部仍在身体之上", rig.point_of("Head").y > rig.point_of("Hips").y + 0.5,
            "head=%.3f hips=%.3f" % [rig.point_of("Head").y, rig.point_of("Hips").y])
        _check("跪姿双手高于头",
            rig.point_of("Hand_L").y > rig.point_of("Head").y,
            "手 %.3f / 头 %.3f" % [rig.point_of("Hand_L").y, rig.point_of("Head").y])
        _check("跪姿膝关节真的弯了",
            absf(rad_to_deg(rig.joint("Shin_L").rotation.x)) > 30.0,
            "L=%.1f° R=%.1f°" % [rad_to_deg(rig.joint("Shin_L").rotation.x),
                rad_to_deg(rig.joint("Shin_R").rotation.x)])

        print("=== 上铐 ===")
        e.call("arrest")
        await _settle(e, 1.0)
        _check("上铐后是 cuffed 姿势", rig.pose_name() == "cuffed", rig.pose_name())
        _check("上铐后白旗摘掉了", rig.joint("Head").get_node_or_null("WhiteFlag") == null)

        print("=== 倒地 ===")
        e.call("_die", false)
        await _settle(e, 1.0)
        _check("倒地后是 downed 姿势", rig.pose_name() == "downed", rig.pose_name())
        var box_off := _shape_pos(head_box).y - e.global_position.y
        _check("倒地铁判定跟着躺平降到地面附近", box_off < 0.6,
            "离地 %.3f" % box_off)

    print("=== 枪口指向（活人状态，另起一个）===")
    var e2 := Enemy.new()
    e2.kind = Enemy.Kind.MARKSMAN
    add_child(e2)
    await get_tree().physics_frame
    await _settle(e2, 0.5)
    var rig2: HumanoidRig = e2.get("_rig")
    # 手动摆一个交战姿态：躯干前俯 + 枪俯仰，看两者有没有叠加成双倍
    rig2.aim_pitch = -18.0
    rig2.aim_weight = 0.55
    await _settle(e2, 0.6)
    var gun: Node3D = e2.get("_gun")
    var muzzle: Node3D = e2.get("_muzzle")
    _check("枪挂在右手关节下（不是钉在胸口）", gun.get_parent() == rig2.joint("Hand_R"),
        "父节点是 %s" % (gun.get_parent().name if gun.get_parent() else "无"))
    # 枪现在挂在 Hand_R 上，手链里有肩关节的 Z 外展，所以「各关节 rotation.x 相加」
    # 已经不是正确的俯仰近似了 —— 实测那种写法会把请求的 -10° 算成 -89°（枪指向脚下）。
    # 所以断言必须量**枪口实际**的世界仰角，那才是玩家和子弹看到的东西。
    e2.call("_set_gun_pitch", deg_to_rad(-10.0), 1.0)
    await e2.get_tree().process_frame
    var fwd := -(muzzle.global_transform.basis.z)
    var world_pitch := rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
    _check("枪口世界俯仰 = 请求的 -10°（端到端，不靠 Euler 分量相加）",
        absf(world_pitch + 10.0) < 2.5,
        "枪口实际俯仰 %.1f°（请求 -10°）" % world_pitch)
    _check("枪口节点存在且在枪上", muzzle != null and muzzle.get_parent() == gun)

    _quit()


func _settle(e: Node, seconds: float) -> void:
    for i in int(seconds * 60.0):
        await get_tree().physics_frame


func _find_box(boxes: Array, part: String) -> Area3D:
    for b in boxes:
        if String((b as Area3D).get_meta("body_part", "")) == part:
            return b
    return null


## 判定框真正的位置在子 CollisionShape3D 上（Area3D 本身挂在关节原点）
func _shape_pos(a: Area3D) -> Vector3:
    for c in a.get_children():
        if c is CollisionShape3D:
            return (c as CollisionShape3D).global_position
    return a.global_position


func _floor() -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    var cs := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(40, 1, 40)
    cs.shape = box
    cs.position.y = -0.5
    body.add_child(cs)
    add_child(body)


func _quit() -> void:
    print("")
    print("=========================================")
    print("PASS %d   FAIL %d" % [_pass, _fail])
    print("=========================================")
    get_tree().quit(0 if _fail == 0 else 1)