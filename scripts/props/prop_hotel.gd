extends RefCounted
## 旅馆成品：前台、钥匙柜、行李车、送餐托盘、洗手台、马桶、浴缸、毛巾杆、门牌、
## 迷你吧、行李箱、地垫、制冰机。
##
## 旅馆这类场所的"精细"重点在**湿区与织物**：瓷砖/釉面的高光、瓷器的厚边、
## 毛巾的绒面垂感、玻璃门的雾气。这些用盒子内缩不出来，所以：
## - 瓷器一律 lathe（有唇口、有壁厚），不是一个圆柱；
## - 毛巾/浴帘用 curved_quad / curtain_mesh（会自己垂、会兜光）；
## - 镜子与瓷砖走 props_mat 的 tile/ceramic，号牌走点阵 plate（房间号能被逐像素断言）。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")

const PORCELAIN := Color(0.90, 0.91, 0.90)
const BRASS := Color(0.60, 0.47, 0.24)
const WOOD_HOTEL := Color(0.30, 0.20, 0.14)
const TOWEL := Color(0.84, 0.83, 0.79)


# ============================================================
#  大堂
# ============================================================

## 前台：弧面柜身 + 台面 + 背柜 + 号牌 + 一盏台灯位（灯由关卡另摆，这里只留位置）
static func reception_desk(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 3.20))
    var seed := int(opts.get("seed", 1001))
    var wood := M.surface("veneer", {"tone": WOOD_HOTEL, "seed": seed + 1})
    var stone := M.surface("marble", {"color": Color(0.78, 0.76, 0.72),
        "vein": Color(0.44, 0.44, 0.46), "seed": seed + 2, "uv": Vector3(3, 2, 1)})
    # 弧面前柜：站在台前是"绕着它"的，不是撞在一堵平墙上
    var arc := G.arc_panel(w, 1.02, 0.06, float(opts.get("arc_deg", 34.0)), 9, wood,
        Vector3(0, 0.51, 0.10))
    root.add_child(arc)
    root.add_child(G.node(G.mesh_box(Vector3(w * 0.92, 0.05, 0.86)), wood,
        Vector3(0, 0.50, -0.16)))
    # 台面：压在前柜上沿，往外探 6cm（写东西的手肘有地方放）
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.055, 0.96)), stone, Vector3(0, 1.05, 0.02)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.02, 0.022, 0.92)), stone,
        Vector3(0, 1.015, 0.02)))
    # 背柜：一层层搁板 + 钥匙位 + 一台显示器
    var back := Node3D.new()
    back.position = Vector3(0, 0, -0.92)
    root.add_child(back)
    back.add_child(G.node(G.mesh_box(Vector3(w * 0.86, 1.92, 0.36)), wood,
        Vector3(0, 0.96, 0)))
    for i in 3:
        back.add_child(G.node(G.mesh_box(Vector3(w * 0.80, 0.024, 0.30)),
            M.surface("veneer", {"tone": Color(0.22, 0.15, 0.11), "seed": seed + 3}),
            Vector3(0, 0.56 + float(i) * 0.52, 0.19)))
    var mon := G.node(G.mesh_quad(0.42, 0.28, true),
        M.surface("screen", {"channel": "slate", "phase": 0, "size": 128, "energy": 0.9}),
        Vector3(-w * 0.22, 1.12, 0.03))
    mon.rotation.x = -0.12
    back.add_child(mon)
    # 台号牌：写着 "前台 / 312" 这类可读字
    root.add_child(G.node(G.mesh_box(Vector3(0.46, 0.16, 0.03)),
        M.surface("plate", {"text": String(opts.get("text", "DESK")),
            "color": Color(0.16, 0.12, 0.10), "accent": Color(0.90, 0.82, 0.56),
            "size": 128}),
        Vector3(w * 0.30, 1.19, 0.44)))
    return root


