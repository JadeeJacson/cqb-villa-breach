extends RefCounted
## 台面小物：瓶子 / 杯子 / 盘子 / 书 / 花瓶 / 垃圾 / 相框 / 闹钟收音机。
##
## 这一组是 CQB 里最值钱的素材：物证要放在台面上、"这屋住过谁"靠这些小物读出来。
## 白模期这些位置是一个 10cm 的盒子，玩家蹲下去看一眼什么也得不到。
##
## 内部件的坐标约定（与顶层成品不同，写清楚免得以后有人摆错）：
## - 顶层成品按 DEFS 的 anchor（floor/surface/hang/ceiling），由 props_lib 负责。
## - `book_standalone()` 这类**被别人复用的小件**原点在几何中心，并写 meta `half_h`，
##   调用方按 `y = 承面 + half_h` 放（书架一排书、桌上一摞书都这么来）。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Tex = preload("res://scripts/props/props_tex.gd")

## 书脊固定 6 色：材质是缓存的，一本书造一个材质会把显存吃光（书架一层就 20 本）
const SPINE_COLORS := [
    Color(0.34, 0.12, 0.10), Color(0.12, 0.20, 0.30), Color(0.20, 0.24, 0.14),
    Color(0.42, 0.32, 0.14), Color(0.16, 0.16, 0.18), Color(0.30, 0.22, 0.28),
]

const GLASS_DARK := Color(0.08, 0.18, 0.10)


## 一本竖着的书（书架/搁板复用它）。flat=true 时是横放的一本。
static func book_standalone(opts: Dictionary) -> Node3D:
    # t=厚度 ln=书高（竖着时的那根长边）dp=进深。
    # 横放时"高度"就是 t、长边躺平 —— 早先这里直接把 h 与 w 互换，
    # 结果一本横放的书立起 0.17m，整摞书全穿到桌面上方（回归的量盒断言把它抓了出来）。
    var t := float(opts.get("t", opts.get("w", 0.030)))
    var ln := float(opts.get("ln", opts.get("h", 0.24)))
    var dp := float(opts.get("dp", opts.get("d", 0.17)))
    var flat := bool(opts.get("flat", false))
    var seed := int(opts.get("seed", 1))
    var root := Node3D.new()
    var cover: Color = opts.get("cover", SPINE_COLORS[seed % SPINE_COLORS.size()])
    var size := Vector3(ln, t, dp) if flat else Vector3(t, ln, dp)
    var board := minf(0.0024, t * 0.14)
    var spine := minf(0.004, dp * 0.06)
    # A connected U-section cover leaves the fore-edge and head/tail of the
    # actual paper block visible. No coplanar page and cover faces.
    var rule_clearance := 0.00015
    var binding := M.surface("solid", {"color": cover, "rough": 0.62})
    var casing := G.node(_book_cover_shell(t, ln, dp, board, spine, rule_clearance), binding)
    casing.name = "BoundBookCover"
    root.add_child(casing)
    var inset_y := minf(0.006, ln * 0.06)
    var fore := -dp * 0.5 + minf(0.004, dp * 0.06)
    var back := dp * 0.5 - rule_clearance - spine
    # Only the three exposed cuts, no hidden coplanar faces inside the solid
    # binding. This keeps the original 36-triangle book drawing budget.
    var leaves := G.node(_book_page_edges(t * 0.5 - board, ln * 0.5 - inset_y, fore, back),
        M.surface("paper", {"color": Color(0.86, 0.83, 0.72), "seed": seed + 3, "size": 64}))
    leaves.name = "BoundBookPages"
    root.add_child(leaves)
    # Inlaid brass ink: one thin quad at the existing exterior envelope,
    # rather than an emissive buried box. Total 36 triangles for this book.
    var rule := SurfaceTool.new()
    rule.begin(Mesh.PRIMITIVE_TRIANGLES)
    var rx := minf(0.002, t * 0.075)
    var ry := ln * 0.5 - minf(0.015, ln * 0.12)
    var a := Vector3(-rx, -ry, dp * 0.5)
    var b := Vector3(-rx, ry, dp * 0.5)
    var c := Vector3(rx, ry, dp * 0.5)
    var d := Vector3(rx, -ry, dp * 0.5)
    _book_tri(rule, a, b, c, Vector3.BACK)
    _book_tri(rule, a, c, d, Vector3.BACK)
    var foil := G.node(rule.commit(), M.surface("solid", {"color": Color(0.55, 0.45, 0.22),
        "metal": 0.72, "rough": 0.42}))
    foil.name = "BoundBookSpineRule"
    root.add_child(foil)
    if flat:
        # Lay the same solid book on its rear cover. Its page edge faces +Z.
        var lay := Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3.ZERO)
        for part: MeshInstance3D in root.get_children():
            part.transform = lay * part.transform
    root.set_meta("half_h", size.y * 0.5)
    root.set_meta("book_size", size)
    return root


