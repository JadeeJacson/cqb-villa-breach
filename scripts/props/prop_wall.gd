extends RefCounted
## 墙面成品：挂画 / 镜子 / 挂钟 / 搁板。锚点一律 hang（原点=墙面挂点，正面朝 +Z）。
##
## 画框不是"一个盒子贴一张图"：
##   背板（薄盒，压在墙上）→ 画布（FACE_Z 面片，比框内缘略陷进去 2mm，侧看有台阶阴影）
##   → 线脚框（沿矩形路径扫一个 5 点截面，四个角是 45° 斜接，不是四根木条拼的）
##   → 挂环与挂绳（背面两根钉 + 一段绷紧的钢丝，斜看得到）。
## 歪斜变体（tilt_deg）是给 CQB 的：一幅歪画是"这屋被人翻过"的读数点。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_clock_fx.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")

const FRAME_WOOD := Color(0.24, 0.15, 0.09)
const FRAME_GILT := Color(0.56, 0.43, 0.20)


## 通用画框件。opts: w/h/style/seed/bar/tilt_deg/gilt
static func _framed(opts: Dictionary, surface_mat: Material) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.86))
    var h := float(opts.get("h", 0.64))
    var bar := float(opts.get("bar", 0.052))
    var depth := float(opts.get("depth", 0.045))
    var seed := int(opts.get("seed", 7))
    var frame_mat: Material = M.surface("metal", {"color": FRAME_GILT, "seed": seed + 1}) \
        if bool(opts.get("gilt", false)) else \
        M.surface("veneer", {"tone": opts.get("tone", FRAME_WOOD), "seed": seed + 2})

    # 背板
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.014)),
        M.surface("solid", {"color": Color(0.18, 0.15, 0.12), "rough": 0.9}),
        Vector3(0, 0, depth * 0.22)))
    # 画布：比内缘略小，往前凸 1mm，侧看得到一个台阶
    var inner := Vector3(w - bar * 2.0, h - bar * 2.0, 0)
    root.add_child(G.node(G.mesh_quad(inner.x, inner.y, true), surface_mat,
        Vector3(0, 0, depth * 0.40)))
    # 线脚框：矩形路径 + 平面扫掠（axis=+Z 才能让四条边深度方向一致）
    var prof := G.moulding_profile(bar, depth, 0.45)
    var frame := G.sweep_profile(G.frame_path(w - bar, h - bar), prof, frame_mat,
        Vector3(0, 0, depth * 0.5), true, Vector3(0, 0, 1))
    root.add_child(frame)
    # 背面的挂绳：两个钉 + 一段绷紧的钢丝（顶点比钉高，所以是"挂"上去的姿态）
    var wire_mat := M.surface("solid", {"color": Color(0.35, 0.35, 0.36), "metal": 0.8, "rough": 0.4})
    var span := w * 0.32
    root.add_child(G.sweep(PackedVector3Array([Vector3(-span, h * 0.24, depth * 0.1),
        Vector3(0, h * 0.40, depth * 0.06), Vector3(span, h * 0.24, depth * 0.1)]),
        0.0016, wire_mat, Vector3.ZERO, false, 4))
    for sx in [-span, span]:
        root.add_child(G.node(G.mesh_cyl(0.004, 0.02, 6), wire_mat,
            Vector3(sx, h * 0.24, depth * 0.06), Vector3(PI * 0.5, 0, 0)))

    var tilt := float(opts.get("tilt_deg", 0.0))
    if absf(tilt) > 0.001:
        root.rotation.z = degrees_to_rad_safe(tilt)
    return root


static func paint_landscape(opts: Dictionary) -> Node3D:
    var mat := M.surface("art", {"style": "landscape", "seed": int(opts.get("seed", 141)),
        "uv": Vector3(1, 1, 1)})
    var o := opts.duplicate()
    o["depth"] = 0.045
    return _framed(o, mat)


