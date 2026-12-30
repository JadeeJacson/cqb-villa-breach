extends SceneTree
## 两个姿势的求解器（一次性工具，结果贴回 humanoid_rig.gd 的姿势表）。
##
## ## 为什么要它
## 制作人实机说「被上铐的动作和敌人拿枪的动作很怪」。探针 probe_poses.gd 量出根因：
##   · cuffed：两手在髋**前**方 0.42m、彼此张开 0.85m（比肩宽）、还高出髋 0.35m ——
##     注释与玩法都是「双手背后」，姿势却把手解到了身前（这轮重构把 cuffs 的 z 从
##     +0.26 改成 -0.20，符号读反了）。摊着两手在身前 = 看着像要人抱，不像被铐。
##   · aim：枪端在腰上（枪口 1.15m 而眼睛 1.66m），而且**没有任何代码切到这个姿势**。
##
## 所以这里反解两组手臂角度：
##   cuffed → 两只手腕并到**身后**的腰窝（Hips 局部 +Z 那一侧）
##   aim    → 右把手送到肩窝、枪托抵肩，枪口抬到下巴线；左臂再去找**实际**的护木位置
##
## aim 只约束**位置**不约束朝向：枪刚性挂在右手上，手的朝向决定枪的朝向，
## 所以解完之后必须量「枪口相对身体正面斜了几度」——那是这组候选点能不能用的判据。
## 候选点一排都打出来，挑偏航最小、枪口高度接近眼线的那一档贴进姿势表。
##
## 用法：Godot_console.exe --headless --path . --script res://tests/solve_poses.gd
## 改枪长、改臂长、改握持点之后重跑，并把新数字贴回姿势表（probe_gunhold 会立刻报脱手）。

const L1 := 0.34      ## 上臂长
const L2 := 0.30      ## 前臂长
const DT := 1.0 / 60.0

## cuffed：两手在 Hips 局部空间的目标点（+Z = 身后）
const CUFF_TARGET_Z := 0.22
const CUFF_TARGET_X := 0.10
const CUFF_TARGET_Y := -0.02


func _initialize() -> void:
    await _cuffed()
    await _aim()
    quit(0)


# ================================================================ cuffed

func _cuffed() -> void:
    var rig := _rig()
    await process_frame
    var hips: Node3D = rig.joint("Hips")
    print("\n===== cuffed：双手并到身后腰窝 =====")
    print("  目标（Hips 局部）：x ±%.2f  y %+.2f  z +%.2f（+Z 是身后）"
        % [CUFF_TARGET_X, CUFF_TARGET_Y, CUFF_TARGET_Z])
    # 上身先按现在的 cuffed 立起来，腿无所谓（腿由 POSE_KNEEL_LEGS 管）
    rig.set_pose(POSE_TORSO_ONLY)
    _settle(rig, 1.2)
    var out := {}
    for side in ["L", "R"]:
        var s := -1.0 if side == "L" else 1.0
        var tgt := hips.to_global(Vector3(s * CUFF_TARGET_X, CUFF_TARGET_Y, CUFF_TARGET_Z))
        out[side] = _solve_arm(rig, "UpperArm_" + side, "LowerArm_" + side,
            "Hand_" + side, tgt, [-30.0, -60.0])
        print("  %s：UpperArm [%.1f, 0.0, %.1f]  LowerArm [%.1f, 0.0, %.1f]  残差 %.4fm  肘 %.1f°"
            % [side, (out[side][0] as Array)[0], (out[side][0] as Array)[2],
                (out[side][1] as Array)[0], (out[side][1] as Array)[2],
                out[side][3], out[side][2]])
    print("  → 贴进 POSE_CUFFED：")
    print("    \"UpperArm_L\": [%.1f, 0.0, %.1f], \"LowerArm_L\": [%.1f, 0.0, %.1f],"
        % [(out["L"][0] as Array)[0], (out["L"][0] as Array)[2],
            (out["L"][1] as Array)[0], (out["L"][1] as Array)[2]])
    print("    \"UpperArm_R\": [%.1f, 0.0, %.1f], \"LowerArm_R\": [%.1f, 0.0, %.1f],"
        % [(out["R"][0] as Array)[0], (out["R"][0] as Array)[2],
            (out["R"][1] as Array)[0], (out["R"][1] as Array)[2]])
    _measure(rig, hips, "cuffed")
    rig.queue_free()


