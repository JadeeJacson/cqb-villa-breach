extends RefCounted
## 植物成品：会随风摆的盆栽。锚点 floor / ceiling（垂吊）。
##
## 一盆植物的构成：车削花盆（带唇口）→ 土面（略低于盆口，盆沿在土上留一圈阴影）
## → 叶柄（沿弧线扫掠的细杆，不是直筒）→ 叶片（curved_quad 双面 + alpha 剪影贴图，
## 沿长轴弯、沿宽兜，所以是一片"托着光的叶子"而不是一张纸）。
## 风在 prop_plant_fx.gd：叶子绕自己的叶柄转轴摆，被断言的是"转过多少弧度"，不是"看着像在动"。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_plant_fx.gd")

const TERRACOTTA := Color(0.46, 0.26, 0.18)
const LEAF_GREEN := Color(0.10, 0.30, 0.12)
const LEAF_DEAD := Color(0.34, 0.26, 0.12)


## 花盆 + 土。r_top/r_bot/h 决定形状；mat 决定陶土/白瓷/暗塑料。
static func _pot(r_top: float, r_bot: float, h: float, mat: Material, soil_seed: int,
        rim: float = 0.014) -> Node3D:
    var root := Node3D.new()
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(r_bot, 0.0))
    prof.append(Vector2(r_bot + 0.006, 0.006))
    prof.append(Vector2(r_top - rim * 0.6, h * 0.86))
    prof.append(Vector2(r_top, h))
    prof.append(Vector2(r_top - rim * 0.35, h + 0.004))
    prof.append(Vector2(r_top - rim * 1.35, h * 0.80))
    # 内底半径沿底部收窄，不能用上口半径（锥形盆会在下半部穿过外壁）。
    prof.append(Vector2(r_bot - rim, maxf(h * 0.06, 0.016)))
    prof.append(Vector2(0.0, 0.012))
    # 本组花盆使用单面正确绕序及等角唇口法线（其他车削件暂不变化）。
    root.add_child(G.lathe(prof, 18, mat, Vector3.ZERO, 1.0, true, true))
    # 土面：低于盆口 4mm，盆沿才会在土上投出一圈
    var soil := G.node(G.mesh_cyl(r_top - rim * 1.6, 0.02, 16),
        M.surface("soil", {"seed": soil_seed}), Vector3(0, h - 0.022, 0))
    root.add_child(soil)
    return root


## 一片叶子挂到一个转轴上，转轴记 base 角供风件回读
static func _leaf(parent: Node3D, pivots: Array, pos: Vector3, rot: Vector3,
        w: float, len: float, bend: float, cup: float, mat: Material,
        inner: bool = false) -> Node3D:
    var pivot := Node3D.new()
    pivot.position = pos
    pivot.rotation = rot
    pivot.set_meta("base_z", rot.z)
    pivot.set_meta("base_x", rot.x)
    parent.add_child(pivot)
    var mi := G.node(G.curved_quad(w, len, bend, cup, 5 if inner else 4), mat,
        Vector3(0, 0.0, -0.004 if inner else 0.0))
    pivot.add_child(mi)
    pivots.append(pivot)
    return pivot


## 叶柄：从土面到叶片根部的一段弧线（扫掠，不是圆柱）
static func _petiole(parent: Node3D, from: Vector3, mid: Vector3, to: Vector3,
        r: float, mat: Material) -> void:
    parent.add_child(G.sweep(PackedVector3Array([from, mid, to]), r, mat, Vector3.ZERO, false, 5))