## 钥匙柜：一整面小抽屉阵 + 每格一块黄铜号牌（实例化抽屉 + 分批号牌）
static func key_cabinet(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var cols := int(opts.get("cols", 6))
    var rows := int(opts.get("rows", 5))
    var seed := int(opts.get("seed", 1021))
    var wood := M.surface("veneer", {"tone": WOOD_HOTEL, "seed": seed + 1})
    var cw := 0.16
    var ch := 0.16
    var w := float(cols) * cw + 0.10
    var h := float(rows) * ch + 0.16
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.16)), wood, Vector3(0, h * 0.5, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.05, 0.05, 0.22)), wood,
        Vector3(0, h + 0.02, 0.02)))
    var drawers: Array = []
    var handles: Array = []
    for j in rows:
        for i in cols:
            var x := -w * 0.5 + 0.05 + (float(i) + 0.5) * cw
            var y := 0.10 + (float(j) + 0.5) * ch
            drawers.append(Transform3D(Basis.IDENTITY, Vector3(x, y, 0.085)))
            handles.append(Transform3D(Basis(Vector3.UP, 0.0), Vector3(x, y - 0.03, 0.125)))
    root.add_child(G.multi(G.mesh_box(Vector3(cw - 0.022, ch - 0.022, 0.024)),
        M.surface("veneer", {"tone": Color(0.38, 0.26, 0.17), "seed": seed + 2}), drawers))
    root.add_child(G.multi(G.mesh_box(Vector3(0.036, 0.014, 0.014)),
        M.surface("metal", {"color": BRASS, "seed": seed + 3}), handles))
    # 号牌：一格一张，字是 "01".."30"。用少量材质分批（每格一个材质会把缓存打爆）
    var plates: Array = []
    for j in rows:
        for i in cols:
            var n := j * cols + i + 1
            plates.append({"i": [i, j], "n": n})
    for rec in plates:
        var idx: Array = rec["i"]
        var x := -w * 0.5 + 0.05 + (float(idx[0]) + 0.5) * cw
        var y := 0.10 + (float(idx[1]) + 0.5) * ch
        root.add_child(G.node(G.mesh_quad(0.055, 0.034, true),
            M.surface("plate", {"text": "%02d" % int(rec["n"]),
                "color": Color(0.62, 0.50, 0.24), "accent": Color(0.16, 0.13, 0.08),
                "size": 64, "frame": false}),
            Vector3(x, y + 0.035, 0.101)))
    drawer_count = drawers.size()
    return root


static var drawer_count := 0


## 行李车：底座 + 四柱 + 顶圈 + 四轮 + 两条捆带
static func luggage_cart(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1041))
    var brass := M.surface("metal", {"color": BRASS, "seed": seed + 1})
    var carpet := M.surface("solid", {"color": Color(0.20, 0.18, 0.16), "rough": 0.9})
    root.add_child(G.node(G.mesh_box(Vector3(0.66, 0.05, 0.52)), carpet, Vector3(0, 0.20, 0)))
    var hoop := preload("res://scripts/props/cart_brass_hoop.gd").mesh()
    for z in [-0.21, 0.21]:
        var rail := G.node(hoop, brass, Vector3(0, 0, z))
        rail.name = "RearBrassHoop" if z < 0 else "FrontBrassHoop"
        root.add_child(rail)
    var crossbar := G.mesh_cyl(0.013, 0.42, 8)
    crossbar.rings = 0
    # The ends terminate inside the brass hoops; neither cap is exposed.
    crossbar.cap_top = false
    crossbar.cap_bottom = false
    root.add_child(G.node(crossbar, brass, Vector3(0, 1.30, 0), Vector3(PI * 0.5, 0, 0)))
    var tread := G.mesh_cyl(0.055, 0.026, 12)
    tread.rings = 0
    var rubber := M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.7})
    var fork := G.mesh_box(Vector3(0.013, 0.122, 0.030))
    for x in [-0.28, 0.28]:
        for z in [-0.21, 0.21]:
            var wheel := G.node(tread, rubber, Vector3(x, 0.055, z), Vector3(0, 0, PI * 0.5))
            wheel.name = "Caster"
            root.add_child(wheel,true)
            for side in [-1.0,1.0]:
                root.add_child(G.node(fork, brass, Vector3(x + side * 0.019, 0.116, z)))
    # 捆带：两条从台面绕过去的深色带子
    for sz in [-0.16, 0.16]:
        root.add_child(G.node(G.mesh_box(Vector3(0.70, 0.03, 0.05)),
            M.surface("fabric", {"color": Color(0.24, 0.20, 0.16), "seed": seed + 2,
                "thread": 26, "size": 128}), Vector3(0, 0.235, sz)))
    # 车上已经有一只箱子（空行李车在大堂里是"没人用"，摆一只才像刚有人 check-in）
    var bag := suitcase({"seed": seed + 9, "h": 0.62})
    bag.position = Vector3(0, 0.225, 0)
    root.add_child(bag)
    return root


