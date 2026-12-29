extends RefCounted
## 几何工厂：把「一块盒子」升级成「有形体、有线脚、有软包」的构件。
##
## 白膜期的家具是一个 StaticBody 盒子；这里输出的是一件**多部件子树**，
## 碰撞仍然只有一个外接盒（由 props_lib 统一挂），所以性能与 AI/子弹判定不变。
##
## 用到的引擎事实（都是实测，不是照文档写的）：
## - SurfaceTool 在这台 4.7 里有 begin/add_vertex/set_normal/set_uv/index/commit/set_material，
##   **没有** create_from_primitive / transform / add_triangle —— 所以顶点与法线都得自己算。
## - 法线必须显式 set_normal（generate_normals 只在 deindex 后给平法线，软包与车削件要光滑）。
## - 所有返回的 MeshInstance3D 的 position 都是**相对父节点**的，父节点由 props_lib 放到世界坐标。

const TAU_ := TAU


## 挂一个网格件。pos/rot/scale 都是局部。
static func node(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO,
        rot: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    if mat != null:
        mi.material_override = mat
    mi.position = pos
    mi.rotation = rot
    mi.scale = sc
    return mi


static func mesh_box(size: Vector3) -> BoxMesh:
    var b := BoxMesh.new()
    b.size = size
    return b


static func mesh_cyl(r: float, h: float, seg: int = 18) -> CylinderMesh:
    var c := CylinderMesh.new()
    c.top_radius = r
    c.bottom_radius = r
    c.height = h
    c.radial_segments = maxi(seg, 3)
    c.rings = 1
    return c


static func mesh_taper(r_top: float, r_bot: float, h: float, seg: int = 18) -> CylinderMesh:
    var c := CylinderMesh.new()
    c.top_radius = r_top
    c.bottom_radius = r_bot
    c.height = h
    c.radial_segments = maxi(seg, 3)
    c.rings = 1
    return c


static func mesh_sphere(r: float, seg: int = 16) -> SphereMesh:
    var s := SphereMesh.new()
    s.radius = r
    s.height = r * 2.0
    s.radial_segments = maxi(seg, 4)
    s.rings = maxi(seg / 2, 3)
    return s


static func mesh_capsule(r: float, h: float, seg: int = 12) -> CapsuleMesh:
    var c := CapsuleMesh.new()
    c.radius = r
    c.height = maxf(h, r * 2.0)
    c.radial_segments = maxi(seg, 4)
    c.rings = 6
    return c


static func mesh_torus(r: float, tube: float, seg: int = 16) -> TorusMesh:
    var t := TorusMesh.new()
    t.inner_radius = maxf(r - tube, 0.001)
    t.outer_radius = r + tube
    t.rings = maxi(seg, 6)
    t.ring_segments = maxi(int(seg * 0.7), 4)
    return t


## 面片。vertical=true 用 FACE_Z 朝向（挂画、屏幕、镜子都朝 +Z），
## 省掉"XZ 面转 90° 再猜 UV 有没有上下翻"。实测这台 4.7 的 Orientation 枚举是
## FACE_X / FACE_Y / FACE_Z（不是文档里的 PLANE_XY 那一套），默认 FACE_Y。
static func mesh_quad(w: float, h: float, vertical: bool = false) -> PlaneMesh:
    var q := PlaneMesh.new()
    q.size = Vector2(w, h)
    q.subdivide_width = 1
    q.subdivide_depth = 1
    if vertical:
        q.orientation = PlaneMesh.FACE_Z
    return q


# ============================================================
#  车削件（lathe）：灯座、花瓶、杯、瓶、桌腿、栏杆头
# ============================================================

## profile 是 (半径, 高度) 的点列，自下而上。radius=0 的首尾自动收口成顶/底面。
## 高度按 profile 的最低点为原点，输出网格的局部原点在 y=0（放在桌面上才对得上）。
static func lathe(profile: PackedVector2Array, seg: int = 20, mat: Material = null,
        pos: Vector3 = Vector3.ZERO, uv_repeat: float = 1.0, outward_faces := false,
        balanced_corners := false, chart_v := PackedFloat32Array()) -> MeshInstance3D:
    # Optional V for each profile ring separates interior/exterior art charts;
    # every existing caller still gets the original metre-based V coordinates.
    if profile.size() < 2 or (not chart_v.is_empty() and chart_v.size() != profile.size()):
        return null
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var n := profile.size()
    # 每段 profile 的截面法线（子午线方向旋转 90°）
    var nrm: PackedVector2Array = PackedVector2Array()
    nrm.resize(n)
    for i in n:
        var a: Vector2 = profile[maxi(i - 1, 0)]
        var b: Vector2 = profile[mini(i + 1, n - 1)]
        var t := b - a
        if balanced_corners:
            # 半径微变的短唇口和长盆壁等权取夹角平分线，避免唇口法线被长边拉翻。
            # 轴心没有圆周方向：两端底盖/内底法线必须沿 Y。
            if profile[i].x == 0.0 and (i == 0 or i == n - 1):
                nrm[i] = Vector2(0.0, -1.0 if i == 0 else 1.0)
                continue
            var tangent := (profile[i] - a).normalized() + (b - profile[i]).normalized()
            if tangent.length_squared() > 0.000001:
                t = tangent
        var nv := Vector2(t.y, -t.x)
        if nv.length_squared() < 0.000001:
            nv = Vector2(1.0, 0.0)
        nrm[i] = nv.normalized()
    # 审核过的单面外壳使用 Godot 顺时针正面；其他既有成品先保留原输出。
    var ring := seg if outward_faces else seg + 1
    for i in range(n - 1):
        var p0: Vector2 = profile[i]
        var p1: Vector2 = profile[i + 1]
        var m0: Vector2 = nrm[i]
        var m1: Vector2 = nrm[i + 1]
        var t0: float = p0.y if chart_v.is_empty() else chart_v[i]
        var t1: float = p1.y if chart_v.is_empty() else chart_v[i + 1]
        for j in ring:
            var a0 := float(j) / float(seg) * TAU_
            var a1 := float(j + 1) / float(seg) * TAU_
            var u0 := float(j) / float(seg) * uv_repeat
            var u1 := float(j + 1) / float(seg) * uv_repeat
            var v0 := p0.y
            var v1 := p1.y
            var c0 := Vector3(p0.x * cos(a0), v0, p0.x * sin(a0))
            var c1 := Vector3(p0.x * cos(a1), v0, p0.x * sin(a1))
            var d0 := Vector3(p1.x * cos(a0), v1, p1.x * sin(a0))
            var d1 := Vector3(p1.x * cos(a1), v1, p1.x * sin(a1))
            var n00 := Vector3(m0.x * cos(a0), m0.y, m0.x * sin(a0))
            var n01 := Vector3(m0.x * cos(a1), m0.y, m0.x * sin(a1))
            var n10 := Vector3(m1.x * cos(a0), m1.y, m1.x * sin(a0))
            var n11 := Vector3(m1.x * cos(a1), m1.y, m1.x * sin(a1))
            if outward_faces:
                # 低/高半径为零时只需一个三角；末段回到起点，不多绕一个扇区。
                if p1.x != 0.0:
                    _tri(st, c0, d1, d0, Vector2(u0, t0), Vector2(u1, t1), Vector2(u0, t1),
                        n00, n11, n10)
                if p0.x != 0.0:
                    _tri(st, c0, c1, d1, Vector2(u0, t0), Vector2(u1, t0), Vector2(u1, t1),
                        n00, n01, n11)
            else:
                _tri(st, c0, d0, d1, Vector2(u0, t0), Vector2(u0, t1), Vector2(u1, t1),
                    n00, n10, n11)
                _tri(st, c0, d1, c1, Vector2(u0, t0), Vector2(u1, t1), Vector2(u1, t0),
                    n00, n11, n01)
    var am := st.commit()
    if am == null:
        return null
    return node(am, mat, pos)


## profile 里存的是 (x=半径, y=高度)，这里按 y 排最低点为 0
static func lathe_shift(profile: PackedVector2Array) -> PackedVector2Array:
    var lo := 1e9
    for pt in profile:
        lo = minf(lo, pt.y)
    var out := PackedVector2Array()
    for pt in profile:
        out.append(Vector2(pt.x, pt.y - lo))
    return out


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
        ua: Vector2, ub: Vector2, uc: Vector2, na: Vector3, nb: Vector3, nc: Vector3) -> void:
    st.set_uv(ua)
    st.set_normal(na)
    st.add_vertex(a)
    st.set_uv(ub)
    st.set_normal(nb)
    st.add_vertex(b)
    st.set_uv(uc)
    st.set_normal(nc)
    st.add_vertex(c)