## 只立上身，腿先垂着 —— 解手臂时不想让跪姿的腿参与
const POSE_TORSO_ONLY := {
    "Chest": [6.0, 0.0, 0.0], "Head": [5.0, 0.0, 0.0],
}


# ================================================================ aim

## aim：手在**保持朝向**的前提下整体上移多少（米）。
## 为什么只平移：枪刚性挂在右手上，手的朝向 = 肩+肘绕 X 的累积角。
## 上一版让求解器自由找姿势，结果是把枪抬起来要靠肘关节反折 -180°~-225°（断臂）。
## 锁住「ua.x + la.x = 常数」之后，手的朝向与 relaxed 一模一样 → 枪还是那支平着的枪，
## 只是被"沉肘 + 送肩"整体抬到下巴线，这才是人能做出来的动作。
const AIM_LIFT := [0.06, 0.10, 0.14, 0.18]


func _aim() -> void:
    print("\n===== aim：手整体上移，只锁偏航与翻滚（俯仰交给运行时伺服） =====")
    for dy in AIM_LIFT:
        var rig := _rig()
        await process_frame
        rig.set_pose_named("relaxed")
        _settle(rig, 1.2)
        var gun := _attach_gun(rig)
        await process_frame
        var tgt_r: Vector3 = rig.point_of("Hand_R") + Vector3(0.0, dy, -0.04)
        var sol_r: Array = _solve_arm(rig, "UpperArm_R", "LowerArm_R", "Hand_R", tgt_r,
            [_cur(rig, "UpperArm_R"), _cur(rig, "LowerArm_R")], gun, rig.joint("Chest"))
        await process_frame
        var fore := gun.to_global(HumanoidRig.FORE_LOCAL)
        var sol_l: Array = _solve_arm(rig, "UpperArm_L", "LowerArm_L", "Hand_L", fore,
            [_cur(rig, "UpperArm_L"), _cur(rig, "LowerArm_L")])
        await process_frame
        var muzzle := gun.get_node("Muzzle") as Node3D
        var f := -muzzle.global_transform.basis.z
        var b := -rig.joint("Chest").global_transform.basis.z
        print("  抬 %.2fm：枪口高 %.2fm（眼线 %.2fm）  偏航 %+.1f°  俯仰 %+.1f°  残差 R%.3f/L%.3f  肘 R%.0f°/L%.0f°"
            % [dy, muzzle.global_position.y, rig.point_of("Head").y + HumanoidRig.EYE_LOCAL_Y,
                rad_to_deg(atan2(f.cross(b).y, f.dot(b))), rad_to_deg(asin(clampf(f.y, -1.0, 1.0))),
                sol_r[3], sol_l[3], sol_r[2], sol_l[2]])
        print("    R: UpperArm [%.1f, 0.0, %.1f] LowerArm [%.1f, 0.0, %.1f]"
            % [(sol_r[0] as Array)[0], (sol_r[0] as Array)[2],
                (sol_r[1] as Array)[0], (sol_r[1] as Array)[2]])
        print("    L: UpperArm [%.1f, 0.0, %.1f] LowerArm [%.1f, 0.0, %.1f]"
            % [(sol_l[0] as Array)[0], (sol_l[0] as Array)[2],
                (sol_l[1] as Array)[0], (sol_l[1] as Array)[2]])
        rig.queue_free()


func _cur(rig: HumanoidRig, bone: String) -> float:
    return rad_to_deg((rig.joint(bone) as Node3D).rotation.x)


## 与 enemy.gd:_build_body 同一套挂法（同一份常量，不在这儿另写坐标）
func _attach_gun(rig: HumanoidRig) -> Node3D:
    var gun := Node3D.new()
    gun.name = "WeaponMount"
    gun.transform = HumanoidRig.weapon_hand_local()
    rig.joint("Hand_R").add_child(gun)
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(0.05, 0.08, 0.55)
    body.mesh = bm
    body.position = HumanoidRig.WEAPON_BODY_OFFSET
    gun.add_child(body)
    var muzzle := Node3D.new()
    muzzle.name = "Muzzle"
    muzzle.position = HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, 0, -0.275)
    gun.add_child(muzzle)
    return gun


# ================================================================ 通用