## 制冰机／自动售货壁柜：机身 + 取冰口翻门 + 一颗指示灯
static func ice_machine(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1061))
    var shell := M.surface("metal", {"color": Color(0.62, 0.63, 0.66), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(0.74, 1.42, 0.60)), shell, Vector3(0, 0.71, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.62, 0.34, 0.03)),
        M.surface("solid", {"color": Color(0.10, 0.11, 0.12), "rough": 0.8}),
        Vector3(0, 1.10, 0.31)))
    # 取冰口：一个内凹的方洞 + 一块半开的挡门
    root.add_child(G.node(G.mesh_box(Vector3(0.26, 0.22, 0.02)),
        M.surface("solid", {"color": Color(0.06, 0.07, 0.08), "rough": 0.9}),
        Vector3(0, 0.62, 0.30)))
    var flap := G.node(G.mesh_box(Vector3(0.28, 0.24, 0.02)),
        M.surface("solid", {"color": Color(0.80, 0.80, 0.82), "rough": 0.5}),
        Vector3(0, 0.52, 0.34))
    flap.rotation.x = 0.7
    root.add_child(flap)
    root.add_child(G.node(G.mesh_box(Vector3(0.50, 0.14, 0.02)),
        M.surface("plate", {"text": "ICE", "color": Color(0.10, 0.20, 0.42),
            "accent": Color(0.92, 0.94, 0.96), "size": 128}), Vector3(0, 1.32, 0.31)))
    root.add_child(G.node(G.mesh_sphere(0.010, 8),
        M.surface("emissive", {"color": Color(0.20, 0.86, 0.34), "energy": 2.6}),
        Vector3(0.26, 0.90, 0.315)))
    return root


# ============================================================
#  湿区（旅馆最难做像的地方）
# ============================================================

