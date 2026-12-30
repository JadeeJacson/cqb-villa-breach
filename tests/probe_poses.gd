extends Node3D
## 人物动作状态审计探针（一次性工具，不进回归）。
##
## 制作人实机的两条反馈：① 眼睛长在嘴上（已改，见 HumanoidRig.EYE_LOCAL_*）；
## ② 上铐的动作与敌人持枪的动作看着怪。这个探针把**真实 Enemy / Hostage 节点**在
## 各个状态下的姿态几何量出来打印，并（窗口模式下）排成一排截图。
##
## 用法：
##   数值：Godot_console.exe --headless --path . res://tests/probe_poses.tscn
##   截图：去掉 --headless，图存到 _scratch/pose_audit.png
##
## 刻意走真实代码路径（_surrender / arrest / _update_gun_aim / _update_rig），
## 而不是自己拼一个 rig —— 要查的就是"运行时那个人到底摆成什么样"。

const SPACING := 2.2
const DT := 1.0 / 60.0
const SETTLE := 180


class FakeTarget extends Node3D:
    var is_dead := false


func _ready() -> void:
    _stage()
    await get_tree().physics_frame

    await _patrol()
    await _aiming()
    await _surrendered()
    await _cuffed()
    await _hostage()
    await _corpse()

    await _shot()
    get_tree().quit(0)


# ================================================================ 六个状态

func _patrol() -> void:
    var e: Enemy = await _spawn(0.0, Enemy.Kind.RIFLE)
    print("\n===== ① 巡逻 / 低姿持枪（relaxed） =====")
    _report(e, null)


func _aiming() -> void:
    var e: Enemy = await _spawn(1.0 * SPACING, Enemy.Kind.RIFLE)
    var t := FakeTarget.new()
    add_child(t)
    # _tgt_eye() 对非 Player 的目标一律取「脚下 + 1.55」，所以要 1.15m 的瞄准点就得把根放在 -0.40
    t.global_position = e.global_position + Vector3(0, -0.40, -6.0)
    e.target = t
    e.state = Enemy.State.COMBAT
    for i in 60:
        e.call("_update_gun_aim", DT)
        e.call("_update_rig", DT)
    print("\n===== ② 交战 / 抬枪瞄准（6m 外的目标） =====")
    _report(e, t)
    var err := _aim_error(e, t)
    print("  枪口指向误差：%.1f°（0° = 正对目标）" % err)
    var yaw := _muzzle_yaw_off(e)
    print("  枪口相对身体朝向的偏航：%.1f°（正 = 偏向他左手边）" % yaw)


func _surrendered() -> void:
    var e: Enemy = await _spawn(2.0 * SPACING, Enemy.Kind.RIFLE)
    e.call("_surrender")
    for i in SETTLE:
        e.call("_update_rig", DT)
    print("\n===== ③ 投降：双膝跪 + 双手高举（枪还握在手里） =====")
    _report(e, null)


func _cuffed() -> void:
    var e: Enemy = await _spawn(3.0 * SPACING, Enemy.Kind.RIFLE)
    e.call("_surrender")
    for i in SETTLE:
        e.call("_update_rig", DT)
    e.arrest()
    for i in SETTLE:
        e.call("_update_rig", DT)
    print("\n===== ④ 上铐（注释写的是「双手背后」） =====")
    _report(e, null)
    var rig: HumanoidRig = e.get("_rig")
    var hips := rig.point_of("Hips")
    var fwd := _fwd(e)
    for side in ["L", "R"]:
        var h := rig.point_of("Hand_" + side)
        var rel := h - hips
        var along := rel.dot(fwd)
        var up := rel.y
        print("  手 %s：离髋 %.2fm（沿身体前后 %+.2fm，%s）高 %+.2fm"
            % [side, rel.length(), along, "身前" if along > 0 else "身后", up])
    var cuffs := rig.joint("Hips").get_node_or_null("Cuffs") as Node3D
    if cuffs != null:
        var cw := cuffs.global_position
        print("  手铐盒子：髋 %+.2fm（%s）"
            % [(cw - hips).dot(fwd), "身前" if (cw - hips).dot(fwd) > 0 else "身后"])


func _hostage() -> void:
    var h := Hostage.new()
    h.name = "Hostage1"
    h.position = Vector3(4.0 * SPACING, 0, 0)
    add_child(h)
    await get_tree().physics_frame
    h.set_process(false)
    h.set_physics_process(false)
    for i in SETTLE:
        h._rig.update(DT, 0.0)
    print("\n===== ⑤ 人质：被绑（注释写的是「双手绕到背后」+ 割背后束带） =====")
    var rig: HumanoidRig = h.get("_rig")
    var hips := rig.point_of("Hips")
    var fwd := _fwd(h)
    for side in ["L", "R"]:
        var rel: Vector3 = rig.point_of("Hand_" + side) - hips
        print("  手 %s：沿身体前后 %+.2fm（%s）"
            % [side, rel.dot(fwd), "身前" if rel.dot(fwd) > 0 else "身后"])
    var strap := rig.joint("Hips").get_node_or_null("Strap") as Node3D
    if strap != null:
        var rel2: Vector3 = strap.global_position - hips
        print("  束带：沿身体前后 %+.2fm（%s）"
            % [rel2.dot(fwd), "身前" if rel2.dot(fwd) > 0 else "身后"])
    _eyes(rig)