static func paint_portrait(opts: Dictionary) -> Node3D:
    var mat := M.surface("art", {"style": "portrait", "seed": int(opts.get("seed", 151))})
    var o := opts.duplicate()
    o["w"] = float(opts.get("w", 0.60))
    o["h"] = float(opts.get("h", 0.78))
    o["bar"] = 0.058
    o["gilt"] = true
    return _framed(o, mat)


static func paint_abstract(opts: Dictionary) -> Node3D:
    var mat := M.surface("art", {"style": "abstract", "seed": int(opts.get("seed", 161))})
    var o := opts.duplicate()
    o["bar"] = 0.028
    o["depth"] = 0.032
    return _framed(o, mat)


## 挂镜：水银面（metallic=1、rough=0.02）+ 铅框 + 背板。
## 说清边界：这台 4.7 的 SSR 默认关，工程也没开反射探针，所以镜子里**看不到房间**，
## 只会给出一片偏暗的金属反光与高光条。要真反出场景得单开一项（见 PROPS.md 的待拍事项）。
static func mirror_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.70))
    var h := float(opts.get("h", 0.94))
    var seed := int(opts.get("seed", 171))
    var mirror := M.surface("solid", {"color": Color(0.62, 0.68, 0.72), "metal": 1.0, "rough": 0.025})
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.02, h - 0.02, 0.010)),
        M.surface("solid", {"color": Color(0.12, 0.13, 0.14), "rough": 0.8}), Vector3(0, 0, 0.008)))
    root.add_child(G.node(G.mesh_quad(w - 0.07, h - 0.07, true), mirror, Vector3(0, 0, 0.020)))
    var frame := G.sweep_profile(G.frame_path(w - 0.05, h - 0.05),
        G.moulding_profile(0.05, 0.045, 0.4),
        M.surface("veneer", {"tone": Color(0.22, 0.15, 0.10), "seed": seed + 1}),
        Vector3(0, 0, 0.026), true, Vector3(0, 0, 1))
    root.add_child(frame)
    # 镜面斜看得到的一道竖向高光条（比"整面均匀发亮"更像玻璃）
    root.add_child(G.node(G.mesh_quad((w - 0.07) * 0.22, h - 0.10, true),
        M.surface("emissive", {"color": Color(0.10, 0.12, 0.16), "energy": 0.35}),
        Vector3(-(w * 0.14), 0, 0.0225)))
    return root


## 挂钟：金属圈 + 纸面刻度 + 三根针（时分秒，秒针一跳一跳）
static func clock_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var r := float(opts.get("r", 0.16))
    var seed := int(opts.get("seed", 181))
    var body_mat := M.surface("veneer", {"tone": Color(0.26, 0.17, 0.11), "seed": seed + 1})
    # 钟面的圈要"朝向 +Z"，所以是这一处**需要**转 90°（环默认躺在 XZ）
    var ring := G.node(G.mesh_torus(r, 0.022, 18), body_mat, Vector3(0, 0, 0.012),
        Vector3(PI * 0.5, 0, 0))
    root.add_child(ring)
    root.add_child(G.node(G.mesh_cyl(r, 0.022, 20),
        M.surface("solid", {"color": Color(0.10, 0.09, 0.08), "rough": 0.7}),
        Vector3(0, 0, 0.0), Vector3(PI * 0.5, 0, 0)))
    var face := G.node(G.mesh_quad(r * 1.72, r * 1.72, true),
        M.surface("paper", {"color": Color(0.88, 0.86, 0.78), "seed": seed + 2}),
        Vector3(0, 0, 0.014))
    root.add_child(face)
    # 12 个刻度
    var tick_mat := M.surface("solid", {"color": Color(0.10, 0.10, 0.10), "rough": 0.6})
    for i in 12:
        var a := float(i) / 12.0 * TAU
        var long := i % 3 == 0
        var t := G.node(G.mesh_box(Vector3(0.008 if long else 0.005,
            0.024 if long else 0.014, 0.002)), tick_mat,
            Vector3(sin(a) * r * 0.80, cos(a) * r * 0.80, 0.017))
        t.rotation.z = -a
        root.add_child(t)
    # 三根针：各自一个转轴节点，fx 只转节点
    var hand_root := Node3D.new()
    hand_root.name = "Hands"
    hand_root.position = Vector3(0, 0, 0.019)
    root.add_child(hand_root)
    var hour := _hand(hand_root, r * 0.46, 0.013, 0.004, M.surface("solid",
        {"color": Color(0.08, 0.08, 0.08), "rough": 0.5}))
    var minute := _hand(hand_root, r * 0.68, 0.010, 0.004, M.surface("solid",
        {"color": Color(0.08, 0.08, 0.08), "rough": 0.5}))
    var second := _hand(hand_root, r * 0.74, 0.005, 0.003,
        M.surface("emissive", {"color": Color(0.55, 0.10, 0.06), "energy": 0.2}))
    root.add_child(G.node(G.mesh_cyl(0.010, 0.008, 10),
        M.surface("metal", {"color": FRAME_GILT, "seed": seed + 3}),
        Vector3(0, 0, 0.022), Vector3(PI * 0.5, 0, 0)))
    var fx := Fx.new()
    fx.name = "ClockFx"
    fx.hour = hour
    fx.minute = minute
    fx.second = second
    fx.tick_sweep = float(opts.get("tick_sweep", 0.10))
    root.add_child(fx)
    return root