## 洗手台：瓷盆（lathe，有壁厚与唇口）+ 台面 + 柜体 + 龙头 + 毛巾
static func bathroom_sink(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.92))
    var seed := int(opts.get("seed", 1081))
    var cer := M.surface("ceramic", {"color": PORCELAIN, "seed": seed + 1})
    var tilem := M.surface("tile", {"color": Color(0.80, 0.82, 0.82),
        "grout": Color(0.56, 0.56, 0.54), "seed": seed + 2, "grid": 6,
        "uv": Vector3(2, 2, 1), "size": 128})
    var chrome := M.surface("metal", {"color": Color(0.72, 0.73, 0.76), "seed": seed + 3})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.72, 0.48)), tilem, Vector3(0, 0.36, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.04, 0.0475, 0.52)),
        M.surface("marble", {"seed": seed + 4, "uv": Vector3(2, 2, 1)}), Vector3(0, 0.74375, 0)))
    # 柜门两扇 + 缝
    for sx in [-1.0, 1.0]:
        root.add_child(G.door_panel(w * 0.44, 0.56, 0.016, tilem, chrome,
            Vector3(sx * w * 0.23, 0.36, 0.245)))
    # 盆：外壁 lathe + 内腔 lathe（一实一空才有"凹下去"的盆，而不是一个白饼）
    var outer := PackedVector2Array()
    outer.append(Vector2(0.0, 0.0))
    outer.append(Vector2(0.13, 0.0))
    outer.append(Vector2(0.16, 0.04))
    outer.append(Vector2(0.18, 0.11))
    outer.append(Vector2(0.185, 0.135))
    outer.append(Vector2(0.170, 0.135))
    outer.append(Vector2(0.150, 0.10))
    outer.append(Vector2(0.0, 0.055))
    # Keep the silhouette; clockwise front faces, no duplicate seam or axis quads.
    outer.insert(outer.size() - 1, Vector2(0.022, 0.055))
    var arc := PackedFloat32Array([0.0])
    for i in range(1, outer.size()):
        arc.append(arc[-1] + outer[i].distance_to(outer[i-1]))
    var deck_y := 0.7675
    var bowl := G.lathe(outer, 18, cer, Vector3(0, deck_y, 0), 1.0, true, true, arc)
    bowl.name = "VesselBowl"
    root.add_child(bowl)
    var plug := G.node(G.mesh_cyl(0.017, 0.002, 12), chrome, Vector3(0, deck_y + 0.055, 0))
    plug.name = "DrainStopper"
    root.add_child(plug)
    # Stand on the rear deck, not inside the basin. The outlet clears the rim.
    var stem := G.node(G.mesh_cyl(0.015, 0.177, 8), chrome, Vector3(0, deck_y + 0.0885, -0.219))
    stem.name = "MixerStem"
    root.add_child(stem)
    var spout := G.node(G.mesh_box(Vector3(0.027, 0.018, 0.121)), chrome,
        Vector3(0, deck_y + 0.169, -0.161))
    spout.name = "MixerSpout"
    root.add_child(spout)
    for sx in [-0.066, 0.066]:
        root.add_child(G.node(G.mesh_cyl(0.016, 0.033, 8), chrome,
            Vector3(sx, deck_y + 0.0165, -0.219)))
    # A folded guest towel around a short side rail, not embedded in the cabinet.
    var rail_x := w * 0.5 + 0.025
    for z in [-0.115, 0.115]:
        root.add_child(G.node(G.mesh_box(Vector3(0.027, 0.014, 0.014)), chrome,
            Vector3(w * 0.5 + 0.013, 0.668, z)))
    var bar := G.node(G.mesh_box(Vector3(0.010, 0.012, 0.244)), chrome,
        Vector3(rail_x, 0.668, 0))
    bar.name = "GuestRail"
    root.add_child(bar)
    var cloth := G.node(_guest_towel_mesh(), M.surface("fabric",
        {"color": TOWEL, "seed": seed + 5, "thread": 20, "size": 128}), Vector3(rail_x, 0.668, 0))
    cloth.name = "GuestTowel"
    root.add_child(cloth)
    return root


# Five longitudinal strips: inner hem, crown on the rail, longer outer hem.
static func _guest_towel_mesh() -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var line := PackedVector2Array([Vector2(-0.009,-0.155), Vector2(-0.007,0.003),
        Vector2(-0.004,0.007), Vector2(0.004,0.007), Vector2(0.007,0.003), Vector2(0.010,-0.245)])
    var distance := 0.0
    for row in range(line.size()-1):
        var next := distance + line[row].distance_to(line[row+1])
        for col in 8:
            var corners := PackedVector3Array()
            var uvs := PackedVector2Array()
            for ij: Vector2i in [Vector2i(col,row),Vector2i(col+1,row),Vector2i(col+1,row+1),Vector2i(col,row+1)]:
                var u := ij.x / 8.0
                var xy := line[ij.y]
                var fold := clampf(-xy.y / 0.12, 0.0, 1.0) * sin(u * TAU * 2.0)
                corners.append(Vector3(xy.x + fold * 0.003, xy.y + fold * 0.002, (u-0.5)*0.19))
                uvs.append(Vector2(u,(distance if ij.y == row else next)/0.19))
            for k in [0,2,1,0,3,2]:
                st.set_uv(uvs[k])
                st.add_vertex(corners[k])
        distance = next
    st.generate_normals()
    st.generate_tangents()
    st.index()
    return st.commit()