func _corpse() -> void:
    var e: Enemy = await _spawn(5.0 * SPACING, Enemy.Kind.RIFLE)
    e.call("_die", false)
    for i in 40:
        e.call("_update_rig", DT)
    print("\n===== ⑥ 倒地（根节点还要被补间转躺） =====")
    var rig: HumanoidRig = e.get("_rig")
    print("  姿势名：%s   髋高 %.2fm   头高 %.2fm" % [rig.pose_name(),
        rig.point_of("Hips").y, rig.point_of("Head").y])


# ================================================================ 量尺

## 一个角色身上所有"看得见的错位"
func _report(e: Enemy, tgt: Node3D) -> void:
    var rig: HumanoidRig = e.get("_rig")
    if rig == null:
        print("  [FAIL] 没有关节树")
        return
    print("  姿势名：%s   髋高 %.2fm   头高 %.2fm" % [rig.pose_name(),
        rig.point_of("Hips").y, rig.point_of("Head").y])
    _eyes(rig)
    _grip(rig, e)
    _arm_read(rig)


## 眼睛落在头颅方块的哪一档（制作人报的那条）。
## 用**头关节局部**的 y 算比例，不用世界 y —— 头一俯仰，世界高度就被姿势带跑了。
func _eyes(rig: HumanoidRig) -> void:
    var head := rig.joint("Head")
    var span := HumanoidRig.head_span_local()
    var eye := head.get_node_or_null("Eye_L") as Node3D
    if eye == null:
        print("  眼睛：找不到 Eye_L 节点")
        return
    var frac := (eye.position.y - span.x) / maxf(span.y - span.x, 0.001)
    print("  眼睛：头颅方块局部 y %.2f~%.2f，眼睛 y %.3f → 落在头高 %.0f%%（0%%=下巴 100%%=头顶）"
        % [span.x, span.y, eye.position.y, frac * 100.0])


## 两只手到底有没有握在枪上
func _grip(rig: HumanoidRig, e: Enemy) -> void:
    var gun: Node3D = e.get("_gun")
    if gun == null or not gun.visible:
        print("  握枪：枪不在手上（已交出或已隐藏）")
        return
    var dr: float = rig.point_of("Hand_R").distance_to(gun.to_global(HumanoidRig.GRIP_LOCAL))
    var dl: float = rig.point_of("Hand_L").distance_to(gun.to_global(HumanoidRig.FORE_LOCAL))
    print("  握枪：右手离握把 %.3fm   左手离护木 %.3fm   枪口高 %.2fm"
        % [dr, dl, (e.get("_muzzle") as Node3D).global_position.y])


## 肘部夹角与两手间距 —— 判断"像不像端着东西"
func _arm_read(rig: HumanoidRig) -> void:
    var hl := rig.point_of("Hand_L")
    var hr := rig.point_of("Hand_R")
    print("  两手：间距 %.2fm   平均高 %.2fm（髋 %.2fm）"
        % [hl.distance_to(hr), (hl.y + hr.y) * 0.5, rig.point_of("Hips").y])


## 枪口指到哪：与目标方向的夹角
func _aim_error(e: Enemy, t: Node3D) -> float:
    var m: Node3D = e.get("_muzzle")
    var fwd := -m.global_transform.basis.z
    var want := (t.global_position - m.global_position).normalized()
    return rad_to_deg(acos(clampf(fwd.dot(want), -1.0, 1.0)))


## 枪口偏航：只取水平分量，看它相对身体正面斜了多少度
func _muzzle_yaw_off(e: Enemy) -> float:
    var m: Node3D = e.get("_muzzle")
    var f := -m.global_transform.basis.z
    f.y = 0.0
    if f.length_squared() < 1e-6:
        return 0.0
    var b := -e.global_transform.basis.z
    b.y = 0.0
    return rad_to_deg(atan2(f.cross(b).y, f.dot(b)))


func _fwd(n: Node3D) -> Vector3:
    var v := -n.global_transform.basis.z
    v.y = 0.0
    return v.normalized()


# ================================================================ 舞台

func _stage() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color(0.07, 0.08, 0.1)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.65, 0.66, 0.72)
    e.ambient_light_energy = 0.85
    env.environment = e
    add_child(env)

    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-35, 215, 0)
    key.light_energy = 1.4
    add_child(key)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-12, -25, 0)
    fill.light_energy = 0.6
    fill.light_color = Color(0.8, 0.85, 1.0)
    add_child(fill)

    var ground := MeshInstance3D.new()
    var pm := PlaneMesh.new()
    pm.size = Vector2(26, 10)
    ground.mesh = pm
    var gm := StandardMaterial3D.new()
    gm.albedo_color = Color(0.18, 0.18, 0.2)
    ground.material_override = gm
    add_child(ground)


func _spawn(x: float, k: int) -> Enemy:
    var e := Enemy.new()
    e.kind = k
    e.name = "ProbeEnemy%d" % int(x)
    e.position = Vector3(x, 0, 0)
    add_child(e)
    await get_tree().physics_frame
    e.set_process(false)
    e.set_physics_process(false)
    for i in SETTLE:
        e.call("_update_rig", DT)
    return e


func _shot() -> void:
    if DisplayServer.get_name() == "headless":
        print("\n[SHOT] headless，不截图（要图就去掉 --headless）")
        return
    var cam := Camera3D.new()
    cam.fov = 55.0
    add_child(cam)
    var n := 6.0
    var center := Vector3((n - 1) * SPACING * 0.5 - SPACING * 0.5, 0.9, 0)
    cam.look_at_from_position(center + Vector3(0.9, 1.1, -9.5), center, Vector3.UP)
    cam.current = true
    for i in 6:
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var out := "F:/Dev/Projects/game-lab/_scratch/pose_audit.png"
    get_viewport().get_texture().get_image().save_png(out)
    print("\n[SHOT] 已存 " + out)
