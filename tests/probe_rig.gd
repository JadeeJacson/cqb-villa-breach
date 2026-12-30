extends SceneTree
## 关节树自检：确认骨架建对了、姿势真的在动、刚体不变量成立。
## 用法：Godot_console.exe --headless --path . --script res://tests/probe_rig.gd

var _pass := 0
var _fail := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
    if ok:
        _pass += 1
        print("  [ok] %s %s" % [label, detail])
    else:
        _fail += 1
        print("  [FAIL] %s %s" % [label, detail])


func _initialize() -> void:
    _run()


func _run() -> void:
    var rig := HumanoidRig.new()
    root.add_child(rig)
    rig.build({
        "cloth": _mat(Color(0.13, 0.13, 0.16)),
        "skin": _mat(Color(0.55, 0.42, 0.34)),
        "vest": _mat(Color(0.09, 0.09, 0.11)),
        "helmet": _mat(Color(0.2, 0.22, 0.2)),
        "boots": _mat(Color(0.1, 0.1, 0.11)),
    })
    await process_frame

    print("=== 骨架 ===")
    _check("20 个关节", rig.joints.size() == 20, "实际 %d" % rig.joints.size())
    for b in ["Hips", "Chest", "Neck", "Head", "UpperArm_L", "LowerArm_L", "Hand_L",
            "UpperArm_R", "LowerArm_R", "Hand_R", "Thigh_L", "Shin_L", "Foot_L",
            "Thigh_R", "Shin_R", "Foot_R"]:
        _check("有 %s" % b, rig.joint(b) != null)

    print("=== 左右命名（Godot 约定：朝 -Z，右手边 = +X）===")
    _check("_L 在 -X", rig.joint("UpperArm_L").position.x < 0.0,
        "x=%.3f" % rig.joint("UpperArm_L").position.x)
    _check("_R 在 +X", rig.joint("UpperArm_R").position.x > 0.0,
        "x=%.3f" % rig.joint("UpperArm_R").position.x)
    _check("肩关节镜像等距",
        absf(absf(rig.joint("UpperArm_L").position.x)
            - absf(rig.joint("UpperArm_R").position.x)) < 0.001)

    print("=== 静止姿势的硬指标 ===")
    _settle(rig, 1.0)
    var head_y := rig.point_of("Head").y
    _check("头高在 1.5m 附近", head_y > 1.4 and head_y < 1.8, "%.3f" % head_y)
    var foot_y := rig.point_of("Foot_L").y
    _check("脚在地面附近", absf(foot_y - 0.12) < 0.06, "%.3f" % foot_y)

    print("=== 刚体不变量：骨节长度不随姿势变 ===")
    # 注意量的是**骨节**长度，不是肩→手的直线距离：
    # 弯肘时那条直线当然会变短，那是正常的；不变的是每根骨自身的长度。
    for n in ["relaxed", "aim", "kneel", "cuffed", "downed"]:
        rig.set_pose_named(n)
        _settle(rig, 1.2)
        var ua := rig.point_of("UpperArm_L").distance_to(rig.point_of("LowerArm_L"))
        var la := rig.point_of("LowerArm_L").distance_to(rig.point_of("Hand_L"))
        var ua_r := rig.point_of("UpperArm_R").distance_to(rig.point_of("LowerArm_R"))
        var la_r := rig.point_of("LowerArm_R").distance_to(rig.point_of("Hand_R"))
        _check("%s 上臂/前臂长度守恒" % n,
            absf(ua - 0.34) < 0.001 and absf(la - 0.30) < 0.001
            and absf(ua_r - 0.34) < 0.001 and absf(la_r - 0.30) < 0.001,
            "L=%.4f+%.4f R=%.4f+%.4f (目标 0.340+0.300)" % [ua, la, ua_r, la_r])
        var th := rig.point_of("Thigh_L").distance_to(rig.point_of("Shin_L"))
        var sh := rig.point_of("Shin_L").distance_to(rig.point_of("Foot_L"))
        _check("%s 大腿/小腿长度守恒" % n,
            absf(th - 0.38) < 0.001 and absf(sh - 0.34) < 0.001,
            "%.4f+%.4f (目标 0.380+0.340)" % [th, sh])

    print("=== 膝盖只向后弯（shin.rotation.x 恒 ≤ 0）===")
    for n in ["relaxed", "aim", "kneel", "cuffed", "downed"]:
        rig.set_pose_named(n)
        _settle(rig, 1.2)
        _check("%s 双膝不前折" % n,
            rad_to_deg(rig.joint("Shin_L").rotation.x) <= 0.01
            and rad_to_deg(rig.joint("Shin_R").rotation.x) <= 0.01,
            "L=%.1f° R=%.1f°" % [rad_to_deg(rig.joint("Shin_L").rotation.x),
                rad_to_deg(rig.joint("Shin_R").rotation.x)])

    print("=== 姿势确实在动（不是空姿势）===")
    var snapshots := {}
    for n in ["relaxed", "aim", "kneel", "cuffed", "downed"]:
        rig.set_pose_named(n)
        _settle(rig, 1.2)
        snapshots[n] = _snap(rig)
    _check("aim 与 relaxed 不同", _delta(snapshots["relaxed"], snapshots["aim"]) > 0.01,
        "%.4f" % _delta(snapshots["relaxed"], snapshots["aim"]))
    _check("kneel 与 relaxed 不同", _delta(snapshots["relaxed"], snapshots["kneel"]) > 0.01,
        "%.4f" % _delta(snapshots["relaxed"], snapshots["kneel"]))
    _check("cuffed 与 kneel 不同", _delta(snapshots["kneel"], snapshots["cuffed"]) > 0.01,
        "%.4f" % _delta(snapshots["kneel"], snapshots["cuffed"]))

    print("=== 举手（kneel）：双手高于头 ===")
    rig.set_pose_named("kneel")
    _settle(rig, 1.5)
    _check("双手高于头", rig.point_of("Hand_L").y > rig.point_of("Head").y + 0.05,
        "L=%.3f head=%.3f" % [rig.point_of("Hand_L").y, rig.point_of("Head").y])
    _check("双手左右分开", absf(rig.point_of("Hand_L").x - rig.point_of("Hand_R").x) > 0.2,
        "间距 %.3f" % absf(rig.point_of("Hand_L").x - rig.point_of("Hand_R").x))

    print("=== 双膝跪：髋真的降下去了 ===")
    rig.set_pose_named("relaxed")
    _settle(rig, 1.5)
    var hip_rest := rig.point_of("Hips").y
    rig.set_pose_named("kneel")
    _settle(rig, 1.5)
    var hip_low := rig.point_of("Hips").y
    _check("跪下时髋下降 >0.4m", hip_rest - hip_low > 0.4,
        "%.3f -> %.3f (降 %.3f)" % [hip_rest, hip_low, hip_rest - hip_low])
    _check("跪下后头仍高于髋", rig.point_of("Head").y > hip_low + 0.4,
        "head=%.3f hip=%.3f" % [rig.point_of("Head").y, hip_low])
    _check("跪姿脚踝仍接近地面", rig.point_of("Foot_L").y < 0.20,
        "%.3f" % rig.point_of("Foot_L").y)

    print("=== 走路周期 ===")
    rig.set_pose_named("relaxed")
    _settle(rig, 1.0)
    var foot_rest := rig.point_of("Foot_L").y
    var min_foot := 99.0
    var max_foot := -99.0
    for i in 120:
        rig.update(1.0 / 60.0, 2.4)
        var fy := rig.point_of("Foot_L").y
        min_foot = minf(min_foot, fy)
        max_foot = maxf(max_foot, fy)
    _check("走路时腿真的摆动", max_foot - min_foot > 0.02,
        "脚高 %.3f ~ %.3f" % [min_foot, max_foot])
    _check("走路时脚不陷进地里太多", min_foot > foot_rest - 0.22,
        "最低 %.3f (静止 %.3f)" % [min_foot, foot_rest])

    print("=== 冻结：一次性动作期间姿势插值不得覆盖 ===")
    rig.set_pose_named("relaxed")
    _settle(rig, 1.0)
    rig.freeze(["UpperArm_L"])
    rig.set_pose_named("kneel")
    for i in 30:
        rig.update(1.0 / 60.0, 0.0)
    var arm_x := rig.joint("UpperArm_L").rotation.x
    _check("被冻结的关节没有跳到新姿势", absf(rad_to_deg(arm_x)) < 60.0,
        "%.1f° (kneel 该是 150°)" % rad_to_deg(arm_x))
    rig.unfreeze()
    for i in 60:
        rig.update(1.0 / 60.0, 0.0)
    _check("解冻后能跟上新姿势", absf(rad_to_deg(rig.joint("UpperArm_L").rotation.x) - 150.0) < 12.0,
        "%.1f°" % rad_to_deg(rig.joint("UpperArm_L").rotation.x))

    print("=== 双膝跪几何：胫骨和脚掌必须真的贴地 ===")
    # 玩家反馈过「既不像蹲也不像跪」。区别全在几何上：跪是膝盖着地、小腿平躺、
    # 脚掌平贴、脚踝在髋正下方；蹲是脚掌着地、膝盖离地老高。
    # 这几条一旦被改坏（或者只降髋不改腿角度），人就退回「矮了一截」的假姿态。
    rig.set_pose_named("relaxed")
    _settle(rig, 1.0)
    var stand_head := rig.point_of("Head").y
    for pose in ["kneel", "cuffed"]:
        rig.set_pose_named(pose)
        _settle(rig, 1.2)
        var knee := rig.point_of("Shin_L")
        var ankle := rig.point_of("Foot_L")
        var hip := rig.point_of("Hips")
        var shin_bot := _subtree_bottom(rig.joint("Shin_L"))
        var foot_bot := _subtree_bottom(rig.joint("Foot_L"))
        print("  %-7s 髋 %.3f  膝 %.3f  踝 %.3f  胫骨最低 %.3f  脚掌最低 %.3f  头 %.3f"
            % [pose, hip.y, knee.y, ankle.y, shin_bot, foot_bot, rig.point_of("Head").y])
        _check("%s 膝盖着地（不是蹲）" % pose, knee.y < 0.2, "膝 %.3f" % knee.y)
        _check("%s 胫骨没插进地板" % pose, shin_bot > -0.02, "%.3f" % shin_bot)
        _check("%s 脚掌贴地" % pose, foot_bot > -0.02 and foot_bot < 0.08, "%.3f" % foot_bot)
        _check("%s 脚踝在髋正下方（重心不前倾）" % pose, absf(ankle.z) < 0.10,
            "踝 z=%.3f" % ankle.z)
        _check("%s 头比站着低得多" % pose, rig.point_of("Head").y < stand_head - 0.5,
            "站 %.3f → 跪 %.3f" % [stand_head, rig.point_of("Head").y])
        # 倒地是唯一「躺地上」的姿势，不能被跪姿的改动带偏
        _check("%s 髋高度合理（不是塌在地上）" % pose, hip.y > 0.2, "髋 %.3f" % hip.y)

    print("")
    print("=========================================")
    print("PASS %d   FAIL %d" % [_pass, _fail])
    print("=========================================")
    quit(0 if _fail == 0 else 1)