static func _book_cover_shell(t: float, height: float, depth: float, board: float, spine: float,
        recess: float) -> ArrayMesh:
    # Eight clockwise points in the XZ section, extruded along the full book
    # height. Two boards and their spine form one continuous closed solid.
    var x := t * 0.5
    var z := depth * 0.5
    var end := z - recess
    var outline := PackedVector2Array([Vector2(-x, -z), Vector2(-x, end), Vector2(x, end),
        Vector2(x, -z), Vector2(x-board, -z), Vector2(x-board, end-spine),
        Vector2(-x+board, end-spine), Vector2(-x+board, -z)])
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var bottom := PackedVector3Array()
    var top := PackedVector3Array()
    for p in outline:
        bottom.append(Vector3(p.x, -height*0.5, p.y))
        top.append(Vector3(p.x, height*0.5, p.y))
    var caps := Geometry2D.triangulate_polygon(outline)
    for i in range(0, caps.size(), 3):
        var a := caps[i]
        var b := caps[i+1]
        var c := caps[i+2]
        _book_tri(st, bottom[a], bottom[b], bottom[c], Vector3.DOWN)
        _book_tri(st, top[a], top[b], top[c], Vector3.UP)
    var clockwise := Geometry2D.is_polygon_clockwise(outline)
    for i in outline.size():
        var j := (i+1)%outline.size()
        var edge := outline[j]-outline[i]
        var n := Vector3(-edge.y, 0, edge.x).normalized()
        if not clockwise: n = -n
        _book_tri(st, bottom[i], top[i], top[j], n)
        _book_tri(st, bottom[i], top[j], bottom[j], n)
    st.index()
    return st.commit()


static func _book_page_edges(x: float, y: float, fore: float, back: float) -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # These meet the hidden inside surfaces of the covers and spine. The
    # page cuts are visible, with no overlapping hidden box faces.
    _book_quad(st, [Vector3(-x,-y,fore),Vector3(x,-y,fore),
        Vector3(x,y,fore),Vector3(-x,y,fore)], Vector3.FORWARD)
    for side: float in [-1.0, 1.0]:
        _book_quad(st, [Vector3(-x,side*y,fore),Vector3(x,side*y,fore),
            Vector3(x,side*y,back),Vector3(-x,side*y,back)], Vector3.UP*side)
    st.index()
    return st.commit()


static func _book_quad(st: SurfaceTool, v: Array, n: Vector3) -> void:
    var uv := [Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
    var winding: float = (v[2]-v[0]).cross(v[1]-v[0]).dot(n)
    var ids := [0,1,2,0,2,3] if winding>0 else [0,2,1,0,3,2]
    for i: int in ids:
        st.set_normal(n);st.set_uv(uv[i]);st.add_vertex(v[i])


static func _book_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
    var pts := [a, b, c] if (c-a).cross(b-a).dot(n) > 0.0 else [a, c, b]
    for p: Vector3 in pts:
        st.set_normal(n)
        st.set_uv(Vector2(p.z, p.y) if absf(n.x)>.5 else
            (Vector2(p.x, p.z) if absf(n.y)>.5 else Vector2(p.x,p.y)))
        st.add_vertex(p)


static func books_stack(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 611))
    var n := int(opts.get("count", 4))
    var y := 0.0
    for i in n:
        var th := 0.026 + float(absi(hash(seed + i * 17)) % 4) / 100.0
        var bk := book_standalone({"seed": seed + i, "t": th, "ln": 0.24, "dp": 0.17,
            "flat": true})
        bk.position = Vector3(float(i % 2) * 0.012 - 0.006, y + th * 0.5, 0)
        bk.rotation.y = (float(absi(hash(seed + i * 31)) % 30) - 15.0) * 0.0174
        root.add_child(bk)
        y += th + 0.002
    return root


