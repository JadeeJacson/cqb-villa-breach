extends SceneTree
## 枪握持角度求解器（工具脚本，不参与回归断言）。
##
## ## 为什么要它
## 枪挂在 Chest 上（enemy.gd:_build_body），手是 POSE_* 里写死的欧拉角，
## 两者之间**没有任何约束**。probe_gunhold.gd 量出来：relaxed 右手离握把 27cm、
## 左手离护木 34cm，aim 更远 —— 画面上就是「两手空空插在枪前面」。
##
## 这个脚本用坐标下降反解 (UpperArm.x, UpperArm.z, LowerArm.x)，
## 让手关节**精确落在**枪的握持点上，然后把算出来的度数填回 humanoid_rig.gd 的
## POSE_RELAXED / POSE_AIM。probe_gunhold.gd 负责把结果钉住，防止以后再悄悄脱手。
##
## 用法：Godot_console.exe --headless --path . --script res://tests/solve_gunhold.gd
##
## 改枪的挂点（HumanoidRig.WEAPON_MOUNT 变了、枪身长度变了）就重跑一次，把新数字贴回姿势表。
## 挂点和握持点全部从 HumanoidRig 取，不在这里另写一份 —— 否则求解器和实际游戏用两套坐标，
## 算出来的角度照样对不上（这正是这次脱手的根因）。

const L1 := 0.34      ## 上臂长
const L2 := 0.30      ## 前臂长


func _initialize() -> void:
    _solve_for(HumanoidRig.WEAPON_MOUNT)
    quit(0)


func _solve_for(mount: Vector3) -> void:
    var rig := HumanoidRig.new()
    root.add_child(rig)
    rig.build({
        "cloth": _mat(), "skin": _mat(), "vest": _mat(),
        "helmet": _mat(), "boots": _mat(),
    })
    var gun := Node3D.new()
    gun.position = mount
    rig.joint("Chest").add_child(gun)
    await process_frame

    print("\n===== 挂点 %s =====" % str(mount))
    for pose in ["relaxed", "aim"]:
        rig.set_pose_named(pose)
        for i in 90:
            rig.update(1.0 / 60.0, 0.0)
        var out := {}
        for side in ["R", "L"]:
            var tgt := gun.to_global(HumanoidRig.GRIP_LOCAL if side == "R" else HumanoidRig.FORE_LOCAL)
            var hand := String("Hand_%s" % side)
            var ua := String("UpperArm_%s" % side)
            var la := String("LowerArm_%s" % side)
            var sol: Array = _solve_arm(rig, ua, la, hand, tgt)
            out[side] = sol
            var ua_deg: Array = sol[0]
            var la_deg: Array = sol[1]
            print("  %s / %s" % [pose, side])
            print("    %s = [%.1f, 0.0, %.1f]   %s = [%.1f, 0.0, 0.0]"
                % [ua, ua_deg[0], ua_deg[2], la, la_deg[0]])
            print("    肘部夹角 %.1f°   手→目标残差 %.4f m" % [sol[2], sol[3]])
        print("  → 贴进姿势表：")
        print("    \"UpperArm_L\": [%.1f, 0.0, %.1f], \"LowerArm_L\": [%.1f, 0.0, 0.0],"
            % [(out["L"][0] as Array)[0], (out["L"][0] as Array)[2], (out["L"][1] as Array)[0]])
        print("    \"UpperArm_R\": [%.1f, 0.0, %.1f], \"LowerArm_R\": [%.1f, 0.0, 0.0],"
            % [(out["R"][0] as Array)[0], (out["R"][0] as Array)[2], (out["R"][1] as Array)[0]])
    rig.queue_free()


## 坐标下降：在 (ua.x, ua.z, la.x) 三个自由度上最小化「手到目标的距离」
func _solve_arm(rig: HumanoidRig, ua_name: String, la_name: String,
        hand_name: String, target: Vector3) -> Array:
    var ua: Node3D = rig.joint(ua_name)
    var la: Node3D = rig.joint(la_name)
    var hand: Node3D = rig.joint(hand_name)
    var ua0 := ua.rotation
    var la0 := la.rotation
    var best := [ua0.x, ua0.z, la0.x]

    var eval_at := func(p: Array) -> float:
        ua.rotation = Vector3(p[0], ua0.y, p[1])
        la.rotation = Vector3(p[2], la0.y, la0.z)
        return hand.global_position.distance_to(target)

    var cur: float = eval_at.call(best)
    var step := deg_to_rad(14.0)
    while step > deg_to_rad(0.02):
        var improved := true
        while improved:
            improved = false
            for i in 3:
                for s in [1.0, -1.0]:
                    var cand: Array = best.duplicate()
                    cand[i] = float(cand[i]) + step * s
                    var d: float = eval_at.call(cand)
                    if d < cur - 1e-6:
                        cur = d
                        best = cand
                        improved = true
        step *= 0.5

    ua.rotation = Vector3(best[0], ua0.y, best[1])
    la.rotation = Vector3(best[2], la0.y, la0.z)
    # 肘部夹角由肩→手的实际距离 d 用余弦定理反推（180° = 完全伸直）
    var d := ua.global_position.distance_to(hand.global_position)
    var cos_e := (L1 * L1 + L2 * L2 - d * d) / (2.0 * L1 * L2)
    var out := [
        [rad_to_deg(best[0]), 0.0, rad_to_deg(best[1])],
        [rad_to_deg(best[2]), 0.0, 0.0],
        rad_to_deg(acos(clampf(cos_e, -1.0, 1.0))),
        cur,
    ]
    return out


func _mat() -> StandardMaterial3D:
    return StandardMaterial3D.new()