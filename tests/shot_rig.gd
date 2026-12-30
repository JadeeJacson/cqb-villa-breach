extends Node3D
## 把关节树的几个关键姿势渲染出来存 PNG，用来肉眼确认可读性：
## 「他在干什么」必须一眼看出来，这是 CQB 压迫感的全部来源。
##
## 用法：godot --path . res://tests/shot_rig.tscn   （不能用 --headless，headless 不渲染）
##
## 位置：项目窗口模式是 canvas_items + keep，改 --resolution 不一定等于实际视口，
## 所以脚本里先 get_viewport().get_visible_rect() 读真实尺寸，再按真实宽高比拉相机，
## 否则最右边的人会被切掉一半（上次就切了）。
##
## 三张图，一次跑完（同一批角色，只挪位置和换镜头，不重复建模）：
##   rig_poses.png        5 个姿势并排 —— 问「他在干什么」
##   rig_pitch_ab.png     压枪 −35°：旧写法 vs 绕握把+IK，镜头怼在上半身 —— 问「手还在枪上吗」
##   rig_pitch_sweep.png  修好的写法扫 −35°/35°/0° —— 问「枪口真朝哪儿、手跟不跟」
## 为什么要拆成三张：上一版把俯仰排塞进第二排（z=+1.35）想一张拍完，结果两排在 5m 的
## 镜头距离上糊成一片、标签互相压字，握持点的色块只剩几个像素 —— 看不出结论的图等于没图。
## 判"手有没有搭上"要的是厘米级，只能把镜头怼上去。

const POSES := [
    ["relaxed", "巡逻/持枪", Color(0.16, 0.16, 0.2)],
    ["aim", "举枪瞄准", Color(0.2, 0.12, 0.12)],
    ["kneel", "双膝跪·举手", Color(0.14, 0.2, 0.16)],
    ["cuffed", "双膝跪·双手被束", Color(0.16, 0.12, 0.18)],
    ["downed", "倒地", Color(0.12, 0.12, 0.12)],
]

const SPACING := 1.35

## 俯仰那一排：同一支枪在不同**世界俯角**下，两只手还在不在握持点上 —— 3C 唯一"看得出来"的证据。
## 平举时手不离枪说明不了任何事（旧写法在 0° 也过关），要挑就挑旧写法最疼的那一档。
## 疼在哪儿：aim 姿势本身已经把枪口抬了 24°，所以"往楼下瞄"才是 servo 转得最多的方向
## （世界 −35° ⇒ servo −59°），而"往楼上瞄 35°"只要 servo +11° —— 拿后者做对照会低估缺陷。
## 第一格故意留旧写法（绕枪原点转、且没有 IK），并排一比就知道修的是什么。
## 角度按**世界**标（枪口真朝哪），不按 servo 值：标"0°"的那张图里枪口朝天是量具在骗人。
const PITCH_ROW := [
    ["旧写法 压−35°", -35.0, false],
    ["IK 压−35°", -35.0, true],
    ["IK 抬35°", 35.0, true],
    ["IK 平举0°", 0.0, true],
]

const OUT_DIR := "F:/Dev/Projects/game-lab/_scratch/"

var _aim_tilt := 0.0        ## aim 姿势自带的枪口仰角（弧度）：世界角换算成 servo 值要扣的底数
var _pose_group: Array = []      ## 前排，每个角色存 [rig, label] 两项
var _pitch_group: Array = []     ## 俯仰排，每项 {rig, label}（站位每次取景时现摆）
var _camera: Camera3D = null
var _framed_rigs: Array = []     ## 当前这张图里的人
var _framed_labels: Array = []   ## 和它们各自的标签（取景要把字也算进框里）


