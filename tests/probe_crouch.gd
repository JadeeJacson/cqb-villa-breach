extends Node3D
## 一次性探针：量蹲下与探头**真的长什么样**，并把几条容易假绿的接线钉住。
##
## 要回答的四件事：
##   1. `crouch` 从 0 推到 1，眼睛/头顶/髋各降到哪里，脚有没有插进地板或飘起来
##      （腿部四个数是 solve_crouch.gd 搜出来的，但那是**裸姿势**下搜的；
##       运行时它叠在 POSE_AIM 上（胸 already +5°、头 -7°），所以必须重测一遍）
##   2. `lean` 的**符号**：`lean > 0` 到底往哪一侧倒。这条不许靠欧拉角推导 ——
##      受击侧倾与门的摆向都栽过同一个坑（符号猜反、量级全对、绿灯照过）。
##      判据绑物理含义：头关节的世界 x 往哪边走，就叫往哪边探。
##   3. 静止早退还管不管用：关节树有「姿势没变就整帧跳过」的优化，
##      新加的 crouch/lean 如果没进那道门，表现就是"蹲到一半永远僵在那儿"。
##   4. 地面姿态保护：跪着的人不该再叠一层蹲（POSE_KNEEL_LEGS 已经把小腿折到 -157.5°）。
##
## 用法：godot --headless --path . res://tests/probe_crouch.tscn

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
    await get_tree().process_frame

    # 类型写 HumanoidRig 而不是 Node3D：GDScript 对**标了类型的变量**会在编译期查方法，
    # 写成基类就变成"找不到成员 joint()/update()"，而这条只在整轮里才炸得出来。
    var rig: HumanoidRig = HumanoidRig.new()
    add_child(rig)
    rig.build({
        "cloth": _mat(), "skin": _mat(), "vest": _mat(),
        "helmet": _mat(), "boots": _mat(),
    })
    await get_tree().physics_frame

    print("=== 基准：交持枪姿势站着 ===")
    rig.set_pose_named("aim")
    rig.crouch = 0.0
    rig.lean = 0.0
    _run(rig, 150)
    var stand := _measure(rig)
    _print_profile("站姿(aim)", stand)
    _check("站着时脚没插进地板（0.005 是这套骨架站立时的天然缝）",
        stand["foot_min"] >= 0.0 and stand["foot_min"] <= 0.06,
        "脚掌最低 %.3f" % stand["foot_min"])
    _check("站着时髋在基准高度", absf(stand["hip"] - 0.86) < 0.02, "髋 y=%.3f" % stand["hip"])
    print("      站着的人体剖面：头盒 %.3f~%.3f｜躯干盒 %.3f~%.3f｜髋盒底 %.3f"
        % [stand["head_bot"], stand["head_top"], stand["chest_bot"], stand["chest_top"],
            stand["hips_bot"]])

    print("")
    print("=== 蹲满（crouch=1，叠在持枪姿势上）===")
    rig.crouch = 1.0
    _run(rig, 200)
    var crouched := _measure(rig)
    _print_profile("蹲姿(aim+crouch)", crouched)
    print("      站着剖面：头盒 %.3f~%.3f｜躯干盒 %.3f~%.3f｜髋盒底 %.3f"
        % [stand["head_bot"], stand["head_top"], stand["chest_bot"], stand["chest_top"],
            stand["hips_bot"]])
    print("      蹲着剖面：头盒 %.3f~%.3f｜躯干盒 %.3f~%.3f｜髋盒底 %.3f"
        % [crouched["head_bot"], crouched["head_top"], crouched["chest_bot"],
            crouched["chest_top"], crouched["hips_bot"]])
    print("      → 掩体分档线由这两列量出来：站着藏头要顶面 ≥%.2f｜蹲着藏头 ≥%.2f｜蹲着至少藏住躯干 ≥%.2f"
        % [stand["head_bot"], crouched["head_bot"], crouched["chest_bot"]])
    _check("蹲下眼睛确实降到 1.2~1.4 这一档", crouched["eye"] > 1.2 and crouched["eye"] < 1.4,
        "眼线 %.3f（站着 %.3f，降 %.3fm）" % [crouched["eye"], stand["eye"], stand["eye"] - crouched["eye"]])
    _check("脚掌还踩在地上（没飘起来）", crouched["foot_min"] >= 0.015,
        "脚掌最低 %.3f" % crouched["foot_min"])
    _check("脚掌没插进地板", crouched["foot_min"] <= 0.06, "脚掌最低 %.3f" % crouched["foot_min"])
    _check("胫骨不插地", crouched["shin_min"] >= 0.015, "胫骨最低 %.3f" % crouched["shin_min"])
    _check("膝盖确实前伸（这是蹲不是跪）", crouched["knee_z"] < -0.12,
        "膝 z=%.3f" % crouched["knee_z"])
    _check("髋降到 0.50 附近", absf(crouched["hip"] - 0.50) < 0.06, "髋 y=%.3f" % crouched["hip"])
    _check("头顶比站着低 0.3m 以上", stand["head_top"] - crouched["head_top"] > 0.3,
        "头顶 %.3f → %.3f" % [stand["head_top"], crouched["head_top"]])

    print("")
    print("=== 半蹲（crouch=0.5 该在两点之间）===")
    rig.crouch = 0.5
    _run(rig, 200)
    var half := _measure(rig)
    _check("半蹲线性插在站与蹲之间",
        half["eye"] < stand["eye"] - 0.05 and half["eye"] > crouched["eye"] + 0.05,
        "眼线 站 %.3f → 半 %.3f → 满 %.3f" % [stand["eye"], half["eye"], crouched["eye"]])

    print("")
    print("=== 探头符号：lean>0 到底往哪边倒 ===")
    rig.crouch = 0.0
    rig.lean = 1.0
    _run(rig, 200)
    var right := _measure(rig)
    rig.lean = -1.0
    _run(rig, 200)
    var left := _measure(rig)
    print("      lean=+1 头 x=%.3f y=%.3f｜lean=-1 头 x=%.3f｜lean=0 头 x=%.3f"
        % [right["head_x"], right["head_y"], left["head_x"], stand["head_x"]])
    # 角色朝 -Z，他的右舷是 +X。lean>0 定义为"往右探"，那头的世界 x 必须往 +X 走。
    _check("lean>0 把头推向他的右舷(+X)", right["head_x"] > stand["head_x"] + 0.02,
        "%.3f → %.3f" % [stand["head_x"], right["head_x"]])
    _check("lean<0 把头推向他的左舷(-X)", left["head_x"] < stand["head_x"] - 0.02,
        "%.3f → %.3f" % [stand["head_x"], left["head_x"]])
    _check("侧倾时头确实低一点（不是原地转个圈）", right["head_y"] < stand["head_y"],
        "头 y %.3f → %.3f" % [stand["head_y"], right["head_y"]])

    print("")
    print("=== 早退门：新叠加层必须被算进「在动」里 ===")
    rig.lean = 0.0
    rig.crouch = 0.0
    _run(rig, 200)
    var settled_hip := rig.joint("Hips").position.y
    _run(rig, 60)
    _check("到位之后连续 60 帧不再变（早退没被新变量永久放行）",
        is_equal_approx(rig.joint("Hips").position.y, settled_hip))
    rig.crouch = 1.0
    rig.update(1.0 / 60.0, 0.0)
    var first_step := rig.joint("Hips").position.y
    _check("刚改目标的第一帧就动了（easing 进了放行条件，不是等走路才动）",
        first_step < settled_hip - 0.005,
        "髋 y %.3f → %.3f" % [settled_hip, first_step])

    print("")
    print("=== 地面姿态保护：跪着不该再叠一层蹲 ===")
    rig.set_pose_named("kneel")
    rig.crouch = 1.0
    _run(rig, 200)
    var kn := _measure(rig)
    _check("跪姿下 crouch 被归零（髋回到跪的基准 0.30）",
        absf(kn["hip"] - (0.86 - 0.56)) < 0.03, "髋 y=%.3f" % kn["hip"])
    _check("跪姿下小腿还是跪的那个角（没被折两遍）",
        absf(rad_to_deg(rig.joint("Shin_L").rotation.x) + 157.5) < 6.0,
        "Shin_L x=%.1f°" % rad_to_deg(rig.joint("Shin_L").rotation.x))

    _quit()