## 马桶：水箱 + 座体（lathe 出 bowl 的鼓肚）+ 圈 + 盖 + 冲水按钮
static func toilet_ceramic(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1101))
    var cer := M.surface("ceramic", {"color": PORCELAIN, "seed": seed + 1})
    var chrome := M.surface("metal", {"color": Color(0.70, 0.71, 0.73), "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(0.42, 0.40, 0.18)), cer,
        Vector3(0, 0.56, -0.24)))
    # 座体：一个上宽下窄的鼓肚，用 lathe 才不像水管
    var body := PackedVector2Array()
    body.append(Vector2(0.0, 0.0))
    body.append(Vector2(0.14, 0.0))
    body.append(Vector2(0.17, 0.06))
    body.append(Vector2(0.19, 0.20))
    body.append(Vector2(0.20, 0.30))
    body.append(Vector2(0.20, 0.36))
    body.append(Vector2(0.17, 0.34))
    body.append(Vector2(0.13, 0.10))
    body.append(Vector2(0.0, 0.06))
    root.add_child(G.lathe(body, 18, cer, Vector3(0, 0.06, 0.02)))
    # 座圈：一个椭圆的环（两个 torus 压扁叠出厚度）
    for dy in [0.0, 0.022]:
        var ring := G.node(G.mesh_torus(0.175, 0.030, 14), cer,
            Vector3(0, 0.44 + dy, 0.03))
        # 椭圆座圈：环本来就躺在 XZ 面，要拉长的是 Z，不是 Y
        ring.scale = Vector3(1.0, 1.0, 1.28)
        root.add_child(ring)
    # 盖板：掀起来 62°（盖着的马桶像没人在用，掀着的像刚有人）
    var lid := G.node(G.mesh_box(Vector3(0.36, 0.022, 0.42)), cer, Vector3(0, 0.47, 0.05))
    lid.rotation.x = -1.08
    lid.position = Vector3(0, 0.60, -0.16)
    root.add_child(lid)
    root.add_child(G.node(G.mesh_cyl(0.022, 0.012, 10), chrome, Vector3(0, 0.77, -0.16)))
    # 底座一圈阴影：瓷器和地砖交界没有这一圈就"浮"着
    root.add_child(G.node(G.mesh_cyl(0.15, 0.012, 14),
        M.surface("solid", {"color": Color(0.24, 0.24, 0.25), "rough": 0.9}),
        Vector3(0, 0.012, 0.02)))
    return root


## 浴缸：外壳 + 内腔（四壁 + 底）+ 缸沿 + 龙头 + 一条搭着的浴巾
static func bathtub(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.60))
    var d := 0.78
    var h := 0.56
    var seed := int(opts.get("seed", 1121))
    var cer := M.surface("ceramic", {"color": PORCELAIN, "seed": seed + 1})
    const Shell := preload("res://scripts/props/tub_shell.gd")
    var shell := G.node(Shell.mesh(w,d,h), cer, Vector3.ZERO)
    shell.name = "EnamelShell"
    root.add_child(shell)
    var chrome := M.surface("metal", {"color": Color(0.72, 0.73, 0.76), "seed": seed + 2})
    var x := w * 0.28
    var z := -d * 0.5 + 0.040
    # The mixer stands on the flat rear lip instead of hovering above the bath.
    root.add_child(G.node(Shell.fixture_tube(0.020, 0.23), chrome, Vector3(x,h+.112,z)))
    var spout := G.node(Shell.fixture_tube(0.015, 0.145), chrome, Vector3(x,h+.21,z+.065))
    spout.rotation.x = PI * 0.5 + 0.19
    root.add_child(spout)
    root.add_child(G.sweep(PackedVector3Array([
        Vector3(x+.012,h+.13,z),Vector3(x+.045,h+.025,z+.091),
        Vector3(x+.036,h-.04,z+.13),Vector3(x+.005,h+.19,z+.125)]),
        0.007, chrome, Vector3.ZERO, false, 5))
    var drain := G.node(Shell.drain_face(),chrome,Vector3(x,.1053,0))
    drain.name = "BathDrain"
    root.add_child(drain)
    var cloth := G.node(Shell.towel(w),
        M.surface("fabric", {"color": TOWEL, "seed": seed + 3, "thread": 20, "size": 128}), Vector3.ZERO)
    cloth.name = "BathLinen"
    root.add_child(cloth)
    return root