static func bottle_wine(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 621))
    var gm := (M.surface("glass", {"tint": GLASS_DARK, "clarity": 0.55}) \
        as StandardMaterial3D)
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.036, 0.0))
    prof.append(Vector2(0.038, 0.006))
    prof.append(Vector2(0.038, 0.070))
    prof.append(Vector2(0.034, 0.096))
    prof.append(Vector2(0.012, 0.132))
    prof.append(Vector2(0.0105, 0.19))
    prof.append(Vector2(0.0125, 0.215))
    prof.append(Vector2(0.0, 0.22))
    # Closed clockwise shell: only one turn around each ring, no zero-area
    # axis quads. Keep the silhouette and the original coloured glass.
    var shell := G.lathe(prof, 16, gm, Vector3.ZERO, 1.0, true, true)
    shell.name = "BottleGlass"
    root.add_child(shell)
    # A single liquid body narrows with the shoulder. The former pair of
    # cylinders had a visible air gap halfway up and a floating narrow plug.
    var wine := M.surface("glass", {"tint": Color(0.28, 0.04, 0.06), "clarity": 0.85})
    var fill := PackedVector2Array([
        Vector2(0, 0.006), Vector2(0.0335, 0.006), Vector2(0.0335, 0.069),
        Vector2(0.0305, 0.095), Vector2(0.0095, 0.1295), Vector2(0, 0.1295)])
    var liquid := G.lathe(fill, 16, wine, Vector3.ZERO, 1.0, true, true)
    liquid.name = "BottleContents"
    root.add_child(liquid)
    # 标签纸（绕瓶一圈的薄筒）+ 瓶口的锡帽
    var paper := M.surface("paper", {"color": Color(0.86, 0.80, 0.62), "seed": seed + 1,
        "size": 64})
    var label := CylinderMesh.new()
    label.top_radius = 0.0392
    label.bottom_radius = 0.0392
    label.height = 0.052
    label.radial_segments = 18
    label.rings = 1
    label.cap_top = false
    label.cap_bottom = false
    root.add_child(G.node(label, paper, Vector3(0, 0.048, 0)))
    root.add_child(G.node(G.mesh_cyl(0.0135, 0.024, 12),
        M.surface("metal", {"color": Color(0.44, 0.10, 0.12), "seed": seed + 2}),
        Vector3(0, 0.207, 0)))
    return root


static func mug_ceramic(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 631))
    var cm := M.surface("ceramic", {"color": Color(0.84, 0.84, 0.82), "seed": seed + 1})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.032, 0.0))
    prof.append(Vector2(0.036, 0.005))
    prof.append(Vector2(0.037, 0.05))
    prof.append(Vector2(0.038, 0.085))
    prof.append(Vector2(0.040, 0.092))
    prof.append(Vector2(0.033, 0.088))
    prof.append(Vector2(0.032, 0.010))
    prof.append(Vector2(0.0, 0.008))
    root.add_child(G.lathe(prof, 14, cm, Vector3.ZERO, 1.0, true))
    # 杯底的阴影：内壁朝上看得到一圈暗，不然杯子像个空心塑料
    root.add_child(G.node(G.mesh_cyl(0.030, 0.006, 14),
        M.surface("solid", {"color": Color(0.30, 0.28, 0.26), "rough": 0.8}),
        Vector3(0, 0.030, 0)))
    # 把手两端收进陶瓷壁厚，不能露在杯外，也不应穿到内腔。
    # 中段仍留给手指。沿固定 Z 轴扫掠，竖直处不会把截面扭转。
    var arc := PackedVector3Array([Vector3(0.0335, 0.026, 0)])
    for i in 7:
        var a := -PI * 0.5 + float(i) * PI / 6.0
        arc.append(Vector3(0.0465 + cos(a) * 0.0235, 0.051 + sin(a) * 0.025, 0))
    arc.append(Vector3(0.0343, 0.076, 0))
    # 路径开放、截面闭合：开放路径的 sweep_profile 需要显式重复首点。
    var ring := PackedVector2Array()
    for i in 7:
        var a := float(i) * TAU / 7.0
        ring.append(Vector2(cos(a), sin(a)) * 0.0065)
    ring.append(ring[0])
    root.add_child(G.sweep_profile(arc, ring, cm, Vector3.ZERO, false, Vector3.BACK, true))
    # 杯口釉边和杯体共用 14 个角向采样点；不再叠一只相位不同的粗多边形环。
    var glaze_edge := PackedVector2Array([
        Vector2(0.03945, 0.0895), Vector2(0.04030, 0.0915),
        Vector2(0.04035, 0.09225), Vector2(0.03970, 0.09255), Vector2(0.03755, 0.09095)])
    root.add_child(G.lathe(glaze_edge, 14,
        M.surface("solid", {"color": Color(0.30, 0.36, 0.46), "rough": 0.3}),
        Vector3.ZERO, 1.0, true))
    return root