func _rig() -> HumanoidRig:
    var rig := HumanoidRig.new()
    root.add_child(rig)
    rig.build({
        "cloth": _mat(), "skin": _mat(), "vest": _mat(),
        "helmet": _mat(), "boots": _mat(),
    })
    return rig


func _measure(rig: HumanoidRig, hips: Node3D, tag: String) -> void:
    var fwd := -rig.global_transform.basis.z
    fwd.y = 0.0
    fwd = fwd.normalized()
    for side in ["L", "R"]:
        var rel: Vector3 = rig.point_of("Hand_" + side) - hips.global_position
        print("  %s 手 %s：沿身体前后 %+.2fm（%s）  高 %+.2fm  两手间距 %.2fm"
            % [tag, side, rel.dot(fwd), "身前" if rel.dot(fwd) > 0 else "身后", rel.y,
                rig.point_of("Hand_L").distance_to(rig.point_of("Hand_R"))])


## 坐标下降：在 (ua.x, ua.z, la.x, la.z) 四个自由度上最小化「手到目标的距离」。
## 传了 gun 就再加一项**朝向代价**：枪刚性挂在右手上，手到位而枪口斜着指天用不了。
## 权重 0.006 m/度 —— 偏 20° 折 12cm，与手要挪的 30cm 同量级，压得住又不至于只解朝向。
func _solve_arm(rig: HumanoidRig, ua_name: String, la_name: String,
        hand_name: String, target: Vector3, seed_deg: Array,
        gun: Node3D = null, chest: Node3D = null) -> Array:
    var ua: Node3D = rig.joint(ua_name)
    var la: Node3D = rig.joint(la_name)
    var hand: Node3D = rig.joint(hand_name)
    var ua0 := ua.rotation
    var la0 := la.rotation
    var best := [deg_to_rad(float(seed_deg[0])), ua0.z, deg_to_rad(float(seed_deg[1])), la0.z]

    var eval_at := func(p: Array) -> float:
        ua.rotation = Vector3(p[0], ua0.y, p[1])
        la.rotation = Vector3(p[2], la0.y, p[3])
        var d: float = hand.global_position.distance_to(target)
        if gun != null:
            var body_fwd := -chest.global_transform.basis.z
            body_fwd.y = 0.0
            body_fwd = body_fwd.normalized()
            var fwd := -gun.global_transform.basis.z
            var right := gun.global_transform.basis.x
            # 只管**偏航与翻滚**：俯仰不用管 —— 运行时 _set_gun_pitch 是个伺服，
            # 每帧量枪口的实际世界仰角去补，所以解出来的俯仰偏差会被自己吃掉。
            var fh := Vector3(fwd.x, 0.0, fwd.z)
            var yaw := 0.0
            if fh.length_squared() > 1e-6:
                yaw = rad_to_deg(acos(clampf(fh.normalized().dot(body_fwd), -1.0, 1.0)))
            var roll := rad_to_deg(asin(clampf(right.dot(Vector3.UP), -1.0, 1.0)))
            d += 0.006 * (yaw + absf(roll))
        return d

    var cur: float = eval_at.call(best)
    var step := deg_to_rad(16.0)
    while step > deg_to_rad(0.02):
        var improved := true
        while improved:
            improved = false
            for i in 4:
                for s in [1.0, -1.0]:
                    var cand: Array = best.duplicate()
                    cand[i] = float(cand[i]) + step * s
                    var d: float = eval_at.call(cand)
                    if d < cur - 1e-7:
                        cur = d
                        best = cand
                        improved = true
        step *= 0.5

    ua.rotation = Vector3(best[0], ua0.y, best[1])
    la.rotation = Vector3(best[2], la0.y, best[3])
    var d2 := ua.global_position.distance_to(hand.global_position)
    var cos_e := (L1 * L1 + L2 * L2 - d2 * d2) / (2.0 * L1 * L2)
    return [
        [rad_to_deg(best[0]), 0.0, rad_to_deg(best[1])],
        [rad_to_deg(best[2]), 0.0, rad_to_deg(best[3])],
        rad_to_deg(acos(clampf(cos_e, -1.0, 1.0))),
        hand.global_position.distance_to(target),
    ]


func _mat() -> StandardMaterial3D:
    return StandardMaterial3D.new()


func _settle(rig: HumanoidRig, seconds: float) -> void:
    for i in int(seconds * 60.0):
        rig.update(DT, 0.0)