## 毛巾杆 + 两条挂巾
static func towel_rail(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.62))
    var seed := int(opts.get("seed", 1141))
    var chrome := M.surface("metal", {"color": Color(0.70, 0.71, 0.74), "seed": seed + 1})
    for sx in [-w * 0.5, w * 0.5]:
        root.add_child(G.node(G.mesh_box(Vector3(0.03, 0.03, 0.09)), chrome,
            Vector3(sx, 1.12, -0.045)))
    root.add_child(G.node(G.mesh_cyl(0.012, w, 8), chrome,
        Vector3(0, 1.12, 0.0), Vector3(0, 0, PI * 0.5)))
    var tow := M.surface("fabric", {"color": TOWEL, "seed": seed + 2, "thread": 18,
        "size": 128})
    root.add_child(G.node(G.curtain_mesh(0.30, 0.52, 4, 0.035, 8), tow,
        Vector3(-w * 0.22, 0.86, 0.02)))
    root.add_child(G.node(G.curtain_mesh(0.26, 0.36, 3, 0.030, 8),
        M.surface("fabric", {"color": Color(0.62, 0.70, 0.68), "seed": seed + 3,
            "thread": 18, "size": 128}),
        Vector3(w * 0.24, 0.94, 0.02)))
    return root


## 客房门牌：一块底板 + 点阵房号 + 一颗门铃 + 上方一小盏灯（真挂灯）
static func room_sign(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var num := int(opts.get("number", 312))
    var seed := int(opts.get("seed", 1161))
    root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.16, 0.018)),
        M.surface("veneer", {"tone": WOOD_HOTEL, "seed": seed + 1}), Vector3(0, 0, 0)))
    root.add_child(G.node(G.mesh_quad(0.26, 0.12, true),
        M.surface("plate", {"text": "%03d" % num, "color": Color(0.14, 0.22, 0.42),
            "accent": Color(0.92, 0.88, 0.72), "size": 128}), Vector3(0, 0.0, 0.011)))
    root.add_child(G.node(G.mesh_cyl(0.014, 0.012, 10),
        M.surface("metal", {"color": BRASS, "seed": seed + 2}),
        Vector3(0.19, -0.02, 0.012), Vector3(PI * 0.5, 0, 0)))
    # 门灯：往下方墙打一盏小光（走廊里"哪间有人"就靠它）
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(1.0, 0.78, 0.52)
    light.light_energy = 0.22
    light.omni_range = 1.6
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 0.14, 0.06)
    root.add_child(G.node(G.mesh_box(Vector3(0.10, 0.026, 0.05)),
        M.surface("emissive", {"color": Color(1.0, 0.80, 0.55), "energy": 2.2}),
        Vector3(0, 0.12, 0.02)))
    return root


# ============================================================
#  房内小件
# ============================================================