static func plate_stack(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 641))
    var cm := M.surface("ceramic", {"color": Color(0.88, 0.89, 0.90), "seed": seed + 1})
    # Trace the underside from its raised center to the support ring, then
    # the outer bowl/rim and finally the gently concave inner food surface.
    # The old profile had its inner surface below the outer one and the
    # historical winding turned visible glaze faces inward.
    var prof := PackedVector2Array([Vector2(0.0,0.003), Vector2(0.052,0.0),
        Vector2(0.114,0.012), Vector2(0.122,0.016), Vector2(0.116,0.020),
        Vector2(0.052,0.008), Vector2(0.0,0.007)])
    # Advance V by the physical meridian length relative to the outer
    # circumference. The shallow rim must not squeeze the entire glaze map
    # into the dish's two centimeters of height.
    var chart := PackedFloat32Array([0.0])
    for i in range(1, prof.size()):
        chart.append(chart[i-1] + prof[i].distance_to(prof[i-1]) / (TAU * 0.122))
    var first := G.lathe(prof, 16, cm, Vector3.ZERO, 1.0, true, true, chart)
    # The foot ring of each plate rests on the inner surface of the one below.
    # Preserve diameter, glaze and count; identical concentric profiles share
    # their mesh and align their polygon rings, avoiding rim intersections.
    var turn := float(posmod(seed,40)) * 0.02
    for i in 4:
        var pl := first if i==0 else G.node(first.mesh, cm)
        pl.name = "NestedPlate" + str(i)
        pl.position.y = float(i) * 0.008
        pl.rotation.y = turn
        root.add_child(pl)
    return root


static func vase_ceramic(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 0.30))
    var seed := int(opts.get("seed", 651))
    var k := h / 0.30
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.048 * k, 0.0))
    prof.append(Vector2(0.052 * k, 0.008 * k))
    prof.append(Vector2(0.080 * k, 0.070 * k))
    prof.append(Vector2(0.090 * k, 0.120 * k))
    prof.append(Vector2(0.062 * k, 0.190 * k))
    prof.append(Vector2(0.040 * k, 0.240 * k))
    prof.append(Vector2(0.046 * k, 0.285 * k))
    prof.append(Vector2(0.040 * k, 0.290 * k))
    # Continue through the actual rim into a hollow ceramic wall rather
    # than sealing the neck with a sloping disk. Preserve every stock outer
    # profile ring and the original floor anchor.
    prof.append(Vector2(0.034 * k, 0.289 * k))
    prof.append(Vector2(0.037 * k, 0.281 * k))
    prof.append(Vector2(0.032 * k, 0.242 * k))
    prof.append(Vector2(0.051 * k, 0.191 * k))
    prof.append(Vector2(0.078 * k, 0.121 * k))
    prof.append(Vector2(0.068 * k, 0.072 * k))
    prof.append(Vector2(0.040 * k, 0.016 * k))
    prof.append(Vector2(0.0, 0.014 * k))
    var chart := PackedFloat32Array([0.0])
    for i in range(1,prof.size()):
        chart.append(chart[i-1] + prof[i].distance_to(prof[i-1])/(TAU*0.09*k))
    var clay := G.lathe(prof,18,
        M.surface("ceramic", {"color": Color(0.28, 0.38, 0.46), "seed": seed + 1}),
        Vector3.ZERO,1.0,true,true,chart)
    clay.name = "OpenCeramicVase"
    root.add_child(clay)
    # Keep the gold accent in contact with the real rolled lip. A modest
    # radial tube count leaves budget for the inside of the pottery.
    var torus := G.mesh_torus(0.043*k,0.0028*k,18)
    torus.ring_segments=6
    var gilt := G.node(torus, M.surface("metal", {"color":Color(0.58,0.46,0.22), "seed":seed+2}),
        Vector3(0,0.288*k,0))
    gilt.name = "VaseGoldLip"
    root.add_child(gilt)
    return root