## 与运行时同一份驱动：姿势到位、腿部世界坐标量真实盒子的包围
func _measure(rig: HumanoidRig) -> Dictionary:
    var head: Node3D = rig.joint("Head")
    var chest: Node3D = rig.joint("Chest")
    return {
        "eye": head.global_position.y + HumanoidRig.EYE_LOCAL_Y,
        "head_x": head.global_position.x,
        "head_y": head.global_position.y,
        "head_top": _subtree_top(head),
        "head_bot": _subtree_bottom(head),
        "chest_top": _subtree_top(chest),
        "chest_bot": _subtree_bottom(chest),
        "hips_bot": _subtree_bottom(rig.joint("Hips")),
        "hip": rig.joint("Hips").position.y,
        "knee_z": rig.point_of("Shin_L").z,
        "shin_min": _subtree_bottom(rig.joint("Shin_L")),
        "foot_min": _subtree_bottom(rig.joint("Foot_L")),
    }


func _print_profile(tag: String, m: Dictionary) -> void:
    print("      %s：眼线 %.3f｜头关节 %.3f｜头顶 %.3f｜髋 %.3f｜膝 z %.3f｜胫骨最低 %.3f｜脚掌最低 %.3f"
        % [tag, m["eye"], m["head_y"], m["head_top"], m["hip"], m["knee_z"],
            m["shin_min"], m["foot_min"]])


func _run(rig: HumanoidRig, frames: int) -> void:
    for i in frames:
        rig.update(1.0 / 60.0, 0.0)


func _subtree_bottom(node: Node3D) -> float:
    return _subtree_extremum(node, true)


func _subtree_top(node: Node3D) -> float:
    return _subtree_extremum(node, false)


## 只量这块关节**自己的**网格，不含子关节 —— 上一版探针量了整棵子树，
## 于是"Hips 盒子 0.02~1.48"这种数是髋带着脑袋一起算出来的，读不出人体剖面。
func _subtree_extremum(node: Node3D, want_min: bool) -> float:
    var out := INF if want_min else -INF
    var stack: Array[Node] = [node]
    while not stack.is_empty():
        var nd: Node = stack.pop_back()
        if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null \
                and (nd as Node3D).get_parent() == node:
            var mi := nd as MeshInstance3D
            var box := mi.get_aabb()
            var xf := mi.global_transform
            for i in 8:
                var corner := Vector3(
                    box.position.x if (i & 1) else box.end.x,
                    box.position.y if (i & 2) else box.end.y,
                    box.position.z if (i & 4) else box.end.z)
                var y := (xf * corner).y
                if want_min:
                    out = minf(out, y)
                else:
                    out = maxf(out, y)
        for ch in nd.get_children():
            stack.append(ch)
    return out


func _mat() -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = Color(0.2, 0.2, 0.24)
    return m


func _quit() -> void:
    print("")
    print("=========================================")
    print("PASS %d   FAIL %d" % [_pass, _fail])
    print("=========================================")
    get_tree().quit(0 if _fail == 0 else 1)