## 送餐托盘 + 圆顶餐盖 + 杯 + 餐巾
static func room_service_tray(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1181))
    var wood := M.surface("veneer", {"tone": Color(0.36, 0.24, 0.15), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(0.46, 0.020, 0.34)), wood, Vector3(0, 0.012, 0)))
    for sx in [-0.21, 0.21]:
        root.add_child(G.node(G.mesh_box(Vector3(0.024, 0.05, 0.34)), wood,
            Vector3(sx, 0.038, 0)))
    for sz in [-0.15, 0.15]:
        root.add_child(G.node(G.mesh_box(Vector3(0.46, 0.05, 0.024)), wood,
            Vector3(0, 0.038, sz)))
    # 圆顶餐盖：一个半球 + 一圈底边 + 顶上一个小钮
    var steel := M.surface("metal", {"color": Color(0.66, 0.67, 0.70), "seed": seed + 2})
    # 餐盖用 lathe 车出来，不用 SphereMesh.is_hemisphere：
    # 那个开关在这台 4.7 上量到的 aabb 仍是整球高（0.21），半球没生效，
    # 于是盖子有一半埋进托盘、整件 bbox 沉到台面下 5.4cm（回归的锚点断言把它抓了出来）。
    var cloche := PackedVector2Array()
    cloche.append(Vector2(0.105, 0.0))
    cloche.append(Vector2(0.104, 0.026))
    cloche.append(Vector2(0.096, 0.050))
    cloche.append(Vector2(0.078, 0.070))
    cloche.append(Vector2(0.050, 0.082))
    cloche.append(Vector2(0.016, 0.087))
    cloche.append(Vector2(0.0, 0.088))
    root.add_child(G.lathe(cloche, 16, steel, Vector3(-0.08, 0.024, 0)))
    root.add_child(G.node(G.mesh_torus(0.106, 0.008, 14), steel,
        Vector3(-0.08, 0.032, 0)))
    root.add_child(G.node(G.mesh_sphere(0.014, 8), steel, Vector3(-0.08, 0.116, 0)))
    var cup := Clutter.mug_ceramic({"seed": seed + 5})
    cup.position = Vector3(0.12, 0.022, 0.05)
    root.add_child(cup)
    # 餐巾：一小块兜起来的布
    root.add_child(G.node(G.curved_quad(0.12, 0.12, 0.05, 0.05, 5),
        M.surface("fabric", {"color": Color(0.88, 0.87, 0.84), "seed": seed + 6,
            "thread": 34, "size": 128}),
        Vector3(0.14, 0.024, -0.09), Vector3(PI * 0.5, 0, 0)))
    return root


## 迷你吧柜：柜体 + 一扇玻璃门 + 里面两层瓶子 + 顶上一颗小灯
static func mini_bar(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.72))
    var h := float(opts.get("h", 0.98))
    var seed := int(opts.get("seed", 1201))
    var wood := M.surface("veneer", {"tone": WOOD_HOTEL, "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.44)), wood, Vector3(0, h * 0.5, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, h - 0.10, 0.02)),
        M.surface("solid", {"color": Color(0.10, 0.09, 0.09), "rough": 0.85}),
        Vector3(0, h * 0.5, 0.10)))
    for i in 2:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.08, 0.02, 0.34)), wood,
            Vector3(0, 0.34 + float(i) * 0.30, 0.02)))
    # 里面的瓶子：一排深色玻璃瓶（实例化）
    var bs: Array = []
    for i in 5:
        bs.append(Transform3D(Basis.IDENTITY,
            Vector3(-w * 0.5 + 0.12 + float(i) * 0.11, 0.35 + 0.11, 0.02)))
    for i in 4:
        bs.append(Transform3D(Basis.IDENTITY,
            Vector3(-w * 0.5 + 0.17 + float(i) * 0.11, 0.65 + 0.11, 0.02)))
    var bottle := PackedVector2Array()
    bottle.append(Vector2(0.0, 0.0))
    bottle.append(Vector2(0.028, 0.0))
    bottle.append(Vector2(0.030, 0.05))
    bottle.append(Vector2(0.028, 0.14))
    bottle.append(Vector2(0.010, 0.18))
    bottle.append(Vector2(0.009, 0.215))
    bottle.append(Vector2(0.0, 0.22))
    var bmesh := G.lathe(bottle, 10,
        M.surface("glass", {"tint": Color(0.16, 0.24, 0.14), "clarity": 0.55}))
    if bmesh != null:
        root.add_child(G.multi(bmesh.mesh, bmesh.material_override, bs))
    # 玻璃门：带一点雾气（clarity 比窗玻璃高，看得见里面又不至于完全透明）
    root.add_child(G.node(G.mesh_quad(w - 0.06, h - 0.10, true),
        M.surface("glass", {"tint": Color(0.72, 0.80, 0.82), "clarity": 0.22}),
        Vector3(0, h * 0.5, 0.225)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.03, h, 0.03)), wood,
            Vector3(sx * (w * 0.5 - 0.015), h * 0.5, 0.22)))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.03, 0.03)), wood, Vector3(0, h, 0.22)))
    root.add_child(G.node(G.mesh_box(Vector3(0.02, 0.14, 0.014)),
        M.surface("metal", {"color": BRASS, "seed": seed + 2}), Vector3(0.06, h * 0.5, 0.245)))
    return root


