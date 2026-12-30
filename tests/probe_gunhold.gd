extends SceneTree
## 枪到底有没有被手握住 —— 数值探针。
##
## 为什么必须单独量：枪挂在 Chest 上（enemy.gd:_build_body），手是姿势算出来的，
## 两者之间**没有任何约束**。挂得对不对、改了姿势角度会不会脱手，只能靠世界坐标算距离，
## 截图肉眼看 995px 的小人分不出「差 5cm」和「差 40cm」。
##
## 挂点/握持点全部从 HumanoidRig 取，脚本里不再另写一份 —— 求解器和实际游戏用两套坐标的话，
## 算出来的角度照样对不上，这正是这次脱手的根因。
##
## 判据：手关节到枪上对应握持点的距离。静止持枪时是毫米级（solve_gunhold.gd 反解出来的），
## 所以阈值给 3cm；走路摆臂叠加层带来的漂移由另一条断言单独量。
##
## 用法：Godot_console.exe --headless --path . --script res://tests/probe_gunhold.gd

const TOL := 0.03         ## 静止时手与握持点的最大误差（米）
const WALK_DRIFT := 0.16  ## 走路摆臂时允许的最大漂移（米）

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
    # 和 enemy.gd 完全一样的挂法（常量同源）：挂在**右手**上
    var gun := Node3D.new()
    gun.name = "WeaponMount"
    gun.transform = HumanoidRig.weapon_hand_local()
    rig.joint("Hand_R").add_child(gun)
    await process_frame

    print("=== 持枪姿势：手与枪的贴合 ===")
    for pose in ["relaxed", "aim"]:
        rig.set_pose_named(pose)
        _settle(rig, 1.0)
        var grip := gun.to_global(HumanoidRig.GRIP_LOCAL)
        var fore := gun.to_global(HumanoidRig.FORE_LOCAL)
        var hr: Vector3 = rig.joint("Hand_R").global_position
        var hl: Vector3 = rig.joint("Hand_L").global_position
        var dr := hr.distance_to(grip)
        var dl := hl.distance_to(fore)
        print("  [%s] 右手离握把 %.3f   左手离护木 %.3f" % [pose, dr, dl])
        print("        握把手 %s  手 %s" % [str(grip.snapped(Vector3.ONE * 0.01)), str(hr.snapped(Vector3.ONE * 0.01))])
        print("        护木手 %s  手 %s" % [str(fore.snapped(Vector3.ONE * 0.01)), str(hl.snapped(Vector3.ONE * 0.01))])
        _check("%s 右手握住握把" % pose, dr <= TOL, "%.3f <= %.2f" % [dr, TOL])
        _check("%s 左手托住护木" % pose, dl <= TOL, "%.3f <= %.2f" % [dl, TOL])

    print("=== 枪跟着手走（不是钉在胸口）===")
    # 这条是「人举着手、枪还扶在胸口」那个矛盾的根因测试：
    # 枪挂在 Hand_R 下，手臂一转枪必须跟着转。钉在 Chest 上时这条会立刻红。
    for pose in ["relaxed", "kneel", "cuffed"]:
        rig.set_pose_named(pose)
        _settle(rig, 1.0)
        var hand: Vector3 = rig.joint("Hand_R").global_position
        var g: Vector3 = gun.global_position
        print("  %-8s 枪相对右手 (%.3f, %.3f, %.3f)  距离 %.3f"
            % [pose, (g - hand).x, (g - hand).y, (g - hand).z,
                hand.distance_to(gun.to_global(HumanoidRig.GRIP_LOCAL))])
        _check("%s 枪就握在右手上" % pose,
            hand.distance_to(gun.to_global(HumanoidRig.GRIP_LOCAL)) <= TOL,
            "%.3f m" % hand.distance_to(gun.to_global(HumanoidRig.GRIP_LOCAL)))
    var held_y := gun.global_position.y
    rig.set_pose_named("kneel")
    _settle(rig, 1.0)
    _check("跪下举手时枪被举起来了（跟着手走）", gun.global_position.y > held_y + 0.3,
        "站着 %.2fm → 跪着举手 %.2fm" % [held_y, gun.global_position.y])

    print("=== 枪口朝向 ===")
    for pose in ["relaxed", "aim"]:
        rig.set_pose_named(pose)
        _settle(rig, 1.0)
        var fwd := -gun.global_transform.basis.z
        var flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
        # 角色正面是 -Z：枪口应该大致朝 -Z，且不能朝天或扎地
        _check("%s 枪口朝前（-Z）" % pose, flat.z < -0.5,
            "水平朝向 %s（z=%.2f）" % [str(flat.snapped(Vector3.ONE * 0.01)), flat.z])
        _check("%s 枪口没有朝天/扎地" % pose, absf(fwd.y) < 0.8,
            "俯仰 y=%.2f（%.1f°）" % [fwd.y, rad_to_deg(asin(fwd.y))])

    print("=== 跪姿时枪跟着手走，不是还扶在胸口 ===")
    # 枪改成挂在 Hand_R 之后，投降跪地的姿势里它必须跟着手抬起来。
    # 这条正是玩家截图里指出的问题（人把手举起来了，枪还在胸口）。
    rig.set_pose_named("relaxed")
    _settle(rig, 1.0)
    var stand_gun_y := gun.global_position.y
    for pose in ["kneel", "cuffed"]:
        rig.set_pose_named(pose)
        _settle(rig, 1.0)
        var gy := gun.global_position.y
        var hy := rig.joint("Hips").global_position.y
        var head_y := rig.joint("Head").global_position.y
        print("  %-7s 枪 %.2fm   髋 %.2fm   头 %.2fm   （站立持枪时枪 %.2fm）"
            % [pose, gy, hy, head_y, stand_gun_y])
        # 跪下会让整个身体降 0.56m，所以「枪相对站立抬了多少」不是判据；
        # 判据是枪相对**这一姿势自己的髋**有多高 —— 那才是「举着手」还是「扶着胸口」。
        if pose == "kneel":
            _check("kneel 枪高举过头顶（不是扶在胸前）", gy > head_y,
                "枪 %.2fm vs 头 %.2fm" % [gy, head_y])
            _check("kneel 枪比站着持枪时更高", gy > stand_gun_y,
                "跪 %.2fm > 站 %.2fm" % [gy, stand_gun_y])
        else:
            _check("cuffed 枪被束在身前腰高（上铐时会被收走）",
                gy > hy and gy < hy + 0.6,
                "枪 %.2fm vs 髋 %.2fm" % [gy, hy])

    print("=== 走路时手会随摆臂漂移，但不该脱手 ===")
    # 摆臂是叠加在姿势之上的，最多把上臂转 ±11°、前臂 ±7°。
    # 量一整个步态周期里的最大漂移，超出就说明摆臂幅度把手甩脱了。
    for pose in ["relaxed", "aim"]:
        rig.set_pose_named(pose)
        _settle(rig, 1.0)
        var worst := 0.0
        for i in 120:
            rig.update(1.0 / 60.0, 2.4)
            var e := maxf(rig.joint("Hand_R").global_position.distance_to(
                    gun.to_global(HumanoidRig.GRIP_LOCAL)),
                rig.joint("Hand_L").global_position.distance_to(
                    gun.to_global(HumanoidRig.FORE_LOCAL)))
            worst = maxf(worst, e)
        _check("%s 走路时手没甩脱" % pose, worst <= WALK_DRIFT,
            "最大漂移 %.3f <= %.2f" % [worst, WALK_DRIFT])

    print("=== 枪口俯仰时两只手还在握点上（2026-10-12 3C 新增）===")
    # 这一段以前根本没有 —— 全部判据都在俯仰 0° 量手，而 `_set_gun_pitch` 只转枪不转手，
    # 所以"俯仰一变左手就脱把"这个洞从项目第一天绿到今天。
    # 现在把枪按运行时的同一个式子（HumanoidRig.weapon_pitch_transform）转起来，
    # 左手交给两骨 IK 跟护木，右手靠"绕握点转"天然不脱。
    for pose in ["relaxed", "aim"]:
        for deg in [0.0, 15.0, 30.0, -20.0]:
            rig.set_pose_named(pose)
            _settle(rig, 0.6)
            var worst_r := 0.0
            var worst_l := 0.0
            for i in 40:
                gun.transform = HumanoidRig.weapon_pitch_transform(deg_to_rad(deg))
                rig.support_hand_on(gun)    # 走游戏同一句：不在探针里另立一套"什么时候接管"的规矩
                rig.update(1.0 / 60.0, 0.0)
                worst_r = maxf(worst_r, rig.joint("Hand_R").global_position.distance_to(
                    gun.to_global(HumanoidRig.GRIP_LOCAL)))
                worst_l = maxf(worst_l, rig.joint("Hand_L").global_position.distance_to(
                    gun.to_global(HumanoidRig.FORE_LOCAL)))
            print("  %-8s 俯仰 %+5.0f°  右手离握把 %.3f  左手离护木 %.3f" % [
                pose, deg, worst_r, worst_l])
            _check("%s 俯仰 %+0.f° 右手不脱握把" % [pose, deg], worst_r <= TOL,
                "%.3f <= %.2f" % [worst_r, TOL])
            _check("%s 俯仰 %+0.f° 左手不脱护木" % [pose, deg], worst_l <= TOL,
                "%.3f <= %.2f" % [worst_l, TOL])
    rig.clear_hand_targets()
    # 反证：把 IK 关掉，同一套俯仰必须量到脱手 —— 否则上面那 8 条绿灯
    # 可能只是"枪压根没转起来"或者"手本来就碰得到"。
    rig.set_pose_named("aim")
    _settle(rig, 0.6)
    var no_ik := 0.0
    for i in 40:
        gun.transform = HumanoidRig.weapon_pitch_transform(deg_to_rad(30.0))
        rig.update(1.0 / 60.0, 0.0)
        no_ik = maxf(no_ik, rig.joint("Hand_L").global_position.distance_to(
            gun.to_global(HumanoidRig.FORE_LOCAL)))
    print("  反证：关掉 IK、俯仰 30°，左手离护木 %.3f" % no_ik)
    _check("反证：没有 IK 时左手确实会脱把（这条要红着才对，所以判 >TOL）",
        no_ik > TOL, "%.3f > %.2f" % [no_ik, TOL])

    # 极限档：servo −59°（= 世界 −35°，就是往楼下那个人瞄）时，肩到护木已经顶到臂长上限，
    # 手会短两三厘米。这不是脱把，是胳膊不够长 —— 所以单独一档、单独一个宽阈，
    # 并把"够不着多少"和"臂长上限"一起打出来：下次这条红了，去找的是高低差，不是 IK。
    rig.set_pose_named("aim")
    _settle(rig, 0.6)
    var arm := HumanoidRig._bone_len("LowerArm_L") + HumanoidRig._bone_len("Hand_L")
    var worst_x := 0.0
    var span := 0.0
    for i in 40:
        gun.transform = HumanoidRig.weapon_pitch_transform(deg_to_rad(-58.7))
        rig.support_hand_on(gun)
        rig.update(1.0 / 60.0, 0.0)
        var t2: Vector3 = gun.to_global(HumanoidRig.FORE_LOCAL)
        span = maxf(span, rig.joint("UpperArm_L").global_position.distance_to(t2))
        worst_x = maxf(worst_x, rig.joint("Hand_L").global_position.distance_to(t2))
    print("  极限档 servo −59°：肩→护木 %.3fm（臂长 %.2fm）  左手离护木 %.3f" % [span, arm, worst_x])
    _check("极限档（往楼下瞄）左手仍贴在护木附近", worst_x <= 0.06,
        "%.3f <= 0.06；差的是臂长够不着的那截，不是约束没接上" % worst_x)

    # 交回姿势表：取消 IK 之后手臂必须**走回**静态姿势的位置。
    # 这条专抓两个坑：① clear 不置 _rev → update() 静止早退，手永远冻在 IK 那一帧；
    # ② clear 不把当前朝向折算回 _current → 取消的那一帧手臂瞬移。
    # 先把枪摆回俯仰 0°（姿势表就是按 0° 解的），才谈得上"回到姿势表的位置"。
    gun.transform = HumanoidRig.weapon_hand_local()
    rig.clear_hand_targets()
    _settle(rig, 0.6)
    var back := rig.joint("Hand_L").global_position.distance_to(
        gun.to_global(HumanoidRig.FORE_LOCAL))
    print("  取消 IK、枪回俯仰 0°：左手离护木 %.3f（应贴回姿势表解出的位置）" % back)
    _check("取消 IK 后左手走回姿势表位置（不冻在 IK 那一帧）", back <= TOL,
        "%.3f <= %.2f" % [back, TOL])

    print("")
    print("=========================================")
    print("PASS %d   FAIL %d" % [_pass, _fail])
    print("=========================================")
    quit(0 if _fail == 0 else 1)


func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    return m


func _settle(rig: HumanoidRig, seconds: float) -> void:
    for i in int(seconds * 60.0):
        rig.update(1.0 / 60.0, 0.0)