## 一根针：pivot 在原点，针体往 +Y 伸出，重心偏后一点才像金属片
static func _hand(parent: Node3D, len: float, wid: float, thick: float, mat: Material) -> Node3D:
    var pivot := Node3D.new()
    parent.add_child(pivot)
    pivot.add_child(G.node(G.mesh_box(Vector3(wid, len, thick)), mat, Vector3(0, len * 0.42, 0)))
    pivot.add_child(G.node(G.mesh_box(Vector3(wid * 0.9, len * 0.22, thick)), mat,
        Vector3(0, -len * 0.12, 0)))
    return pivot


## 墙上搁板：板 + 两个三角托 + 上面顺手摆的书和小物
static func shelf_board(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.90))
    var d := float(opts.get("d", 0.24))
    var seed := int(opts.get("seed", 191))
    var wood_mat := M.surface("wood", {"tone": Color(0.32, 0.22, 0.14), "seed": seed + 1,
        "planks": 1, "uv": Vector3(2, 2, 2), "size": 128})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.030, d)), wood_mat, Vector3(0, 0, d * 0.5 - 0.01)))
    var bracket_mat := M.surface("metal", {"color": Color(0.28, 0.28, 0.29), "seed": seed + 2})
    for sx in [-w * 0.34, w * 0.34]:
        var br := Node3D.new()
        br.position = Vector3(sx, -0.03, d * 0.5 - 0.02)
        root.add_child(br)
        br.add_child(G.node(G.mesh_box(Vector3(0.022, 0.16, 0.014)), bracket_mat, Vector3(0, -0.07, -0.05)))
        br.add_child(G.node(G.mesh_box(Vector3(0.022, 0.014, d * 0.72)), bracket_mat, Vector3(0, -0.145, 0)))
        br.add_child(G.node(G.mesh_box(Vector3(0.020, 0.010, 0.10)), bracket_mat,
            Vector3(0, -0.10, -0.032), Vector3(0.7, 0, 0)))
    # 板上的东西：三本立着的书 + 一个小相框（顶板缝留 3mm，别让书"长"在板上）
    var top := Vector3(0, 0.015 + 0.0, d * 0.5 - 0.01)
    for i in 3:
        var bk := Clutter.book_standalone({"index": i, "seed": seed + 11,
            "ln": 0.19 + float(i % 3) * 0.02})
        bk.position = Vector3(-w * 0.30 + float(i) * 0.045, top.y + bk.get_meta("half_h", 0.1),
            top.z + 0.02)
        bk.rotation.z = 0.0 if i != 2 else 0.13
        root.add_child(bk)
    var pic := Clutter.picture_small({"seed": seed + 21, "w": 0.11, "h": 0.14})
    pic.position = Vector3(w * 0.22, top.y, top.z + 0.01)
    root.add_child(pic)
    return root


static func degrees_to_rad_safe(deg: float) -> float:
    return deg * 0.0174532925199433