func _ready() -> void:
    _stage()

    # ---------------- 前排：姿势可读性 ----------------
    for i in POSES.size():
        var entry: Array = POSES[i]
        var x := (i - (POSES.size() - 1) * 0.5) * SPACING
        var rig := _figure(String(entry[0]), entry[2], Vector3(x, 0, 0), String(entry[1]))
        if String(entry[0]) == "downed":
            rig.rotation.x = deg_to_rad(-90)
            rig.position.y = 0.12
        _attach_gun(rig)          # 枪：和 enemy.gd 用同一套挂点常量（同一份坐标，不另写）
        _pose_group.append(rig)
        if String(entry[0]) == "aim":
            # 底数在这儿取：aim 姿势 + 没加 servo 的枪，就是"servo=0 时枪口真朝哪"
            _aim_tilt = _world_pitch(rig.joint("Hand_R").get_node("WeaponMount") as Node3D)
        _pose_group.append(_label(x, String(entry[1]), 2.05 + 0.42 * (i % 2)))

    # ---------------- 俯仰排：手还在不在枪上 ----------------
    for i in PITCH_ROW.size():
        var entry2: Array = PITCH_ROW[i]
        var x2 := (i - (PITCH_ROW.size() - 1) * 0.5) * SPACING
        var rig2 := _figure("aim", Color(0.2, 0.12, 0.12), Vector3(x2, 0, 0), String(entry2[0]))
        _attach_gun(rig2)
        var gun := rig2.joint("Hand_R").get_node("WeaponMount") as Node3D
        var pitch := deg_to_rad(float(entry2[1])) - _aim_tilt
        if bool(entry2[2]):
            # 现写法：servo 每帧输出的就是这一个 transform（enemy.gd / buddy.gd 同一句）
            gun.transform = HumanoidRig.weapon_pitch_transform(pitch)
        else:
            # 旧写法原样复刻：绕**枪原点**转，而原点比握把高 8.5cm —— 转完握把就不在手里了
            var base := HumanoidRig.weapon_hand_local()
            gun.transform = Transform3D(
                base.basis * Basis.from_euler(Vector3(pitch, 0.0, 0.0)), base.origin)
        if bool(entry2[2]):
            rig2.support_hand_on(gun)         # 游戏同一句：规矩不在出图脚本里另写一份
            for f in 30:
                rig2.update(1.0 / 60.0, 0.0)      # IK 是解析解，一帧到位；多跑几帧只为落定
        rig2.visible = false
        _pitch_group.append({"rig": rig2, "label": _label(x2, String(entry2[0]), 2.05)})

    _selfcheck()

    # ---------------- 三张图 ----------------
    var cam := _cam()
    print("[SHOT] aim 姿势自带的枪口仰角 %.1f°（俯仰排的世界角已扣掉这个底数）" % rad_to_deg(_aim_tilt))

    # ① 姿势 5 连：横排沿 X，镜头在正前方偏 25°。正对着拍枪口指镜头，
    #    0.55m 的枪被压成一个点，看不出手有没有握住。
    _only([0, 1, 2, 3, 4], [])
    _fit(cam, Vector3(0, 1.0, 0), _dir_from(25.0, 2.0), 4.5)
    await _shoot("rig_poses.png", "姿势 5 连")

    # ② AB 对照：从**左前方**看（左臂是被 IK 拽的那条，必须在近侧），
    #    两人沿"与视线垂直的方向"站开 —— 沿 X 站会一前一后，透视差让一大一小，
    #    上一版就是这么拍的：两个人看着像不同身高，对照本身就不成立了。
    var ab_dir := _dir_from(-52.0, 12.0)
    var ab_right := Vector3.UP.cross(ab_dir).normalized()
    _only([], [0, 1])
    for j in [0, 1]:
        _move_pitch(j, ab_right * (-0.95 if j == 0 else 0.95))
    _fit(cam, Vector3(0, 1.15, 0), ab_dir, 2.6)
    await _shoot("rig_pitch_ab.png", "压枪 −35°：旧写法 vs 绕握把+IK")

    # ③ 俯仰扫描：修好的写法三个世界角，横排沿 X
    var trio: Array = [1, 2, 3]
    _only([], trio)
    for k in trio.size():
        _move_pitch(trio[k], Vector3((float(k) - 1.0) * SPACING, 0, 0))
    _fit(cam, Vector3(0, 1.1, 0), _dir_from(30.0, 5.0), 3.2)
    await _shoot("rig_pitch_sweep.png", "俯仰扫描 −35°/35°/0°")
    print("[SHOT] 三张图出完")