static func trash_pile(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 661))
    # 纸团：低次超椭球（3.0 已经很"揉皱"），比一个方块球更像被捏过的纸
    var crumpled := M.surface("paper", {"color": Color(0.82, 0.80, 0.74), "seed": seed + 1,
        "size": 64})
    for i in 3:
        var s := 0.07 + float(absi(hash(seed + i * 23)) % 5) / 100.0
        root.add_child(G.rounded_box(Vector3(s, s * 0.82, s), 2.6, crumpled,
            Vector3(float(i % 2) * 0.10 - 0.05, s * 0.45, float((i + 1) % 2) * 0.08 - 0.04), 8))
    # 压扁的罐子：一段圆柱 + 一道凹痕
    var alu := M.surface("metal", {"color": Color(0.70, 0.71, 0.73), "seed": seed + 2})
    var can := G.node(G.mesh_cyl(0.031, 0.09, 12), alu, Vector3(0.14, 0.02, 0.06))
    can.rotation.z = PI * 0.5
    can.rotation.y = 0.6
    can.scale = Vector3(1, 1, 0.62)
    root.add_child(can)
    # 塑料袋：一个鼓包 + 顶部拧起来的结
    var bag := M.surface("solid", {"color": Color(0.14, 0.14, 0.15), "rough": 0.45})
    root.add_child(G.rounded_box(Vector3(0.24, 0.22, 0.20), 3.2, bag, Vector3(-0.12, 0.11, 0.02), 10))
    root.add_child(G.node(G.mesh_cyl(0.016, 0.07, 8), bag, Vector3(-0.12, 0.25, 0.02),
        Vector3(0.2, 0, 0.1)))
    # 一个倒下的外卖杯，上面滚出一团纸巾
    var cup := G.node(G.mesh_taper(0.036, 0.026, 0.11, 12),
        M.surface("paper", {"color": Color(0.90, 0.88, 0.84), "seed": seed + 3, "size": 64}),
        Vector3(0.02, 0.03, -0.14), Vector3(0, 0, PI * 0.5 * 0.92))
    root.add_child(cup)
    return root


## 桌面小相框：一个后撑支着的框，正面微仰（白模期这里根本没有东西）
static func picture_small(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.16))
    var h := float(opts.get("h", 0.21))
    var seed := int(opts.get("seed", 671))
    var lean := 0.20
    var holder := Node3D.new()
    holder.rotation.x = -lean
    # The tilted backing's lowest edge is on the shelf, never inside it.
    holder.position.y = sin(lean)*0.005
    root.add_child(holder)
    var frame_mat := M.surface("metal", {"color": Color(0.46, 0.44, 0.40), "seed": seed + 1})
    holder.add_child(G.node(G.mesh_box(Vector3(w, h, 0.010)), frame_mat, Vector3(0, h * 0.5, 0)))
    holder.add_child(G.node(_picture_plane(w-0.026,h-0.026),
        M.surface("art", {"style": "photo", "seed": seed + 2, "size": 128}),
        Vector3(0, h * 0.5, 0.0065)))
    var gl := M.surface("glass", {"tint": Color(0.8, 0.86, 0.9), "clarity": 0.10})
    holder.add_child(G.node(_picture_plane(w-0.024,h-0.024),gl,Vector3(0,h*0.5,0.0078)))

    # Solve a decorative kick-board between the actual rear hinge and the
    # tabletop. Its lower end is cut horizontal; its top enters the backing,
    # rather than crossing through the picture or penetrating the shelf.
    var hinge := holder.transform * Vector3(0,h*0.67,-0.0065)
    var foot := Vector3(0,0,-h*0.40)
    var theta := atan2(hinge.z-foot.z,hinge.y-foot.y)
    var kick := G.node(_picture_kickboard(w*0.62,hinge.distance_to(foot),0.006,tan(theta)),
        M.surface("solid", {"color":Color(0.24,0.22,0.20),"rough":0.8}))
    kick.name = "FrameKickstand"
    holder.add_child(kick)
    kick.transform = holder.transform.affine_inverse() * Transform3D(Basis(Vector3.RIGHT,theta),(hinge+foot)*0.5)

    # A real recessed aperture over the unchanged print and glass. Their
    # planar surfaces need only two triangles each, leaving room for the
    # bevel and inner walls without increasing this prop's 40 face cost.
    var rim := G.node(_picture_rim(w,h),frame_mat,Vector3(0,h*0.5,0))
    rim.name = "FrameRaisedRim"
    holder.add_child(rim)
    return root


static func _picture_plane(w:float,h:float)->PlaneMesh:
    var plane:=PlaneMesh.new()
    plane.size=Vector2(w,h)
    plane.orientation=PlaneMesh.FACE_Z
    plane.subdivide_width=0;plane.subdivide_depth=0
    return plane