static func plant_monstera(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 211))
    var pot := _pot(0.165, 0.125, 0.24,
        M.surface("ceramic", {"color": TERRACOTTA, "seed": seed + 1}), seed + 2)
    root.add_child(pot)
    var pivots: Array = []
    var stem_mat := M.surface("solid", {"color": Color(0.16, 0.26, 0.13), "rough": 0.7})
    var leaf_mat := M.surface("leaf", {"kind": "monstera", "color": LEAF_GREEN, "seed": seed + 3})
    var n := int(opts.get("leaves", 7))
    for i in n:
        var a := float(i) / float(n) * TAU + float(seed % 7) * 0.11
        var lean := 0.42 + 0.34 * float((seed + i * 37) % 5) / 5.0
        var up := 0.30 + 0.42 * float((seed + i * 53) % 6) / 6.0 + float(i % 3) * 0.06
        var from := Vector3(cos(a) * 0.05, 0.22, sin(a) * 0.05)
        var to := Vector3(cos(a) * lean * 0.62, 0.22 + up, sin(a) * lean * 0.62)
        var mid: Vector3 = from.lerp(to, 0.5) + Vector3(cos(a) * 0.05, 0.02, sin(a) * 0.05)
        _petiole(root, from, mid, to, 0.0085, stem_mat)
        # 叶子朝外翻：绕自身 Y 转向外侧，再绕 Z 抬头
        var rot := Vector3(-0.25 - 0.3 * float((seed + i * 17) % 4) / 4.0, -a + PI * 0.5, 0.0)
        _leaf(root, pivots, to, rot, 0.30, 0.34, 0.16, 0.07, leaf_mat, i % 2 == 1)
    _add_fx(root, pivots, float(opts.get("amp", 0.05)))
    return root


static func plant_snake(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 221))
    root.add_child(_pot(0.135, 0.115, 0.20,
        M.surface("ceramic", {"color": Color(0.72, 0.72, 0.70), "seed": seed + 1}), seed + 2))
    var pivots: Array = []
    var blade_mat := M.surface("leaf", {"kind": "blade", "color": Color(0.13, 0.28, 0.13),
        "seed": seed + 3})
    var n := int(opts.get("blades", 9))
    for i in n:
        var a := float(i) / float(n) * TAU + float(seed % 5) * 0.2
        var rr := 0.03 + 0.055 * float((seed + i * 29) % 4) / 4.0
        var h := 0.42 + 0.34 * float((seed + i * 41) % 7) / 7.0
        var base := Vector3(cos(a) * rr, 0.185, sin(a) * rr)
        var rot := Vector3(sin(a) * 0.16, -a + PI * 0.5, -cos(a) * 0.16)
        _leaf(root, pivots, base, rot, 0.075, h, -0.05, 0.012, blade_mat, i % 3 == 0)
    _add_fx(root, pivots, float(opts.get("amp", 0.022)))
    return root


static func plant_broadleaf(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 231))
    root.add_child(_pot(0.155, 0.120, 0.23,
        M.surface("ceramic", {"color": Color(0.30, 0.32, 0.30), "seed": seed + 1}), seed + 2))
    var pivots: Array = []
    var trunk_mat := M.surface("veneer", {"tone": Color(0.24, 0.19, 0.13), "seed": seed + 3})
    var leaf_mat := M.surface("leaf", {"kind": "broad", "color": Color(0.08, 0.24, 0.10),
        "seed": seed + 4})
    var n := int(opts.get("leaves", 13))
    # Preserve the original lower S curve, then grow its visible upper stem
    # far enough to support the highest original branch. No branch above a
    # trunk that ends at .70m.
    var trunk := PackedVector3Array([Vector3(0, 0.20, 0), Vector3(0.025, 0.44, 0.01),
        Vector3(-0.015, 0.70, 0.0)])
    # Taper the wooden stem toward its growing tip instead of extending a
    # uniform thick stake through the leaves.
    var radii := PackedFloat32Array([0.024,0.020,0.015])
    var top := maxf(0.70, 0.30 + 0.62 * float(maxi(n-1,0))/float(maxi(n,1)) + 0.032)
    if top > 0.701:
        trunk.append(Vector3(0.012,top,-0.008))
        radii.append(0.009)
    var tree := _plant_tube(trunk, 0.024, 8, Vector3.BACK, trunk_mat, true, "broadleaf", radii)
    tree.name = "BroadleafTrunk"
    root.add_child(tree)
    var petiole_mat := M.surface("solid", {"color": Color(0.18, 0.24, 0.14), "rough": 0.7})
    for i in n:
        var t := float(i) / float(n)
        var a := float(i) * 2.399 + float(seed % 9) * 0.3     # 黄金角排叶，不会叠成一排
        var y := 0.30 + t * 0.62
        # Sample the very same trunk curve the native mesh uses; enter
        # its solid circumference before branching out to the old tip.
        var radius_here := _trunk_radius_at_height(trunk,radii,y)
        var embed := clampf(radius_here*cos(PI/8.0)-0.0065,0.0,0.010)
        var stem := _trunk_at_height(trunk,y) + Vector3(cos(a)*embed,0,sin(a)*embed)
        var tip := Vector3(cos(a) * (0.16 + 0.12 * t), y + 0.10 - 0.14 * t,
            sin(a) * (0.16 + 0.12 * t))
        var axis := Vector3(stem.z-tip.z,0,tip.x-stem.x).normalized()
        var branch := _plant_tube(PackedVector3Array([stem,stem.lerp(tip,0.5)+Vector3(0,0.035,0),tip]),
            0.006,5,axis,petiole_mat,false,"broadleaf")
        branch.name = "BroadleafStem" + str(i)
        root.add_child(branch)
        _leaf(root, pivots, tip, Vector3(-0.35 - 0.35 * t, -a + PI * 0.5, 0.2 * (i % 3 - 1)),
            0.13, 0.20, 0.10, 0.05, leaf_mat, i % 2 == 1)
    _add_fx(root, pivots, float(opts.get("amp", 0.04)))
    return root