func _move_pitch(j: int, p: Vector3) -> void:
    var d: Dictionary = _pitch_group[j]
    (d["rig"] as Node3D).position = Vector3(p.x, 0, p.z)
    var lab := d["label"] as Node3D
    lab.position = Vector3(p.x, lab.position.y, p.z)


## 镜头方向：azim 从 -Z（角色正面）往 +X 偏，elev 是抬高多少
func _dir_from(azim_deg: float, elev_deg: float) -> Vector3:
    var a := deg_to_rad(azim_deg)
    var e := deg_to_rad(elev_deg)
    return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))


# ================================================================ 舞台与角色

func _stage() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color(0.07, 0.08, 0.1)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.6, 0.62, 0.7)
    e.ambient_light_energy = 0.7
    env.environment = e
    add_child(env)

    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-32, 200, 0)     # 从相机这侧打过来，别把人拍成剪影
    light.light_energy = 1.5
    add_child(light)

    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-15, -30, 0)      # 另一侧的补光，勾轮廓
    fill.light_energy = 0.55
    fill.light_color = Color(0.8, 0.85, 1.0)
    add_child(fill)

    var ground := MeshInstance3D.new()
    var pm := PlaneMesh.new()
    pm.size = Vector2(40, 24)         # 给够：边缘会从画面里退出去，只剩地平线
    ground.mesh = pm
    var gm := StandardMaterial3D.new()
    gm.albedo_color = Color(0.18, 0.18, 0.2)
    ground.material_override = gm
    add_child(ground)


## 建一个穿好衣服、姿势已平滑到位的角色（两排共用，别写两遍）。
## 名字直接用标签文字：自检靠 name 区分是谁，靠 pose_name 会打成一片。
func _figure(pose: String, base: Color, pos: Vector3, label: String) -> HumanoidRig:
    var rig := HumanoidRig.new()
    rig.name = label
    rig.position = pos
    add_child(rig)
    rig.build({
        "cloth": _mat(base),
        "skin": _mat(Color(0.6, 0.45, 0.35)),
        "vest": _mat(base.darkened(0.35)),
        "helmet": _mat(base.lightened(0.15)),
        "boots": _mat(Color(0.08, 0.08, 0.09)),
    })
    rig.set_pose_named(pose)
    # 姿势要平滑到位才截，否则拍到的是插值中途
    for f in 200:
        rig.update(1.0 / 60.0, 0.0)
    return rig


## 和 enemy.gd:_build_body 完全一致的枪：挂在**右手**上，挂点取 HumanoidRig 的常量。
## 握把/护木用亮色块标出来 —— 一眼就能看出手有没有真的搭在上面。
func _attach_gun(rig: HumanoidRig) -> void:
    var gun := Node3D.new()
    gun.name = "WeaponMount"
    gun.transform = HumanoidRig.weapon_hand_local()
    rig.joint("Hand_R").add_child(gun)
    var len := 0.55
    gun.add_child(_box(Vector3(0.05, 0.08, len), HumanoidRig.WEAPON_BODY_OFFSET,
        Color(0.15, 0.15, 0.17)))
    gun.add_child(_box(Vector3(0.04, 0.12, 0.05),
        HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, -0.08, 0.05), Color(0.1, 0.1, 0.12)))
    # 握持点标记：右手握把、左手护木
    gun.add_child(_box(Vector3(0.06, 0.05, 0.07), HumanoidRig.GRIP_LOCAL, Color(0.95, 0.45, 0.1)))
    gun.add_child(_box(Vector3(0.06, 0.05, 0.09), HumanoidRig.FORE_LOCAL, Color(0.1, 0.8, 0.95)))
    var muzzle := Node3D.new()
    muzzle.name = "Muzzle"
    muzzle.position = HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, 0, -len * 0.5)
    gun.add_child(muzzle)