# ============================================================
#  扫掠（sweep）：线缆、管、扶手、画框线脚、把手
# ============================================================

## 沿 3D 路径扫一个 2D 截面。profile 的点在「法向/副法向」平面上（x=法向偏移, y=副法向偏移）。
## closed=true 用于成圈的线脚（画框、镜框），false 用于露头的线缆/把手。
## 拐角处切线取前后两点的平均方向 → 自动得到 45° 斜接，画框的角就是靠这个。
## axis 非零时按「平面扫掠」建框架：副法线恒等于 axis，profile.x 沿 (axis × 切线)、
## profile.y 沿 axis。画框/镜框这种矩形路径必须走这条路 —— 默认的"取世界 up 当参考"
## 在竖直那两条边上会翻符号（up 与切线平行时改用了 RIGHT），四条边的深度方向对不上，角就豁开。
static func sweep_profile(path: PackedVector3Array, profile: PackedVector2Array,
        mat: Material = null, pos: Vector3 = Vector3.ZERO, closed: bool = false,
        axis: Vector3 = Vector3.ZERO, round_normals := false) -> MeshInstance3D:
    if path.size() < 2 or profile.size() < 2:
        return null
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var pn := path.size()
    var fn := profile.size()
    var loop := fn if closed else fn - 1        # 闭合截面少一条缝；开放的要补端面
    var rings: Array = []
    for i in pn:
        var pi := posmod(i - 1, pn) if closed else maxi(i - 1, 0)
        var ni := posmod(i + 1, pn) if closed else mini(i + 1, pn - 1)
        var prev: Vector3 = path[pi]
        var nxt: Vector3 = path[ni]
        var tan: Vector3 = (nxt - prev)
        if tan.length_squared() < 0.000001:
            tan = Vector3(0, 1, 0)
        tan = tan.normalized()
        var x := Vector3.ZERO
        var y := Vector3.ZERO
        if axis.length_squared() > 0.0001:
            y = axis.normalized()
            x = axis.cross(tan)
            if x.length_squared() < 1e-9:
                x = Vector3.RIGHT
            x = x.normalized()
        else:
            var ref := Vector3.UP if absf(tan.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
            x = (ref - tan * ref.dot(tan)).normalized()
            y = tan.cross(x).normalized()
        rings.append({"o": path[i], "x": x, "y": y, "t": tan})
    var pcount := pn - 1 if not closed else pn
    for i in range(pcount):
        var r0: Dictionary = rings[i]
        var r1: Dictionary = rings[(i + 1) % pn]
        for j in loop:
            var j0 := j
            var j1 := (j + 1) % fn
            var t0 := float(j) / float(loop)
            var t1 := float(j + 1) / float(loop)
            var a0: Vector2 = profile[j0]
            var a1: Vector2 = profile[j1]
            var v00: Vector3 = r0["o"] + r0["x"] * a0.x + r0["y"] * a0.y
            var v01: Vector3 = r0["o"] + r0["x"] * a1.x + r0["y"] * a1.y
            var v10: Vector3 = r1["o"] + r1["x"] * a0.x + r1["y"] * a0.y
            var v11: Vector3 = r1["o"] + r1["x"] * a1.x + r1["y"] * a1.y
            # 截面外向法线：把截面切向量转 90°
            var e0 := (a1 - a0)
            var nn0 := Vector2(e0.y, -e0.x)
            if nn0.length_squared() < 1e-9:
                nn0 = Vector2(1, 0)
            nn0 = nn0.normalized()
            # 只有以原点为圆心的圆管才能按半径平滑法线；线脚仍用每面的法线。
            var nn1 := nn0
            if round_normals:
                nn0 = a0.normalized()
                nn1 = a1.normalized()
            var n00v: Vector3 = r0["x"] * nn0.x + r0["y"] * nn0.y
            var n01v: Vector3 = r0["x"] * nn1.x + r0["y"] * nn1.y
            var n10v: Vector3 = r1["x"] * nn0.x + r1["y"] * nn0.y
            var n11v: Vector3 = r1["x"] * nn1.x + r1["y"] * nn1.y
            _tri(st, v00, v10, v11, Vector2(t0, 0), Vector2(t0, 1), Vector2(t1, 1),
                n00v, n10v, n11v)
            _tri(st, v00, v11, v01, Vector2(t0, 0), Vector2(t1, 1), Vector2(t1, 0),
                n00v, n11v, n01v)
    var am := st.commit()
    if am == null:
        return null
    return node(am, mat, pos)


## 圆截面扫掠：线缆、扶手、金属管、把手
static func sweep(path: PackedVector3Array, radius: float, mat: Material = null,
        pos: Vector3 = Vector3.ZERO, closed: bool = false, seg: int = 8,
        axis: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var prof := PackedVector2Array()
    for i in seg:
        var a := float(i) / float(seg) * TAU_
        prof.append(Vector2(cos(a) * radius, sin(a) * radius))
    return sweep_profile(path, prof, mat, pos, closed, axis)


## 矩形路径的线脚（画框／镜框／柜门芯）：profile 是「从外缘到内缘」的截面
static func frame_path(w: float, h: float) -> PackedVector3Array:
    return PackedVector3Array([
        Vector3(-w * 0.5, -h * 0.5, 0), Vector3(w * 0.5, -h * 0.5, 0),
        Vector3(w * 0.5, h * 0.5, 0), Vector3(-w * 0.5, h * 0.5, 0)])


## 常用线脚截面：由外向内三段，做出有倒角的画框边
static func moulding_profile(bar: float, depth: float, lip: float = 0.35) -> PackedVector2Array:
    var r := PackedVector2Array()
    r.append(Vector2(0.0, 0.0))
    r.append(Vector2(bar * 0.45, depth * 0.45))
    r.append(Vector2(bar, depth))
    r.append(Vector2(bar, depth - lip * depth))
    r.append(Vector2(bar * 0.62, 0.0))
    return r


# ============================================================
#  软包（superellipsoid）：靠垫、坐垫、被子、枕头、肥皂
# ============================================================

## power=2 是椭球，power=6~9 是圆角立方体。seg 建议 12~18。
static func rounded_box(size: Vector3, power: float, mat: Material = null,
        pos: Vector3 = Vector3.ZERO, seg: int = 14) -> MeshInstance3D:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var e := 2.0 / maxf(power, 2.01)
    var hx := size.x * 0.5
    var hy := size.y * 0.5
    var hz := size.z * 0.5
    var eps := 0.0015
    for iu in seg:
        var u0 := float(iu) / float(seg) * TAU_
        var u1 := float(iu + 1) / float(seg) * TAU_
        for iv in seg:
            var v0 := -PI * 0.5 + float(iv) / float(seg) * PI
            var v1 := -PI * 0.5 + float(iv + 1) / float(seg) * PI
            var p00 := _super_pt(u0, v0, hx, hy, hz, e)
            var p01 := _super_pt(u0, v1, hx, hy, hz, e)
            var p10 := _super_pt(u1, v0, hx, hy, hz, e)
            var p11 := _super_pt(u1, v1, hx, hy, hz, e)
            var n00 := _super_nrm(u0, v0, hx, hy, hz, e, eps)
            var n01 := _super_nrm(u0, v1, hx, hy, hz, e, eps)
            var n10 := _super_nrm(u1, v0, hx, hy, hz, e, eps)
            var n11 := _super_nrm(u1, v1, hx, hy, hz, e, eps)
            _tri(st, p00, p10, p11, Vector2(float(iu) / seg, float(iv) / seg),
                Vector2(float(iu + 1) / seg, float(iv) / seg),
                Vector2(float(iu + 1) / seg, float(iv + 1) / seg), n00, n10, n11)
            _tri(st, p00, p11, p01, Vector2(float(iu) / seg, float(iv) / seg),
                Vector2(float(iu + 1) / seg, float(iv + 1) / seg),
                Vector2(float(iu) / seg, float(iv + 1) / seg), n00, n11, n01)
    var am := st.commit()
    if am == null:
        return null
    return node(am, mat, pos)


## 幂变换：sign(t)*|t|^e。e=1 是球，e<1 往方块方向走。
static func _sp(t: float, e: float) -> float:
    if t > 0.0:
        return pow(t, e)
    if t < 0.0:
        return -pow(-t, e)
    return 0.0


static func _super_pt(u: float, v: float, hx: float, hy: float, hz: float, e: float) -> Vector3:
    var cv := cos(v)
    return Vector3(hx * _sp(cv * cos(u), e), hy * _sp(sin(v), e), hz * _sp(cv * sin(u), e))


## 法线：对两个参数方向做有限差分再叉乘（解析式在 e≠1 时容易写错，差分稳）
static func _super_nrm(u: float, v: float, hx: float, hy: float, hz: float,
        e: float, eps: float) -> Vector3:
    var p := _super_pt(u, v, hx, hy, hz, e)
    var du := _super_pt(u + eps, v, hx, hy, hz, e) - p
    var dv := _super_pt(u, v + eps, hx, hy, hz, e) - p
    var n := du.cross(dv)
    if n.length_squared() < 1e-12:
        return Vector3.UP
    n = n.normalized()
    return n if n.dot(p) >= 0.0 else -n


# ============================================================
#  家具常用构件
# ============================================================

## 四边框（画框芯、柜门框、梯子）：4 根盒条
static func frame_bars(w: float, h: float, bar: float, depth: float, mat: Material,
        pos: Vector3 = Vector3.ZERO) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    root.add_child(node(mesh_box(Vector3(w, bar, depth)), mat, Vector3(0, h * 0.5 - bar * 0.5, 0)))
    root.add_child(node(mesh_box(Vector3(w, bar, depth)), mat, Vector3(0, -h * 0.5 + bar * 0.5, 0)))
    root.add_child(node(mesh_box(Vector3(bar, h - bar * 2.0, depth)), mat,
        Vector3(-w * 0.5 + bar * 0.5, 0, 0)))
    root.add_child(node(mesh_box(Vector3(bar, h - bar * 2.0, depth)), mat,
        Vector3(w * 0.5 - bar * 0.5, 0, 0)))
    return root


## 板条阵列：百叶、暖气片、板条箱底、椅背
static func slats(count: int, span: Vector3, thickness: float, mat: Material,
        pos: Vector3 = Vector3.ZERO, along_x: bool = true) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    var n := maxi(count, 1)
    var step := (span.x if along_x else span.z) / float(n)
    for i in n:
        var off := -0.5 * (span.x if along_x else span.z) + step * (float(i) + 0.5)
        var size := Vector3(step * 0.62, span.y, thickness) if along_x \
            else Vector3(thickness, span.y, step * 0.62)
        var p := Vector3(off, 0, 0) if along_x else Vector3(0, 0, off)
        root.add_child(node(mesh_box(size), mat, p))
    return root


## 抽屉门／柜门：主面板 + 内凹缝 + 把手
static func door_panel(w: float, h: float, t: float, mat: Material,
        handle: Material = null, pos: Vector3 = Vector3.ZERO) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    root.add_child(node(mesh_box(Vector3(w, h, t)), mat))
    var inset := minf(w, h) * 0.16
    root.add_child(node(mesh_box(Vector3(w - inset, h - inset, t * 0.34)), mat,
        Vector3(0, 0, t * 0.30)))
    if handle != null:
        root.add_child(node(mesh_box(Vector3(w * 0.22, 0.022, 0.022)), handle,
            Vector3(0, h * 0.30, t * 0.62)))
    return root


## 锥形木腿（餐椅／沙发／茶几）：四条向外微撇
static func leg(r_top: float, r_bot: float, len: float, mat: Material,
        pos: Vector3 = Vector3.ZERO, tilt: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var m := node(mesh_taper(r_top, r_bot, len, 12), mat, pos + Vector3(0, -len * 0.5, 0))
    m.rotation = tilt
    return m


## 旋钮／把手座（车一个小圆头）
static func knob(r: float, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    return node(mesh_sphere(r, 12), mat, pos)


## 叶片：一片带弧度的双面 quad（沿长轴弯，尖端收窄）
static func leaf_mesh(len: float, wid: float, curl: float, seg: int = 6) -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in seg:
        var t0 := float(i) / float(seg)
        var t1 := float(i + 1) / float(seg)
        for side in 2:
            var s := 1.0 if side == 0 else -1.0
            var a := _leaf_edge(t0) * wid * 0.5 * s
            var b := _leaf_edge(t1) * wid * 0.5 * s
            var pa := Vector3(a, t0 * len, -curl * t0 * t0 * len)
            var pb := Vector3(b, t1 * len, -curl * t1 * t1 * len)
            var up := Vector3.UP
            if side == 0:
                _tri(st, pa, pb, Vector3(0, t1 * len, -curl * t1 * t1 * len),
                    Vector2(0, t0), Vector2(1, t1), Vector2(0, t1), up, up, up)
            else:
                _tri(st, pa, Vector3(0, t1 * len, -curl * t1 * t1 * len), pb,
                    Vector2(0, t0), Vector2(0, t1), Vector2(1, t1), up, up, up)
    return st.commit()


static func _leaf_edge(t: float) -> float:
    return sin(clampf(t, 0.0, 1.0) * PI) * 1.15


## 布／窗帘：沿宽度做正弦褶皱，沿高度下垂
static func curtain_mesh(w: float, h: float, folds: int, depth: float, seg: int = 10) -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var cols := maxi(folds * 2, 4)
    for xi in cols:
        var u0 := float(xi) / float(cols)
        var u1 := float(xi + 1) / float(cols)
        for yi in seg:
            var v0 := float(yi) / float(seg)
            var v1 := float(yi + 1) / float(seg)
            var z0 := _sin0f(u0 * float(folds) * TAU_) * depth * (1.0 - v0 * 0.25)
            var z1 := _sin0f(u1 * float(folds) * TAU_) * depth * (1.0 - v1 * 0.25)
            var p00 := Vector3((u0 - 0.5) * w, (0.5 - v0) * h, z0)
            var p01 := Vector3((u1 - 0.5) * w, (0.5 - v0) * h, z1)
            var p10 := Vector3((u0 - 0.5) * w, (0.5 - v1) * h, z0)
            var p11 := Vector3((u1 - 0.5) * w, (0.5 - v1) * h, z1)
            var n00 := Vector3(0, 0, 1)
            var n01 := Vector3(0, 0, 1)
            var n10 := Vector3(0, 0, 1)
            var n11 := Vector3(0, 0, 1)
            _tri(st, p00, p10, p11, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1),
                n00, n10, n11)
            _tri(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0),
                n00, n11, n01)
    return st.commit()


static func _sin0f(rad: float) -> float:
    return sin(rad)


# ============================================================
#  量尺（回归与摆放都用这两个数）
# ============================================================

## 子树的总包围盒（**世界空间**，调用前节点必须已进树）。
## 用于断言「成品的外接尺寸 = 注册表声明的尺寸」；没进树时引擎会给单位变换，量出来是假的。
static func bounds(root: Node3D) -> AABB:
    var acc := AABB()
    var any := false
    var in_tree := root.is_inside_tree()
    for c in _all_visual(root):
        var mm := c as MultiMeshInstance3D
        if mm != null:
            # 实例化件的包围盒要把**每个实例**算进来：一件"档案盒一排"如果只数那只
            # 普通网格的斜靠盖，量出来是 0.20m 而不是真实的 1.20m（早先 bounds() 只认
            # MeshInstance3D，探针把整排盒子看没了 —— 与 tri_count 同一次修正）。
            # 实例变换从 multi() 存的 meta 里拿，理由见那里那条注释。
            if mm.multimesh == null or mm.multimesh.mesh == null:
                continue
            var local_ab: AABB = mm.get_meta("mm_aabb") if mm.has_meta("mm_aabb") \
                else mm.multimesh.mesh.get_aabb()
            var ab := _node_xf(root, mm, in_tree) * local_ab
            if not any:
                acc = ab
                any = true
            else:
                acc = acc.merge(ab)
            continue
        var mi := c as MeshInstance3D
        if mi == null or mi.mesh == null:
            continue
        var ab2 := _node_xf(root, mi, in_tree) * mi.mesh.get_aabb()
        if not any:
            acc = ab2
            any = true
        else:
            acc = acc.merge(ab2)
    return acc


## 节点相对 root 的变换。在树里用 global_transform；headless 的一次性探针里
## _initialize() 阶段进不了树，就沿父链把局部变换乘起来 —— 两种算法量到的是同一个盒子。
static func _node_xf(root: Node3D, n: Node3D, in_tree: bool) -> Transform3D:
    if in_tree:
        return root.global_transform.affine_inverse() * n.global_transform
    var xf := Transform3D.IDENTITY
    var p: Node = n
    while p != null and p != root:
        xf = (p as Node3D).transform * xf
        p = p.get_parent()
    return xf


static func tri_count(root: Node3D) -> int:
    var n := 0
    for c in _all_visual(root):
        var mi := c as MeshInstance3D
        if mi != null and mi.mesh != null:
            n += _mesh_tris(mi.mesh)
            continue
        var mmi := c as MultiMeshInstance3D
        if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
            # 实例化省的是 draw call 和节点遍历，**不省三角形**：60 本书照样画 60 遍。
            # 早先这里只认 MeshInstance3D，一面书墙量出来是 0 面，注册表预算跟着被骗。
            n += _mesh_tris(mmi.multimesh.mesh) * mmi.multimesh.instance_count
    return n


static func _mesh_tris(mesh: Mesh) -> int:
    var n := 0
    for s in mesh.get_surface_count():
        var arr := mesh.surface_get_arrays(s)
        if arr == null or arr.size() <= Mesh.ARRAY_INDEX:
            continue
        var idx = arr[Mesh.ARRAY_INDEX]
        if idx != null:
            n += idx.size() / 3
        else:
            var verts = arr[Mesh.ARRAY_VERTEX]
            if verts != null:
                n += verts.size() / 3
    return n


static func _all_visual(root: Node, out: Array = []) -> Array:
    if root is MeshInstance3D or root is MultiMeshInstance3D:
        out.append(root)
    for c in root.get_children():
        _all_visual(c, out)
    return out


static func _all_meshes(root: Node, out: Array = []) -> Array:
    if root is MeshInstance3D:
        out.append(root)
    for c in root.get_children():
        # 这里以前还多一句 `if c is MeshInstance3D: out.append(c)` —— 递归进去又会被
        # 上面那行收到，直属子节点因此每个都被数两遍（三角面虚高一倍的根源，见 tri_count）。
        _all_meshes(c, out)
    return out


## 弯曲的叶片面：沿长度弯（bend）、沿宽度兜（cup）。UV 铺满 0..1，
## 正好对上 props_tex.leaf() 生成的那张带 alpha 剪影的叶贴图。
static func curved_quad(w: float, h: float, bend: float, cup: float, seg: int = 5) -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var cols := 3
    for i in seg:
        var t0 := float(i) / float(seg)
        var t1 := float(i + 1) / float(seg)
        for j in cols:
            var s0 := float(j) / float(cols) - 0.5
            var s1 := float(j + 1) / float(cols) - 0.5
            var p00 := _curved_pt(w, h, s0, t0, bend, cup)
            var p01 := _curved_pt(w, h, s1, t0, bend, cup)
            var p10 := _curved_pt(w, h, s0, t1, bend, cup)
            var p11 := _curved_pt(w, h, s1, t1, bend, cup)
            var n00 := _curved_nrm(w, h, s0, t0, bend, cup)
            var n01 := _curved_nrm(w, h, s1, t0, bend, cup)
            var n10 := _curved_nrm(w, h, s0, t1, bend, cup)
            var n11 := _curved_nrm(w, h, s1, t1, bend, cup)
            _tri(st, p00, p10, p11, Vector2(s0 + 0.5, t0), Vector2(s0 + 0.5, t1),
                Vector2(s1 + 0.5, t1), n00, n10, n11)
            _tri(st, p00, p11, p01, Vector2(s0 + 0.5, t0), Vector2(s1 + 0.5, t1),
                Vector2(s1 + 0.5, t0), n00, n11, n01)
    return st.commit()


static func _curved_pt(w: float, h: float, s: float, t: float, bend: float, cup: float) -> Vector3:
    return Vector3(s * w, t * h, -bend * t * t - cup * (s * s) * 0.6)


## 法线用参数方向的有限差分（解析式在 bend/cup 同时存在时容易写反）
static func _curved_nrm(w: float, h: float, s: float, t: float, bend: float, cup: float) -> Vector3:
    var p := _curved_pt(w, h, s, t, bend, cup)
    var e := 0.01
    var ds := _curved_pt(w, h, s + e, t, bend, cup) - p
    var dt := _curved_pt(w, h, s, t + e, bend, cup) - p
    var n := ds.cross(dt)
    if n.length_squared() < 1e-12:
        return Vector3(0, 0, 1)
    return n.normalized()


## 一层板（桌面、搁板、隔板）：面板 + 四条边沿的 2mm 倒角感（用一层浅盒叠出来）
static func slab(size: Vector3, mat: Material, edge_mat: Material = null,
        pos: Vector3 = Vector3.ZERO) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    root.add_child(node(mesh_box(size), mat))
    if edge_mat != null:
        var t := 0.006
        root.add_child(node(mesh_box(Vector3(size.x + t, size.y - t * 2.0, size.z + t)),
            edge_mat, Vector3(0, 0, 0)))
    return root

# ============================================================
#  重复体：一次实例化（书架一整面、牢房门的栏杆、楼梯的一排踏步）
# ============================================================

## MultiMesh 实例化：n 个同样网格只占一个节点、一次 draw call。
## 为什么需要：一件"整面图书馆书架"若每本书一个 MeshInstance3D，节点数会到几百，
## 遮挡剔除与遍历账都要跟着付钱；实例化后遍历看到的是 1 个节点。
## 实测这台 4.7：MultiMesh 有 transform_format/instance_count/mesh/set_instance_transform(i,xform)，
## 且 set_instance_transform **只收两个参数**（第三个颜色要另走 color_array）。
static func multi(mesh: Mesh, mat: Material, xforms: Array, pos: Vector3 = Vector3.ZERO,
        shadow: bool = true) -> MultiMeshInstance3D:
    if mesh == null or xforms.is_empty():
        return null
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.mesh = mesh
    mm.instance_count = xforms.size()
    for i in xforms.size():
        mm.set_instance_transform(i, xforms[i] as Transform3D)
    var mi := MultiMeshInstance3D.new()
    mi.multimesh = mm
    mi.material_override = mat
    mi.position = pos
    if not shadow:
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 顺手把"这一批实例的合并包围盒"算好存着（节点局部空间）。为什么自己算：
    # 这台 4.7.2 的 `get_instance_transform()` 写完读回来是**单位变换**（渲染是对的，
    # CPU 侧读不到），而节点不在树里时 `MultiMeshInstance3D.get_aabb()` 会直接挂住探针
    # —— 两条都在 tests/probe_multimesh_xf.gd 里量过。bounds() 只信这份自己算的。
    var mab := mesh.get_aabb()
    var merged := AABB()
    var first := true
    for t in xforms:
        var iab := (t as Transform3D) * mab
        if first:
            merged = iab
            first = false
        else:
            merged = merged.merge(iab)
    mi.set_meta("mm_aabb", merged)
    return mi


## 一排等距实例：栏杆、瓶罐、书、灯罩 rib
static func row(count: int, spacing: Vector3, mesh: Mesh, mat: Material,
        origin: Vector3 = Vector3.ZERO, rot: Transform3D = Transform3D.IDENTITY) -> MultiMeshInstance3D:
    var xs: Array = []
    for i in count:
        var t := Transform3D(rot.basis, origin + Vector3(spacing.x * float(i),
            spacing.y * float(i), spacing.z * float(i)))
        xs.append(t)
    return multi(mesh, mat, xs)


## 中式窗棂／牢房栏杆／格栅：一个矩形网格的细条，全部实例化。
## 横竖各一套实例，交点处叠 1mm 让"榫在彼此上面"读得出来。
static func lattice(w: float, h: float, cols: int, rows: int, bar: float, depth: float,
        mat: Material, pos: Vector3 = Vector3.ZERO) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    var verts: Array = []
    for i in cols:
        var x := -w * 0.5 + (float(i) + 0.5) * (w / float(maxi(cols, 1)))
        verts.append(Transform3D(Basis.IDENTITY, Vector3(x, 0, 0.001)))
    root.add_child(multi(mesh_box(Vector3(bar, h, depth)), mat, verts))
    var hors: Array = []
    for j in rows:
        var y := -h * 0.5 + (float(j) + 0.5) * (h / float(maxi(rows, 1)))
        hors.append(Transform3D(Basis.IDENTITY, Vector3(0, y, -0.001)))
    root.add_child(multi(mesh_box(Vector3(w, bar, depth)), mat, hors))
    # 外框压住端头：没有这一圈，格栅看着像贴在墙上的贴纸
    root.add_child(frame_bars(w + bar, h + bar, bar * 1.4, depth * 1.15, mat))
    return root


## 弧形面板（前台／接待台／环形展台）：沿圆弧排一段竖板
static func arc_panel(width: float, height: float, thick: float, arc_deg: float,
        seg: int, mat: Material, pos: Vector3 = Vector3.ZERO) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    var n := maxi(seg, 3)
    var arc := degrees_to_rad(arc_deg)
    var r := (width * 0.5) / maxf(sin(arc * 0.5), 0.05)
    var xs: Array = []
    for i in n:
        var a := -arc * 0.5 + arc * (float(i) + 0.5) / float(n)
        var t := Transform3D(Basis(Vector3.UP, -a),
            Vector3(sin(a) * r, 0, -cos(a) * r + r))
        xs.append(t)
    root.add_child(multi(mesh_box(Vector3(width / float(n) * 1.06, height, thick)), mat, xs))
    return root


## 楼梯一段：n 级踏步 + 侧梁 + 栏杆柱（全实例化）
static func stair(steps: int, width: float, rise: float, run: float, mat: Material,
        rail_mat: Material = null, pos: Vector3 = Vector3.ZERO) -> Node3D:
    var root := Node3D.new()
    root.position = pos
    var n := maxi(steps, 1)
    var ts: Array = []
    var bs: Array = []
    for i in n:
        var y := rise * (float(i) + 0.5)
        var z := run * (float(i) + 0.5)
        ts.append(Transform3D(Basis.IDENTITY, Vector3(0, y - rise * 0.5 + rise * 0.5, z)))
        bs.append(Transform3D(Basis.IDENTITY, Vector3(0, y - rise * 0.5, z - run * 0.5 + rise * 0.5)))
    root.add_child(multi(mesh_box(Vector3(width, rise * 0.18, run)), mat, ts))
    root.add_child(multi(mesh_box(Vector3(width, rise, rise * 0.16)), mat, bs))
    if rail_mat != null:
        var posts: Array = []
        for i in range(0, n, 2):
            posts.append(Transform3D(Basis.IDENTITY,
                Vector3(width * 0.5 - 0.03, rise * float(i) + 0.45, run * (float(i) + 0.5))))
        root.add_child(multi(mesh_cyl(0.018, 0.9, 8), rail_mat, posts))
    return root


static func degrees_to_rad(deg: float) -> float:
    return deg * 0.0174532925199433