static func _trunk_at_height(path: PackedVector3Array, y: float) -> Vector3:
    for i in range(1,path.size()):
        if y <= path[i].y:
            return path[i-1].lerp(path[i],clampf((y-path[i-1].y)/(path[i].y-path[i-1].y),0.0,1.0))
    return path[-1]


static func _trunk_radius_at_height(path: PackedVector3Array, radii: PackedFloat32Array, y: float) -> float:
    for i in range(1,path.size()):
        if y<=path[i].y:
            return lerpf(radii[i-1],radii[i],clampf((y-path[i-1].y)/(path[i].y-path[i-1].y),0.0,1.0))
    return radii[-1]


## 垂吊绿植：三根吊绳 + 盆 + 下垂的藤（藤上的小叶往下长）
static func plant_hanging(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 241))
    var drop := float(opts.get("drop", 0.20))
    var rope_mat := M.surface("fabric", {"color": Color(0.42, 0.36, 0.26), "seed": seed + 1,
        "thread": 18})
    # The glazed lip is at r=.135, y=-drop. Bury the three suspension
    # ends in its solid rounded edge, instead of leaving them in the cavity.
    var ring_r := 0.132
    for i in 3:
        var a := float(i) / 3.0 * TAU
        var rope := _hanging_tube(PackedVector3Array([Vector3(0, 0, 0),
            Vector3(cos(a) * ring_r * 0.7, -drop * 0.55, sin(a) * ring_r * 0.7),
            Vector3(cos(a) * ring_r, -drop + 0.0015, sin(a) * ring_r)]),
            0.0045, 6, Vector3(-sin(a),0,cos(a)), rope_mat, false)
        rope.name = "HangingRope" + str(i)
        root.add_child(rope)
    var pot := _pot(0.135, 0.105, 0.15,
        M.surface("ceramic", {"color": Color(0.78, 0.76, 0.70), "seed": seed + 2}), seed + 3)
    pot.position = Vector3(0, -drop - 0.15, 0)
    root.add_child(pot)
    var pivots: Array = []
    var leaf_mat := M.surface("leaf", {"kind": "broad", "color": Color(0.12, 0.30, 0.14),
        "seed": seed + 4})
    var vine_mat := M.surface("solid", {"color": Color(0.16, 0.26, 0.14), "rough": 0.75})
    var vines := int(opts.get("vines", 6))
    for i in vines:
        var a := float(i) / float(vines) * TAU + 0.3
        var x := cos(a) * 0.12
        var z := sin(a) * 0.12
        var y0 := -drop - 0.14
        var fall := 0.24 + 0.34 * float((seed + i * 43) % 5) / 5.0
        # Preserve all three falling-stem points, extending their roots
        # through the actual soil and over (not through) the pot's top edge.
        var soil_root := Vector3(cos(a) * 0.087, -drop - 0.017, sin(a) * 0.087)
        var drape := Vector3(cos(a) * 0.139, -drop + 0.012, sin(a) * 0.139)
        var from := Vector3(x, y0, z)
        var mid := Vector3(x * 1.25, y0 - fall * 0.45, z * 1.25)
        var tip := Vector3(x * 1.05, y0 - fall, z * 1.05)
        var vine := _hanging_tube(PackedVector3Array([soil_root, drape, from, mid, tip]),
            0.004, 5, Vector3(-sin(a),0,cos(a)), vine_mat, true)
        vine.name = "HangingVine" + str(i)
        root.add_child(vine)
        # Follow the same piecewise stem the mesh builder actually sweeps.
        # The leaf hinge stays fixed there during the local wind rotation.
        for k in 4:
            var t := 0.18 + float(k) * 0.22
            var lp := from.lerp(mid, t / 0.45) if t <= 0.45 else mid.lerp(tip, (t - 0.45) / 0.55)
            var leaf := _leaf(root, pivots, lp, Vector3(PI - 0.25 * float(k % 3), -a, 0.4 * (k % 2)),
                0.055, 0.075, 0.06, 0.03, leaf_mat, k % 2 == 1)
            leaf.name = "HangingLeaf%d_%d" % [i,k]
            # Inner leaves retain their subdivisions; their narrow visible
            # petiole starts at the vine, not four millimeters behind it.
            leaf.get_child(0).position.z = 0.0
    _add_fx(root, pivots, float(opts.get("amp", 0.03)))
    return root