## 枪口在世界里朝上多少（弧度）。从枪自身的朝向量，不读 servo 变量 ——
## 读 _gun_pitch 只能知道"我以为我转了多少"，量具必须看结果。
func _world_pitch(gun: Node3D) -> float:
    var fwd := -gun.global_transform.basis.z
    return asin(clampf(fwd.y, -1.0, 1.0))


# ================================================================ 自检（数值那半份证据）

func _selfcheck() -> void:
    for child in get_children():
        var rig2 := child as HumanoidRig
        if rig2 == null:
            continue
        var gun2 := rig2.joint("Hand_R").get_node_or_null("WeaponMount") as Node3D
        if gun2 == null:
            continue
        var dr := rig2.joint("Hand_R").global_position.distance_to(
            gun2.to_global(HumanoidRig.GRIP_LOCAL))
        var dl := rig2.joint("Hand_L").global_position.distance_to(
            gun2.to_global(HumanoidRig.FORE_LOCAL))
        var mz: Node3D = gun2.get_node_or_null("Muzzle")
        print("[SHOT] %-16s %-8s 枪口 %5.1f°  右手离握把 %.3f  左手离护木 %.3f  枪口高 %.2f"
            % [rig2.name, rig2.pose_name(), rad_to_deg(_world_pitch(gun2)), dr, dl,
                mz.global_position.y])


# ================================================================ 取景与出图

func _cam() -> Camera3D:
    if _camera == null:
        _camera = Camera3D.new()
        _camera.fov = 60.0
        add_child(_camera)        # 必须先入树再摆位，look_at 在树外会报错
    return _camera


## 自动取景：先按估计距离摆好，把"必须进画的点"投影到屏幕上，谁出画就把相机按比例推远，
## 迭代到全部落进 88% 安全框。
## 为什么不再手算三角：上一版按"横排沿 X"算 1/cos，换成侧视（人沿 Z 站开）就把标签切了，
## 而它自己的"出画 0 人"还报通过 —— 因为它只量了头。量具算错一次，图就白出一张。
func _fit(cam: Camera3D, center: Vector3, dir: Vector3, guess: float) -> void:
    var d := dir.normalized()
    _face_labels(d)
    var pts := _shot_points()
    var vp := get_viewport().get_visible_rect().size
    var dist := guess
    var need := 1.0
    for k in 10:
        need = _need_at(cam, center, d, dist, pts, vp)
        if need <= 1.001:
            break
        dist *= need
    # 再收紧：只要还全部落在框内就一直往里推。只放不收的话，镜头停在"估计距离"上，
    # 画面留一半空白，而要看的是 8cm 的偏差 —— 空一格就少一分看得清的机会。
    for k in 40:
        var nd := _need_at(cam, center, d, dist * 0.96, pts, vp)
        if nd > 1.0 or dist * 0.96 < 0.5:
            break
        dist *= 0.96
    _need_at(cam, center, d, dist, pts, vp)
    print("[SHOT] 取景：中心 (%.2f,%.2f) 侧角 %.0f° → 退 %.2fm，%d 个点全部进框（贴边 %.3f）"
        % [center.x, center.y, rad_to_deg(atan2(d.x, -d.z)), dist, pts.size(),
            _need_at(cam, center, d, dist, pts, vp)])


## 把相机摆到 center + dir*dist，返回"最贴边的点需要多大倍率才进框"：
## >1 = 有人出画（要推远），<1 = 框里还有余量（可以拉近）。
func _need_at(cam: Camera3D, center: Vector3, d: Vector3, dist: float,
        pts: Array, vp: Vector2) -> float:
    cam.look_at_from_position(center + d * dist, center, Vector3.UP)
    cam.force_update_transform()
    cam.current = true
    var need := 0.0
    for p in pts:
        var sp := cam.unproject_position(p)
        need = maxf(need, maxf(absf(sp.x - vp.x * 0.5) / (vp.x * 0.44),
            absf(sp.y - vp.y * 0.5) / (vp.y * 0.44)))
    return need


## 标签正对镜头。Label3D 的正面是局部 +Z，而 look_at 指的是 -Z —— 所以往"镜头的反方向"看。
func _face_labels(d: Vector3) -> void:
    for lab in _framed_labels:
        var l := lab as Node3D
        l.look_at_from_position(l.global_position, l.global_position - d, Vector3.UP)
        l.force_update_transform()


