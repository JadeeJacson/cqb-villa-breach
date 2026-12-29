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
const ClockFinish = preload("res://scripts/props/archive_clock_finish.gd")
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


## 挂镜：保留使用现有环境照明的银镜和平面中心，四边磨斜面各自反光。
## 没有场景捕捉、额外灯光或自发光贴片；不承诺实时房间镜像。
static func mirror_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.70))
    var h := float(opts.get("h", 0.94))
    var seed := int(opts.get("seed", 171))
    var mirror := M.surface("solid", {"color": Color(0.62, 0.68, 0.72), "metal": 1.0, "rough": 0.025})
    # 原背面仍在距墙 3mm 处，前面接住镜片和木框，不留悬浮的缝隙。
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.02, h - 0.02, 0.023)),
        M.surface("solid", {"color": Color(0.12, 0.13, 0.14), "rough": 0.8}), Vector3(0, 0, 0.0145)))
    var pane := G.node(_mirror_pane(w, h), mirror)
    pane.name = "SilveredPane"
    root.add_child(pane)
    var frame := G.sweep_profile(G.frame_path(w - 0.05, h - 0.05),
        G.moulding_profile(0.05, 0.045, 0.4),
        M.surface("veneer", {"tone": Color(0.22, 0.15, 0.10), "seed": seed + 1}),
        Vector3(0, 0, 0.026), true, Vector3(0, 0, 1))
    root.add_child(frame)
    return root


static func _mirror_pane(w: float, h: float) -> ArrayMesh:
    # The original mitred wood moulding sweeps along a rectangle. Offset its
    # inner corners in the same diagonal direction for square or tall sizes.
    var track := Vector2(w - 0.05, h - 0.05)
    var inset := Vector2(track.y, track.x).normalized() * 0.05
    var aperture := track * 0.5 - inset
    var edge := aperture + inset * 0.48
    var bevel := minf(0.014, minf(aperture.x, aperture.y) * 0.12)
    var flat := aperture - Vector2.ONE * bevel
    var outer := PackedVector3Array()
    var inner := PackedVector3Array()
    for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
        outer.append(Vector3(corner.x * edge.x, corner.y * edge.y, 0.026))
        inner.append(Vector3(corner.x * flat.x, corner.y * flat.y, 0.039))
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    _mirror_face(st, inner[0], inner[1], inner[2], inner[3])
    for i in 4:
        var j := (i + 1) % 4
        _mirror_face(st, outer[i], outer[j], inner[j], inner[i])
    st.index()
    return st.commit()


static func _mirror_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
    var n := (b - a).cross(d - a).normalized()
    # Clockwise winding in Godot, hard normals on each ground facet.
    for p: Vector3 in [a, d, c, a, c, b]:
        st.set_normal(n)
        st.set_uv(Vector2(p.x, -p.y))
        st.add_vertex(p)


## 挂钟：金属圈 + 纸面刻度 + 三根针（时分秒，秒针一跳一跳）
static func clock_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var r := float(opts.get("r", 0.16))
    var seed := int(opts.get("seed", 181))
    var body_mat := M.surface("veneer", {"tone": Color(0.26, 0.17, 0.11), "seed": seed + 1})
    # 钟面的圈要"朝向 +Z"，所以是这一处**需要**转 90°（环默认躺在 XZ）
    var bezel:=G.mesh_torus(r,.022,18)
    bezel.rings=28;bezel.ring_segments=8
    var ring:=G.node(bezel,body_mat,Vector3(0,0,.012),Vector3(PI*.5,0,0))
    ring.name="ClockBezel";root.add_child(ring)
    var case_mesh:=G.mesh_cyl(r,.022,32);case_mesh.rings=0
    var case:=G.node(case_mesh,M.surface("solid",{"color":Color(.10,.09,.08),"rough":.7}),
        Vector3.ZERO,Vector3(PI*.5,0,0))
    case.name="ClockCase";root.add_child(case)
    # The paper used to be a square with corners visible outside the bezel.
    ClockFinish.build(root,Vector3(0,0,.014),r*.890625,float(opts.get("tick_sweep",.10)))
    return root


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