## 行李箱：壳 + 中缝 + 提把 + 拉杆 + 四轮；躺倒/直立由 opts 决定
static func suitcase(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 0.72))
    var w := h * 0.66
    var seed := int(opts.get("seed", 1221))
    var shell := M.surface("solid", {"color": Color(0.26, 0.20, 0.24), "rough": 0.55})
    root.add_child(G.rounded_box(Vector3(w, h, 0.24), 6.0, shell, Vector3(0, h * 0.5, 0), 10))
    # 中缝：一条比壳深色的带 + 两道拉链线
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.006, 0.030, 0.246)),
        M.surface("solid", {"color": Color(0.14, 0.11, 0.13), "rough": 0.7}),
        Vector3(0, h * 0.62, 0)))
    for i in 2:
        root.add_child(G.node(G.mesh_box(Vector3(w * 0.86, 0.010, 0.006)),
            M.surface("solid", {"color": Color(0.62, 0.58, 0.48), "rough": 0.5}),
            Vector3(0, h * 0.62 + (0.012 if i == 0 else -0.012), 0.124)))
    root.add_child(G.node(G.mesh_box(Vector3(0.16, 0.03, 0.05)),
        M.surface("solid", {"color": Color(0.16, 0.14, 0.13), "rough": 0.7}),
        Vector3(0, h + 0.015, 0)))
    # 拉杆：两根细管 + 顶横把
    var alu := M.surface("metal", {"color": Color(0.62, 0.63, 0.65), "seed": seed + 1})
    for sx in [-0.09, 0.09]:
        root.add_child(G.node(G.mesh_cyl(0.012, 0.30, 8), alu,
            Vector3(sx, h + 0.15, -0.06)))
    root.add_child(G.node(G.mesh_box(Vector3(0.24, 0.028, 0.03)), alu,
        Vector3(0, h + 0.30, -0.06)))
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            root.add_child(G.node(G.mesh_cyl(0.035, 0.022, 10),
                M.surface("solid", {"color": Color(0.10, 0.10, 0.11), "rough": 0.7}),
                Vector3(sx * (w * 0.5 - 0.05), 0.035, sz * 0.09),
                Vector3(0, 0, PI * 0.5)))
    return root


## 地垫：一块带绒边的垫 + 一行字（欢迎垫的字用点阵，读得出是印上去的）
static func door_mat(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.72))
    var seed := int(opts.get("seed", 1241))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.016, 0.44)),
        M.surface("pattern_carpet", {"color": Color(0.24, 0.20, 0.16),
            "accent": Color(0.62, 0.54, 0.40), "seed": seed + 1,
            "uv": Vector3(2, 1, 1), "size": 128}), Vector3(0, 0.008, 0)))
    # 四边的毛边：一条比垫面深色的窄边，垫子才不会像贴了张色纸
    for sz in [-0.21, 0.21]:
        root.add_child(G.node(G.mesh_box(Vector3(w + 0.02, 0.020, 0.022)),
            M.surface("fabric", {"color": Color(0.18, 0.15, 0.12), "seed": seed + 2,
                "thread": 44, "size": 128}), Vector3(0, 0.010, sz)))
    root.add_child(G.node(G.mesh_quad(w - 0.14, 0.20, true),
        M.surface("plate", {"text": String(opts.get("text", "WELCOME")),
            "color": Color(0.24, 0.20, 0.16), "accent": Color(0.76, 0.68, 0.50),
            "size": 128, "frame": false}),
        Vector3(0, 0.017, 0), Vector3(PI * 0.5, 0, 0)))
    return root