## The hanging ropes and vines all lie in an authored radial plane. Use its
## fixed normal for each ring to avoid frame flips at the bends and close the
## circular cross-section (the legacy open sweep left one side missing).
static func _hanging_tube(path: PackedVector3Array, radius: float, sides: int,
        axis: Vector3, mat: Material, tip_cap: bool) -> MeshInstance3D:
    return _plant_tube(path,radius,sides,axis,mat,tip_cap,"hanging")


static func _plant_tube(path: PackedVector3Array, radius: float, sides: int,
        axis: Vector3, mat: Material, tip_cap: bool, label: String,
        profile := PackedFloat32Array()) -> MeshInstance3D:
    var rings: Array[PackedVector3Array] = []
    var normals: Array[PackedVector3Array] = []
    var distances := PackedFloat32Array([0.0])
    for i in path.size():
        var before := path[maxi(0,i-1)]
        var after := path[mini(path.size()-1,i+1)]
        var tangent := (after-before).normalized()
        # For a planar hanging vine the axis already is perpendicular.
        # Project the frame into the normal plane for a spatial main stem.
        var side := (axis - tangent * axis.dot(tangent)).normalized()
        if side.length_squared()<0.000001:
            var ref := Vector3.RIGHT if absf(tangent.x)<.9 else Vector3.UP
            side = (ref - tangent * ref.dot(tangent)).normalized()
        var right := side.cross(tangent).normalized()
        var ring:=PackedVector3Array()
        var ns:=PackedVector3Array()
        var current_radius:=radius if profile.is_empty() else profile[i]
        var slope:=0.0
        if not profile.is_empty():
            slope=(profile[mini(path.size()-1,i+1)]-profile[maxi(0,i-1)])/maxf(after.distance_to(before),0.00001)
        for j in sides:
            var angle:=TAU*float(j)/float(sides)
            var radial:=right*cos(angle)+side*sin(angle)
            var n:=(radial-tangent*slope).normalized()
            ns.append(n);ring.append(path[i]+radial*current_radius)
        rings.append(ring);normals.append(ns)
        if i>0:distances.append(distances[i-1]+path[i].distance_to(path[i-1])/(TAU*radius))
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(path.size()-1):
        for j in sides:
            var k:=(j+1)%sides
            var u0:=float(j)/float(sides);var u1:=float(j+1)/float(sides)
            var v0:=distances[i];var v1:=distances[i+1]
            _tube_tri(st,[rings[i][j],rings[i+1][j],rings[i+1][k]],
                [normals[i][j],normals[i+1][j],normals[i+1][k]],
                [Vector2(u0,v0),Vector2(u0,v1),Vector2(u1,v1)])
            _tube_tri(st,[rings[i][j],rings[i+1][k],rings[i][k]],
                [normals[i][j],normals[i+1][k],normals[i][k]],
                [Vector2(u0,v0),Vector2(u1,v1),Vector2(u1,v0)])
    if tip_cap:
        var last:=path.size()-1
        var tangent:=(path[last]-path[last-1]).normalized()
        for j in sides:
            var k:=(j+1)%sides
            var a:=TAU*float(j)/float(sides);var b:=TAU*float(k)/float(sides)
            _tube_tri(st,[path[last],rings[last][j],rings[last][k]],
                [tangent,tangent,tangent],[Vector2(.5,.5),Vector2(.5,.5)+Vector2(cos(a),sin(a))*.5,
                    Vector2(.5,.5)+Vector2(cos(b),sin(b))*.5])
    var item:=G.node(st.commit(),mat)
    item.set_meta(label+"_radial_sides",sides)
    item.set_meta(label+"_tip_cap",tip_cap)
    return item


