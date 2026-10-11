extends Node3D
## 把关节树的几个关键姿势并排渲染出来存一张 PNG，用来肉眼确认可读性：
## 「他在干什么」必须一眼看出来，这是 CQB 压迫感的全部来源。
##
## 用法：godot --path . res://tests/shot_rig.tscn   （不能用 --headless，headless 不渲染）
##
## 位置：项目窗口模式是 canvas_items + keep，改 --resolution 不一定等于实际视口，
## 所以脚本里先 get_viewport().get_visible_rect() 读真实尺寸，再按真实宽高比拉相机，
## 否则最右边的人会被切掉一半（上次就切了）。

const POSES := [
    ["relaxed", "巡逻/持枪", Color(0.16, 0.16, 0.2)],
    ["aim", "举枪瞄准", Color(0.2, 0.12, 0.12)],
    ["kneel", "双膝跪·举手", Color(0.14, 0.2, 0.16)],
    ["cuffed", "双膝跪·双手被束", Color(0.16, 0.12, 0.18)],
    ["downed", "倒地", Color(0.12, 0.12, 0.12)],
]

const SPACING := 1.35


func _ready() -> void:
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
    pm.size = Vector2(20, 8)
    ground.mesh = pm
    var gm := StandardMaterial3D.new()
    gm.albedo_color = Color(0.18, 0.18, 0.2)
    ground.material_override = gm
    add_child(ground)

    for i in POSES.size():
        var entry: Array = POSES[i]
        var x := (i - (POSES.size() - 1) * 0.5) * SPACING
        var rig := HumanoidRig.new()
        rig.position = Vector3(x, 0, 0)
        add_child(rig)
        var base: Color = entry[2]
        rig.build({
            "cloth": _mat(base),
            "skin": _mat(Color(0.6, 0.45, 0.35)),
            "vest": _mat(base.darkened(0.35)),
            "helmet": _mat(base.lightened(0.15)),
            "boots": _mat(Color(0.08, 0.08, 0.09)),
        })
        rig.set_pose_named(String(entry[0]))
        # 姿势要平滑到位才截，否则拍到的是插值中途
        for f in 200:
            rig.update(1.0 / 60.0, 0.0)
        if String(entry[0]) == "downed":
            rig.rotation.x = deg_to_rad(-90)
            rig.position.y = 0.12
        # 枪：和 enemy.gd 用同一套挂点常量（同一份坐标，不另写）
        _attach_gun(rig)
        _label(x, String(entry[1]), 2.05 + 0.42 * (i % 2))

    # 相机：角色正面是 -Z，必须放 -Z 侧才看得见「在干什么」；放 +Z 只能看见后脑勺。
    # 但正对着看的话枪是朝镜头指过来的，0.55m 的枪被压成一个点，
    # 根本看不出手有没有握住 —— 所以偏 32° 侧角让枪呈侧视。
    var cam := Camera3D.new()
    cam.fov = 60.0
    add_child(cam)          # 必须先入树再摆位，look_at 在树外会报错
    # 按**实际**视口宽高比算要退多远：fov 是垂直的，半宽 = 距离 × tan(fov/2) × 宽高比
    var vp := get_viewport().get_visible_rect().size
    var aspect := maxf(vp.x / vp.y, 0.001)
    var need := (POSES.size() * SPACING) * 0.5 + 1.3          # 横向要装下的半宽（留够边距）
    var azim := deg_to_rad(25.0)
    # 侧角会把排队的横向跨度按 1/cos 拉长，所以距离要按斜边算，不然两头会被切掉
    var dist := (need / cos(azim)) / (aspect * tan(deg_to_rad(cam.fov) * 0.5))
    var eye := Vector3(sin(azim), 0.0, -cos(azim)) * dist + Vector3(0, 0.95, 0)
    cam.look_at_from_position(eye, Vector3(0, 0.8, 0), Vector3.UP)
    cam.current = true
    print("[SHOT] 实际视口 %.0fx%.0f（宽高比 %.2f）→ 侧角 %.0f°、相机退到 %.2fm 才装得下 %d 个人"
        % [vp.x, vp.y, aspect, rad_to_deg(azim), dist, POSES.size()])

    for i in 6:
        await get_tree().process_frame

    # 自检：手必须落在枪的握持点上（不是枪在画面里就算过 —— 那个只能证明取景没问题）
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
        print("[SHOT] %-8s 右手离握把 %.3f  左手离护木 %.3f  枪口屏幕 %.0f,%.0f"
            % [rig2.pose_name(), dr, dl,
                cam.unproject_position(gun2.global_position).x,
                cam.unproject_position(gun2.global_position).y])

    await RenderingServer.frame_post_draw
    var img := get_viewport().get_texture().get_image()
    var out := "F:/Dev/Projects/game-lab/_scratch/rig_poses.png"
    img.save_png(out)
    print("[SHOT] 已保存 " + out + "（%.0fx%.0f）" % [img.get_width(), img.get_height()])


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


func _label(x: float, text: String, y := 2.15) -> void:
    var l := Label3D.new()
    l.text = text
    l.font_size = 64
    l.pixel_size = 0.0019
    l.position = Vector3(x, y, 0)
    l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    l.no_depth_test = true
    l.modulate = Color(1, 1, 1)
    l.outline_size = 14
    add_child(l)
    # Label3D 的正面朝 +Z，而相机在 -Z 侧 —— 不转的话拍出来是反字
    l.rotate_y(PI)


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