# ---- 工具 ----------------------------------------------------------

func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    return m


## 跑若干帧让姿势平滑到位
func _settle(rig: HumanoidRig, seconds: float) -> void:
    for i in int(seconds * 60.0):
        rig.update(1.0 / 60.0, 0.0)


func _snap(rig: HumanoidRig) -> Dictionary:
    var out := {}
    for k in rig.joints:
        out[k] = (rig.joints[k] as Node3D).global_position
    return out


func _delta(a: Dictionary, b: Dictionary) -> float:
    var m := 0.0
    for k in a:
        if b.has(k):
            m = maxf(m, (a[k] as Vector3).distance_to(b[k]))
    return m


## 一组子树网格在世界空间的最低点（判断有没有插进地板）
func _subtree_bottom(node: Node3D) -> float:
    var lo := INF
    var stack: Array[Node] = [node]
    while not stack.is_empty():
        var nd: Node = stack.pop_back()
        if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
            var mi := nd as MeshInstance3D
            var box := mi.get_aabb()
            var xf := mi.global_transform
            for i in 8:
                var corner := Vector3(
                    box.position.x if (i & 1) else box.end.x,
                    box.position.y if (i & 2) else box.end.y,
                    box.position.z if (i & 4) else box.end.z)
                lo = minf(lo, (xf * corner).y)
        for ch in nd.get_children():
            stack.append(ch)
    return lo