static func _tube_tri(st:SurfaceTool, p:Array,n:Array,uv:Array)->void:
    var outward:float=(p[2]-p[0]).cross(p[1]-p[0]).dot(n[0]+n[1]+n[2])
    # This local fixture's tube ordering is stable; retain the normal and
    # texture pairing even if a reversed tangent would require a swap.
    for i:int in ([0,1,2] if outward>0 else [0,2,1]):
        st.set_normal(n[i]);st.set_uv(uv[i]);st.add_vertex(p[i])


## 枯死的盆栽：黄叶 + 光杆 + 地上掉落的叶子（这屋没人住的读数点）
static func plant_dead(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 251))
    var dusty := M.surface("ceramic", {"color": Color(0.40, 0.33, 0.27), "seed": seed + 1})
    root.add_child(_pot(0.135, 0.110, 0.19, dusty, seed + 2))
    var pivots: Array = []
    var twig_mat := M.surface("solid", {"color": Color(0.30, 0.25, 0.18), "rough": 0.85})
    var dead_mat := M.surface("leaf", {"kind": "dead", "color": LEAF_DEAD, "seed": seed + 3})
    for i in 5:
        var a := float(i) / 5.0 * TAU + 0.4
        var lean := 0.16 + 0.12 * float((seed + i * 31) % 4) / 4.0
        var up := 0.26 + 0.28 * float((seed + i * 19) % 5) / 5.0
        var tip := Vector3(cos(a) * lean, 0.18 + up, sin(a) * lean)
        root.add_child(G.sweep(PackedVector3Array([Vector3(cos(a) * 0.03, 0.17, sin(a) * 0.03),
            Vector3(cos(a) * lean * 0.5, 0.17 + up * 0.55, sin(a) * lean * 0.5), tip]),
            0.005, twig_mat, Vector3.ZERO, false, 4))
        if i < 3:
            _leaf(root, pivots, tip, Vector3(0.9 + 0.4 * float(i), -a + PI * 0.5, 0.2),
                0.09, 0.13, 0.16, 0.05, dead_mat, i % 2 == 1)
    # 地上掉落的三片：贴着地面、随机朝向、不参与风
    for i in 3:
        var a := float(i) * 1.9 + 0.6
        var flat := _leaf(root, [], Vector3(cos(a) * 0.26, 0.006, sin(a) * 0.26),
            Vector3(-PI * 0.5 + 0.06 * float(i), a, 0.0), 0.085, 0.12, 0.02, 0.03,
            dead_mat, i % 2 == 1)
        flat.set_meta("fallen", true)
    _add_fx(root, pivots, float(opts.get("amp", 0.02)))
    return root


static func _add_fx(root: Node3D, pivots: Array, amp: float) -> void:
    var fx := Fx.new()
    fx.name = "PlantFx"
    fx.pivots = pivots
    fx.amp = amp
    root.add_child(fx)


## 供实验场与回归读：这株的摆动累计量
static func plant_fx(n: Node) -> Node:
    if n.name == "PlantFx":
        return n
    for c in n.get_children():
        var r := plant_fx(c)
        if r != null:
            return r
    return null