## 必须进画的点：头、两只手、两个握持点、枪口、标签两端。
## 只量"头在不在画面里"是上一版的漏法 —— 判据要覆盖真正要看的那部分，否则等于没判。
func _shot_points() -> Array:
    var out: Array = []
    for r in _framed_rigs:
        var rig := r as HumanoidRig
        out.append(rig.joint("Head").global_position + Vector3(0, 0.14, 0))
        out.append(rig.joint("Hand_L").global_position)
        out.append(rig.joint("Hand_R").global_position)
        var gun := rig.joint("Hand_R").get_node_or_null("WeaponMount") as Node3D
        if gun == null:
            continue
        out.append(gun.to_global(HumanoidRig.GRIP_LOCAL))
        out.append(gun.to_global(HumanoidRig.FORE_LOCAL))
        var mz: Node3D = gun.get_node_or_null("Muzzle")
        if mz != null:
            out.append(mz.global_position)
    for lab in _framed_labels:
        var l := lab as Node3D
        # 半宽按字估：CJK 一个约 0.12m、半角约 0.06m，取 0.075 兜住混排
        var hw := float(String((l as Label3D).text).length()) * 0.075
        var side := l.global_transform.basis.x * hw
        out.append(l.global_position + side + Vector3(0, 0.07, 0))
        out.append(l.global_position - side + Vector3(0, -0.07, 0))
    return out


## 谁进这一张图：其余全部藏掉（不是移走 —— 移走会忘了挪回来）
func _only(pose_idx: Array, pitch_idx: Array) -> void:
    _framed_rigs.clear()
    _framed_labels.clear()
    for i in POSES.size():
        var on := pose_idx.has(i)
        (_pose_group[i * 2] as Node3D).visible = on
        (_pose_group[i * 2 + 1] as Node3D).visible = on
        if on:
            _framed_rigs.append(_pose_group[i * 2])
            _framed_labels.append(_pose_group[i * 2 + 1])
    for j in PITCH_ROW.size():
        var d: Dictionary = _pitch_group[j]
        var on2 := pitch_idx.has(j)
        (d["rig"] as Node3D).visible = on2
        (d["label"] as Node3D).visible = on2
        if on2:
            _framed_rigs.append(d["rig"])
            _framed_labels.append(d["label"])


## 等渲染稳定再截；截前用同一批点复核一遍（取景算完到真正渲染之间还会挪标签）
func _shoot(file: String, caption: String) -> void:
    for i in 6:
        await get_tree().process_frame
    var vp := get_viewport().get_visible_rect().size
    var out := OUT_DIR + file
    var pts := _shot_points()
    var clipped := 0
    for p in pts:
        var sp := _camera.unproject_position(p)
        if sp.x < 0.0 or sp.y < 0.0 or sp.x > vp.x or sp.y > vp.y:
            clipped += 1
            print("[SHOT]   ✗ 有点在画面外（%.0f,%.0f）" % [sp.x, sp.y])
    await RenderingServer.frame_post_draw
    var img := get_viewport().get_texture().get_image()
    img.save_png(out)
    print("[SHOT] %s → %s（%.0fx%.0f，出画 %d 点 / 共 %d 点）"
        % [caption, out, img.get_width(), img.get_height(), clipped, pts.size()])


func _label(x: float, text: String, y := 2.15, z := 0.0) -> Label3D:
    var l := Label3D.new()
    l.text = text
    l.font_size = 64
    l.pixel_size = 0.0019
    l.position = Vector3(x, y, z)
    l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    l.no_depth_test = true
    l.modulate = Color(1, 1, 1)
    l.outline_size = 14
    add_child(l)
    # Label3D 的正面朝 +Z，而相机在 -Z 侧 —— 不转的话拍出来是反字
    l.rotate_y(PI)
    return l


func _box(size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
    var m := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = size
    m.mesh = b
    m.position = pos
    m.material_override = _mat(c)
    return m


func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = 0.85
    return m