static func _picture_rim(w:float,h:float)->ArrayMesh:
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var outer:=PackedVector3Array();var inner:=PackedVector3Array();var recess:=PackedVector3Array()
    for corner:Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
        outer.append(Vector3(corner.x*w*.5,corner.y*h*.5,.005))
        inner.append(Vector3(corner.x*(w-.024)*.5,corner.y*(h-.024)*.5,.011))
        recess.append(Vector3(inner[-1].x,inner[-1].y,.0055))
    for i in 4:
        var j:=(i+1)%4
        var bevel:=(inner[j]-outer[i]).cross(outer[j]-outer[i]).normalized()
        if bevel.z<0:bevel=-bevel
        _book_tri(st,outer[i],outer[j],inner[j],bevel)
        _book_tri(st,outer[i],inner[j],inner[i],bevel)
        var edge:=inner[j]-inner[i]
        var into_aperture:=Vector3(-edge.y,edge.x,0).normalized()
        _book_tri(st,inner[i],inner[j],recess[j],into_aperture)
        _book_tri(st,inner[i],recess[j],recess[i],into_aperture)
    st.index();return st.commit()


static func _picture_kickboard(w:float,length:float,depth:float,slope:float)->ArrayMesh:
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var bottom:=PackedVector3Array();var top:=PackedVector3Array()
    for corner:Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,-1)]:
        var z:=corner.y*depth*.5
        bottom.append(Vector3(corner.x*w*.5,-length*.5+slope*z,z))
        top.append(Vector3(corner.x*w*.5,length*.5,z))
    # The horizontal bottom is against the tabletop, and the top is buried
    # in the backing hinge. Do not draw hidden end faces there.
    for i in 4:
        var j:=(i+1)%4
        var e:=top[j]-top[i]
        var normal:=Vector3(-e.z,0,e.x).normalized()
        _book_tri(st,bottom[i],top[i],top[j],normal)
        _book_tri(st,bottom[i],top[j],bottom[j],normal)
    st.index();return st.commit()


## 闹钟收音机：LED 时间在走（这一件的"活着"靠数字，不靠光）
static func radio_alarm(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 681))
    var shell := M.surface("solid", {"color": Color(0.16, 0.16, 0.18), "rough": 0.55})
    root.add_child(G.rounded_box(Vector3(0.22, 0.10, 0.12), 7.0, shell, Vector3(0, 0.05, 0), 8))
    # 喇叭格栅：一竖排细槽
    var grille := M.surface("solid", {"color": Color(0.09, 0.09, 0.10), "rough": 0.85})
    for i in 9:
        root.add_child(G.node(G.mesh_box(Vector3(0.006, 0.055, 0.003)), grille,
            Vector3(-0.055 + float(i) * 0.0075, 0.055, 0.061)))
    # The original dark display and emissive color remain. Use one native
    # mesh for four true digits, set to the ambient clock before entering.
    var led_bg := M.surface("solid", {"color": Color(0.05, 0.02, 0.02), "rough": 0.4})
    root.add_child(G.node(G.mesh_box(Vector3(0.095, 0.042, 0.004)), led_bg, Vector3(0.045, 0.062, 0.061)))
    var seg := M.surface("emissive", {"color": Color(0.95, 0.22, 0.12), "energy": 3.4})
    var digits := MeshInstance3D.new()
    digits.name = "Digits"
    digits.material_override = seg
    digits.position = Vector3(0.045, 0.062, 0.0635)
    root.add_child(digits)
    var fx := preload("res://scripts/props/radio_alarm_display.gd").new()
    fx.name = "AlarmDisplay"
    fx.display = digits
    fx.sample_seconds(0.0)
    root.add_child(fx)
    # 两个旋钮 + 顶上一根天线
    var brass := M.surface("metal", {"color": Color(0.42, 0.40, 0.36), "seed": seed + 2})
    for i in 2:
        root.add_child(G.node(G.mesh_cyl(0.013, 0.012, 12), brass,
            Vector3(0.088 - float(i) * 0.03, 0.03, 0.062), Vector3(PI * 0.5, 0, 0)))
    var ant := G.node(G.mesh_cyl(0.0022, 0.20, 6), brass, Vector3(-0.095, 0.15, -0.02))
    ant.rotation.z = 0.35
    root.add_child(ant)
    # 一颗电源指示灯（夜里这屋的一点红光）
    root.add_child(G.node(G.mesh_sphere(0.0045, 6),
        M.surface("emissive", {"color": Color(0.9, 0.15, 0.1), "energy": 2.6}),
        Vector3(0.098, 0.026, 0.061)))
    return root

