extends RefCounted
## 类四合院成品：影壁、抱鼓石、红灯笼、月亮门、一段屋檐、石桌凳、荷花缸、
## 格栅门、红漆廊柱、石板路、水井、一丛竹子、香炉。
##
## 这一场的"精细"重点是**砖、瓦、木漆与纸纱**：
## - 瓦面/铺地/砖墙全用 props_tex 第二批那几张（roof_tile / flagstone / brick），
##   它们的缝与缺角是算出来的，所以一块瓦贴上去不会像"一整张图摊平"；
## - 月亮门那一圈砖是**沿圆实例化**的每块自己转身 —— 朝向写在实例变换里，
##   不能写在 MultiMesh 节点上（那会把"沿圆排开"的位置一起转走，电视台那批踩过）；
## - 灯笼是这一场唯一真发光的件：红纱身 lathe 出来 + 里面一盏暖光 + 一阵轻摆（借植物的风件）。
##
## 一条边界：月亮门与格栅门**都不做可开合**，也不挂碰撞。
## 开合门归 `door.gd` 那套（踹/推/锁/破），院墙本体归 `level_builder`；
## 素材层在这里只负责"这个洞口长什么样"。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const PlantFxScript = preload("res://scripts/props/prop_plant_fx.gd")

const BRICK_GREY := Color(0.42, 0.40, 0.37)
const STONE_GREY := Color(0.56, 0.55, 0.52)
const WOOD_GREEN := Color(0.20, 0.28, 0.24)
const LACQUER_RED := Color(0.44, 0.10, 0.09)
const LANTERN_RED := Color(0.72, 0.13, 0.10)
const TILE_DARK := Color(0.24, 0.25, 0.28)
const BAMBOO := Color(0.36, 0.46, 0.22)
const LEAF_GREEN := Color(0.20, 0.38, 0.18)


# ============================================================
#  门口的两件
# ============================================================

## 影壁（照壁）：石基 + 砖砌壁身 + 中心一块雕花 + 顶上压一道瓦檐
static func screen_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.60))
    var h := float(opts.get("h", 2.90))
    var seed := int(opts.get("seed", 2801))
    var brick := M.surface("brick", {"color": BRICK_GREY, "mortar": Color(0.60, 0.58, 0.54),
        "seed": seed + 1, "rows": 10, "uv": Vector3(3, 3, 1)})
    var stone := M.surface("flagstone", {"color": STONE_GREY, "color2": STONE_GREY.darkened(0.10),
        "joint": Color(0.30, 0.29, 0.27), "cells": 3, "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.10, 0.30, 0.52)), stone, Vector3(0, 0.15, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w, h - 0.72, 0.36)), brick, Vector3(0, 0.30 + (h - 0.72) * 0.5, 0)))
    # 中心那块雕花：白石框 + 里面一块浅浮雕（用 marble 的纹路当"雕"）
    var cy := 0.30 + (h - 0.72) * 0.52
    root.add_child(G.node(G.mesh_box(Vector3(1.10, 0.92, 0.04)),
        M.surface("marble", {"color": Color(0.78, 0.77, 0.73), "vein": Color(0.50, 0.49, 0.46),
            "seed": seed + 3}), Vector3(0, cy, 0.19)))
    root.add_child(G.frame_bars(1.22, 1.04, 0.06, 0.06, stone, Vector3(0, cy, 0.20)))
    for i in 3:
        root.add_child(G.node(G.mesh_box(Vector3(0.72 - float(i) * 0.18, 0.05, 0.03)),
            M.surface("marble", {"color": Color(0.70, 0.69, 0.65),
                "vein": Color(0.46, 0.45, 0.43), "seed": seed + 4}),
            Vector3(0, cy + 0.20 - float(i) * 0.20, 0.215)))
    # 顶上的瓦檐：一层斜板 + 一排滴水瓦（实例化，每片自己转身）
    var cap := G.node(G.mesh_box(Vector3(w + 0.30, 0.10, 0.60)),
        M.surface("roof_tile", {"color": TILE_DARK, "seed": seed + 5, "cols": 12}),
        Vector3(0, h - 0.34, 0.02))
    cap.rotation.x = -0.10
    root.add_child(cap)
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.34, 0.07, 0.66)), stone,
        Vector3(0, h - 0.24, 0.02)))
    var drips: Array = []
    var n := int((w + 0.30) / 0.16)
    for i in n:
        drips.append(Transform3D(Basis.IDENTITY,
            Vector3(-(w + 0.30) * 0.5 + (float(i) + 0.5) * (w + 0.30) / float(n),
                h - 0.40, 0.32)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.10, 0.14, 0.05)),
        M.surface("roof_tile", {"color": TILE_DARK.lightened(0.06), "seed": seed + 6, "cols": 3}),
        drips))
    return root


## 抱鼓石：方座 + 一层枭线 + 一面立鼓 + 鼓顶一只小圆兽
static func stone_drum(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2821))
    var stone := M.surface("marble", {"color": STONE_GREY, "vein": Color(0.42, 0.42, 0.44),
        "seed": seed + 1, "uv": Vector3(2, 2, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(0.46, 0.20, 0.30)), stone, Vector3(0, 0.10, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.50, 0.05, 0.34)), stone, Vector3(0, 0.225, 0)))
    # 鼓：一只扁圆柱立着（轴沿 Z）
    root.add_child(G.node(G.mesh_cyl(0.20, 0.10, 18), stone, Vector3(0, 0.46, 0),
        Vector3(PI * 0.5, 0, 0)))
    var rim := G.node(G.mesh_torus(0.20, 0.022, 18), stone, Vector3(0, 0.46, 0.055))
    rim.rotation.x = PI * 0.5      # 朝 +Z 的圈要转：不转它就是躺在地上的一圈
    root.add_child(rim)
    root.add_child(G.node(G.mesh_cyl(0.055, 0.030, 14), stone, Vector3(0, 0.46, 0.075),
        Vector3(PI * 0.5, 0, 0)))
    # 鼓顶的小兽：一个身 + 一个头 + 两只耳，不追求"像什么"，要的是那个剪影
    var top := Node3D.new()
    top.position = Vector3(0, 0.66, 0)
    root.add_child(top)
    top.add_child(G.rounded_box(Vector3(0.16, 0.09, 0.10), 4.0, stone, Vector3.ZERO, 8))
    top.add_child(G.node(G.mesh_sphere(0.055, 12), stone, Vector3(0.07, 0.045, 0)))
    for sz in [-1.0, 1.0]:
        top.add_child(G.node(G.mesh_box(Vector3(0.020, 0.045, 0.012)), stone,
            Vector3(0.075, 0.095, sz * 0.026)))
    return root


# ============================================================
#  门与廊
# ============================================================

## 月亮门：两侧砖墩 + 一圈沿圆转身的砖 + 一道门槛（整件不挂碰撞，见文件头那条边界）
static func moon_gate(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var r := float(opts.get("r", 1.05))
    var cy := float(opts.get("cy", 1.28))
    var seed := int(opts.get("seed", 2841))
    var brick := M.surface("brick", {"color": BRICK_GREY, "mortar": Color(0.58, 0.56, 0.52),
        "seed": seed + 1, "rows": 8, "uv": Vector3(2, 2, 1)})
    var stone := M.surface("flagstone", {"color": STONE_GREY, "color2": STONE_GREY.darkened(0.08),
        "joint": Color(0.32, 0.31, 0.29), "cells": 2, "seed": seed + 2})
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.34, cy, 0.42)), brick,
            Vector3(sx * (r + 0.15), cy * 0.5, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(0.42, 0.08, 0.50)), stone,
            Vector3(sx * (r + 0.15), cy + 0.04, 0)))
    # 一圈砖：每块绕 Z 转到切线方向，位置与朝向一起写进实例变换
    var blocks: Array = []
    var n := 22
    for i in n:
        var a := float(i) / float(n) * TAU
        var b := Basis(Vector3(0, 0, 1), a + PI * 0.5)
        blocks.append(Transform3D(b, Vector3(cos(a) * r, cy + sin(a) * r, 0)))
    root.add_child(G.multi(G.mesh_box(Vector3(TAU * r / float(n) * 1.10, 0.24, 0.40)),
        brick, blocks))
    root.add_child(G.node(G.mesh_box(Vector3(r * 1.60, 0.06, 0.44)), stone,
        Vector3(0, 0.03, 0)))
    return root


## 一段屋檐：椽子一排（实例化）+ 望板 + 斜瓦面 + 檐口滴水
static func roof_eave(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 3.00))
    var seed := int(opts.get("seed", 2861))
    var wood := M.surface("wood", {"tone": Color(0.30, 0.18, 0.12), "seed": seed + 1,
        "planks": 2, "uv": Vector3(1, 1, 4)})
    var tile := M.surface("roof_tile", {"color": TILE_DARK, "seed": seed + 2, "cols": 14,
        "uv": Vector3(6, 2, 1)})
    # 椽子：等距一排，头端伸出檐口
    var rafters: Array = []
    var n := int(w / 0.26)
    for i in n:
        rafters.append(Transform3D(Basis.IDENTITY,
            Vector3(-w * 0.5 + (float(i) + 0.5) * w / float(n), -0.10, 0.30)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.09, 0.12, 1.00)), wood, rafters))
    # 望板压在椽子上，瓦面再斜着压住望板
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.035, 0.94)),
        M.surface("veneer", {"tone": Color(0.26, 0.17, 0.12), "seed": seed + 3}),
        Vector3(0, -0.02, 0.28)))
    var slope := G.node(G.mesh_box(Vector3(w + 0.10, 0.05, 1.06)), tile, Vector3(0, 0.10, 0.26))
    slope.rotation.x = -0.30
    root.add_child(slope)
    # 檐口：一道勾头滴瓦 + 一条瓦当线（点阵给不了瓦当花纹，用一排小圆面）
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.14, 0.06, 0.10)),
        M.surface("roof_tile", {"color": TILE_DARK.lightened(0.05), "seed": seed + 4, "cols": 4}),
        Vector3(0, -0.06, 0.80)))
    var caps: Array = []
    for i in int(w / 0.20):
        caps.append(Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5),
            Vector3(-w * 0.5 + (float(i) + 0.5) * w / float(int(w / 0.20)), -0.06, 0.855)))
    root.add_child(G.multi(G.mesh_cyl(0.055, 0.020, 10),
        M.surface("metal", {"color": Color(0.30, 0.32, 0.34), "seed": seed + 5}), caps))
    return root


## 红漆廊柱：石柱础 + 红漆柱身 + 柱头 + 两侧雀替
static func courtyard_pillar(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 2.95))
    var seed := int(opts.get("seed", 2881))
    var stone := M.surface("flagstone", {"color": STONE_GREY, "color2": STONE_GREY.darkened(0.08),
        "joint": Color(0.32, 0.31, 0.29), "cells": 2, "seed": seed + 1})
    var lac := M.surface("wood", {"tone": LACQUER_RED, "seed": seed + 2, "planks": 2,
        "uv": Vector3(2, 4, 2)})
    root.add_child(G.node(G.mesh_cyl(0.20, 0.16, 14), stone, Vector3(0, 0.08, 0)))
    root.add_child(G.node(G.mesh_cyl(0.17, 0.10, 14), stone, Vector3(0, 0.20, 0)))
    root.add_child(G.node(G.mesh_cyl(0.135, h - 0.44, 16), lac, Vector3(0, 0.25 + (h - 0.44) * 0.5, 0)))
    root.add_child(G.node(G.mesh_cyl(0.155, 0.075, 16),
        M.surface("wood", {"tone": LACQUER_RED.darkened(0.30), "seed": seed + 3, "planks": 2}),
        Vector3(0, h - 0.16, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.10, 0.30)), stone, Vector3(0, h - 0.05, 0)))
    # 雀替：柱头下面两块斜撑（木作最有辨识度的那一小块）
    for sx in [-1.0, 1.0]:
        var b := G.node(G.mesh_box(Vector3(0.34, 0.06, 0.10)), lac,
            Vector3(sx * 0.24, h - 0.36, 0))
        b.rotation.z = sx * 0.62
        root.add_child(b)
        root.add_child(G.node(G.mesh_box(Vector3(0.10, 0.26, 0.10)), lac,
            Vector3(sx * 0.18, h - 0.44, 0)))
    return root


## 格栅门两扇：木框 + 直格 + 中心一组菱花 + 门环（不做开合，见文件头）
static func lattice_door(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.30))
    var h := float(opts.get("h", 2.08))
    var seed := int(opts.get("seed", 2901))
    var wood := M.surface("wood", {"tone": WOOD_GREEN, "seed": seed + 1, "planks": 2,
        "uv": Vector3(2, 3, 1)})
    var half := w * 0.5 - 0.01
    for sx in [-1.0, 1.0]:
        var leaf := Node3D.new()
        # 锚点是 floor：门必须从 0 往上长，而 frame_bars / lattice 都是**以自身中心**铺的，
        # 所以整扇抬到 h*0.5（原来忘了抬，整扇门下半截在地下）
        leaf.position = Vector3(sx * (w * 0.25), h * 0.5, 0)
        root.add_child(leaf)
        leaf.add_child(G.frame_bars(half, h, 0.075, 0.065, wood, Vector3(0, 0, 0)))
        leaf.add_child(G.lattice(half - 0.14, h - 0.20, 4, 7, 0.026, 0.024, wood,
            Vector3(0, 0, 0)))
        # 中心菱花：一小片转了 45° 的格
        var med := G.lattice(half * 0.52, half * 0.52, 3, 3, 0.024, 0.022,
            M.surface("wood", {"tone": WOOD_GREEN.lightened(0.08), "seed": seed + 2,
                "planks": 2}), Vector3(0, 0.10, 0.012))
        med.rotation.z = PI * 0.25
        leaf.add_child(med)
        # 门环：一个铜圈 + 一个底座
        leaf.add_child(G.node(G.mesh_cyl(0.030, 0.012, 12),
            M.surface("metal", {"color": Color(0.58, 0.44, 0.22), "seed": seed + 3}),
            Vector3(sx * half * 0.30, -0.10, 0.045), Vector3(PI * 0.5, 0, 0)))
        var ring := G.node(G.mesh_torus(0.048, 0.008, 12),
            M.surface("metal", {"color": Color(0.62, 0.48, 0.24), "seed": seed + 4}),
            Vector3(sx * half * 0.30, -0.14, 0.052))
        ring.rotation.x = PI * 0.5
        leaf.add_child(ring)
    # 中缝那道门闩座
    root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.30, 0.09)), wood,
        Vector3(0, h * 0.5 - 0.10, 0.05)))
    return root


# ============================================================
#  院里的东西
# ============================================================

## 石桌 + 两只鼓凳：整块石头的分量感靠"厚"和"枭线"，不是靠雕花
static func stone_table_set(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2921))
    var stone := M.surface("marble", {"color": STONE_GREY, "vein": Color(0.44, 0.44, 0.46),
        "seed": seed + 1, "uv": Vector3(2, 1, 2)})
    root.add_child(G.node(G.mesh_cyl(0.60, 0.075, 20), stone, Vector3(0, 0.72, 0)))
    root.add_child(G.node(G.mesh_cyl(0.54, 0.05, 20), stone, Vector3(0, 0.66, 0)))
    root.add_child(G.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.16, 0.0),
        Vector2(0.14, 0.10), Vector2(0.11, 0.30), Vector2(0.15, 0.52),
        Vector2(0.20, 0.60), Vector2(0.19, 0.64), Vector2(0.0, 0.64)]), 16, stone,
        Vector3(0, 0.04, 0)))
    for sx in [-1.0, 1.0]:
        var stool := Node3D.new()
        stool.position = Vector3(sx * 0.92, 0, 0.10)
        root.add_child(stool)
        stool.add_child(G.node(G.mesh_cyl(0.19, 0.34, 16), stone, Vector3(0, 0.20, 0)))
        stool.add_child(G.node(G.mesh_torus(0.185, 0.022, 16), stone, Vector3(0, 0.30, 0)))
        stool.add_child(G.node(G.mesh_cyl(0.21, 0.045, 16), stone, Vector3(0, 0.39, 0)))
        stool.add_child(G.node(G.mesh_cyl(0.22, 0.030, 16), stone, Vector3(0, 0.015, 0)))
    return root


## 荷花缸：大瓷缸 + 一层水面 + 三片荷叶（兜起来的弯面）+ 一朵荷花
static func lotus_jar(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2941))
    var glaze := M.surface("ceramic", {"color": Color(0.20, 0.30, 0.40), "seed": seed + 1})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.20, 0.0))
    prof.append(Vector2(0.24, 0.05))
    prof.append(Vector2(0.36, 0.22))
    prof.append(Vector2(0.40, 0.44))
    prof.append(Vector2(0.36, 0.66))
    prof.append(Vector2(0.30, 0.76))
    prof.append(Vector2(0.33, 0.80))
    prof.append(Vector2(0.325, 0.83))
    prof.append(Vector2(0.29, 0.80))
    root.add_child(G.lathe(prof, 20, glaze))
    # 水面：低一点、暗一点、粗糙给满 —— 缸里看的是反光不是波纹
    var water := G.node(G.mesh_cyl(0.285, 0.012, 18), M.surface("glass", {
        "tint": Color(0.10, 0.18, 0.20), "clarity": 0.30}), Vector3(0, 0.74, 0))
    root.add_child(water)
    var leaf_mat := M.surface("leaf", {"kind": "broad", "color": LEAF_GREEN,
        "seed": seed + 5})
    for i in 3:
        var a := float(i) / 3.0 * TAU + 0.6
        var pad := G.node(G.curved_quad(0.26, 0.26, 0.30, 0.10, 5), leaf_mat,
            Vector3(cos(a) * 0.13, 0.762 + float(i) * 0.004, sin(a) * 0.13))
        pad.rotation.x = -PI * 0.5
        pad.rotation.z = a
        root.add_child(pad)
    # 一朵荷花：三圈花瓣朝上张开
    var flower := Node3D.new()
    flower.position = Vector3(-0.10, 0.80, -0.09)
    root.add_child(flower)
    var petal_mat := M.surface("leaf", {"kind": "broad",
        "color": Color(0.88, 0.62, 0.68), "seed": seed + 6})
    for ring in 2:
        for i in 5:
            var a2 := float(i) / 5.0 * TAU + float(ring) * 0.63
            var petal := G.node(G.curved_quad(0.075, 0.13, 0.35, 0.16, 4), petal_mat,
                Vector3(cos(a2) * (0.035 + float(ring) * 0.03), 0.03 + float(ring) * 0.035,
                    sin(a2) * (0.035 + float(ring) * 0.03)))
            petal.rotation.y = -a2
            petal.rotation.x = -0.95 + float(ring) * 0.45
            flower.add_child(petal)
    flower.add_child(G.node(G.mesh_cyl(0.016, 0.030, 8),
        M.surface("emissive", {"color": Color(0.90, 0.80, 0.30), "energy": 0.4}),
        Vector3(0, 0.055, 0)))
    return root


## 一丛竹子：五根细竿（实例化）+ 每根几道节 + 三层叶簇（弯面实例化）
static func bamboo_cluster(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2961))
    var cane := M.surface("wood", {"tone": BAMBOO, "seed": seed + 1, "planks": 1,
        "uv": Vector3(1, 6, 1)})
    var node_mat := M.surface("wood", {"tone": BAMBOO.darkened(0.22), "seed": seed + 2,
        "planks": 1})
    var stalks: Array = []
    var spots: Array = []
    var node_bands: Array = []
    for i in 5:
        var a := float(i) / 5.0 * TAU + 0.35
        var rr := 0.16 + float(absi(hash(seed + i * 13)) % 12) / 100.0
        var hh := 2.50 + float(absi(hash(seed + i * 29)) % 55) / 100.0
        var x := cos(a) * rr
        var z := sin(a) * rr
        var lean := Basis(Vector3(1, 0, 0), sin(a) * 0.05) * Basis(Vector3(0, 0, 1), cos(a) * 0.05) \
            * Basis(Vector3(1, 0, 0), Vector3(0, hh, 0), Vector3(0, 0, 1))
        stalks.append(Transform3D(lean, Vector3(x, hh * 0.5, z)))
        spots.append(Vector3(x, 0, z))
        for k in 3:
            node_bands.append(Transform3D(Basis.IDENTITY,
                Vector3(x, 0.42 + float(k) * 0.55, z)))
    root.add_child(G.multi(G.mesh_cyl(0.022, 1.0, 8), cane, stalks))
    # 竹节：一道比竿子略粗的短鼓就够（一圈 torus 是 140 面 ×20 处 = 2800 面，
    # 一件竹子比整条走廊还贵；换成 8 段短圆柱 32 面，20 处 640 面）
    root.add_child(G.multi(G.mesh_cyl(0.028, 0.022, 8), node_mat, node_bands))
    # 叶簇：三层，每层几片朝外张开的弯面（实例化，朝向写在每个实例里）
    var leaves: Array = []
    var leaf_mat := M.surface("leaf", {"color": LEAF_GREEN, "seed": seed + 3})
    for s in spots.size():
        for t in 3:
            for i in 3:
                var a2 := float(i) / 4.0 * TAU + float(t) * 0.7 + float(s)
                var y := 1.85 + float(t) * 0.34
                var b := Basis(Vector3(0, 1, 0), -a2) * Basis(Vector3(1, 0, 0), 0.62)
                leaves.append(Transform3D(b, Vector3(cos(a2) * 0.16 + (spots[s] as Vector3).x,
                    y + sin(float(i) * 1.7) * 0.04, sin(a2) * 0.16 + (spots[s] as Vector3).z)))
    # 叶片 seg=2：一片叶子 8 面就够读（seg 3 是 18 面，一丛竹子多出的 600 面没人看得见）
    var lm := G.multi(G.curved_quad(0.055, 0.30, 0.30, 0.10, 2), leaf_mat, leaves)
    if lm != null:
        root.add_child(lm)
    return root


## 水井：石圈 + 两只立柱 + 顶梁 + 辘 + 一只木桶与半垂的绳
static func well_ring(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2981))
    var stone := M.surface("flagstone", {"color": STONE_GREY, "color2": STONE_GREY.darkened(0.10),
        "joint": Color(0.30, 0.29, 0.27), "cells": 4, "seed": seed + 1})
    var wood := M.surface("wood", {"tone": Color(0.32, 0.22, 0.15), "seed": seed + 2,
        "planks": 2, "uv": Vector3(2, 2, 2)})
    root.add_child(G.node(G.mesh_cyl(0.46, 0.46, 18), stone, Vector3(0, 0.23, 0)))
    root.add_child(G.node(G.mesh_torus(0.46, 0.045, 18), stone, Vector3(0, 0.46, 0)))
    # 井里的黑：一片朝上的暗面，比"真的挖一个洞"便宜且看不出破绽
    root.add_child(G.node(G.mesh_cyl(0.38, 0.010, 16),
        M.surface("solid", {"color": Color(0.03, 0.04, 0.05), "rough": 1.0}),
        Vector3(0, 0.44, 0)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.10, 0.92, 0.10)), wood,
            Vector3(sx * 0.40, 0.92, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.98, 0.09, 0.14)), wood, Vector3(0, 1.42, 0)))
    root.add_child(G.node(G.mesh_cyl(0.055, 0.66, 12), wood, Vector3(0, 1.28, 0),
        Vector3(0, 0, PI * 0.5)))
    root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.16, 0.03)), wood, Vector3(0.30, 1.20, 0)))
    # 绳 + 桶
    root.add_child(G.sweep(PackedVector3Array([Vector3(0.0, 1.26, 0.0),
        Vector3(0.0, 0.90, 0.02), Vector3(0.0, 0.66, 0.0)]),
        0.008, M.surface("solid", {"color": Color(0.66, 0.58, 0.42), "rough": 0.95}),
        Vector3.ZERO, false, 5))
    var bucket := PackedVector2Array()
    bucket.append(Vector2(0.0, 0.0))
    bucket.append(Vector2(0.085, 0.0))
    bucket.append(Vector2(0.105, 0.03))
    bucket.append(Vector2(0.115, 0.14))
    bucket.append(Vector2(0.100, 0.145))
    bucket.append(Vector2(0.090, 0.03))
    bucket.append(Vector2(0.0, 0.026))
    root.add_child(G.lathe(bucket, 12, wood, Vector3(0.0, 0.50, 0.0)))
    var handle := G.node(G.mesh_torus(0.10, 0.007, 12),
        M.surface("metal", {"color": Color(0.30, 0.30, 0.32), "seed": seed + 3}),
        Vector3(0.0, 0.645, 0))
    handle.rotation.y = PI * 0.5
    root.add_child(handle)
    var tag := G.node(G.mesh_quad(0.20, 0.06, true), M.surface("plate", {
        "text": String(opts.get("text", "WELL")), "color": Color(0.14, 0.12, 0.10),
        "accent": Color(0.88, 0.84, 0.72), "size": 128}), Vector3(0, 1.10, 0.075))
    root.add_child(tag)
    return root


## 石板路：五块不规则铺路石（各自转身与缩放）+ 缝里的草绿
static func stone_lane(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.20))
    var seed := int(opts.get("seed", 3001))
    var stone := M.surface("flagstone", {"color": Color(0.50, 0.49, 0.46),
        "color2": Color(0.44, 0.43, 0.41), "joint": Color(0.26, 0.27, 0.22),
        "cells": 4, "seed": seed + 1, "uv": Vector3(2, 1, 2)})
    var unit := G.mesh_box(Vector3(1, 1, 1))
    var slabs: Array = []
    var x := -w * 0.5 + 0.22
    var i := 0
    while x < w * 0.5 - 0.10:
        var lw := 0.30 + float(absi(hash(seed + i * 17)) % 22) / 100.0
        if x + lw * 0.5 > w * 0.5 - 0.02:
            break
        var ld := 0.52 + float(absi(hash(seed + i * 31)) % 26) / 100.0
        var rot := float(absi(hash(seed + i * 53)) % 13 - 6) / 100.0
        slabs.append(Transform3D(
            Basis(Vector3(lw, 0, 0), Vector3(0, 0.045, 0), Vector3(0, 0, ld))
            * Basis(Vector3(0, 1, 0), rot),
            Vector3(x + lw * 0.5, 0.023, float(absi(hash(seed + i * 71)) % 10 - 5) / 130.0)))
        x += lw + 0.055
        i += 1
    root.add_child(G.multi(unit, stone, slabs))
    # 缝里的草：一小撮一小撮，比"整条绿带"像得多
    var tufts: Array = []
    for k in 7:
        tufts.append(Transform3D(Basis(Vector3(0.055, 0, 0), Vector3(0, 0.055, 0),
            Vector3(0, 0, 0.055)),
            Vector3(-w * 0.5 + (float(k) + 0.5) * w / 7.0, 0.030,
                float(absi(hash(seed + k * 97)) % 14 - 7) / 150.0)))
    root.add_child(G.multi(unit, M.surface("solid", {"color": Color(0.20, 0.30, 0.14),
        "rough": 0.95}), tufts))
    return root


## 香炉：三足 + 鼓腹 + 两耳 + 一炉灰 + 三炷香
static func incense_burner(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 3021))
    var bronze := M.surface("metal", {"color": Color(0.42, 0.32, 0.20), "seed": seed + 1,
        "uv": Vector3(2, 2, 2)})
    var body := PackedVector2Array()
    body.append(Vector2(0.0, 0.06))
    body.append(Vector2(0.11, 0.06))
    body.append(Vector2(0.13, 0.10))
    body.append(Vector2(0.155, 0.18))
    body.append(Vector2(0.145, 0.26))
    body.append(Vector2(0.115, 0.30))
    body.append(Vector2(0.125, 0.325))
    body.append(Vector2(0.118, 0.345))
    body.append(Vector2(0.0, 0.340))
    root.add_child(G.lathe(body, 16, bronze))
    for i in 3:
        var a := float(i) / 3.0 * TAU
        root.add_child(G.node(G.mesh_box(Vector3(0.030, 0.070, 0.030)), bronze,
            Vector3(cos(a) * 0.085, 0.030, sin(a) * 0.085)))
    for sx in [-1.0, 1.0]:
        var ear := G.node(G.mesh_torus(0.045, 0.010, 12), bronze, Vector3(sx * 0.155, 0.24, 0))
        ear.rotation.z = PI * 0.5   # 从"躺在 XZ"转到"立在 YZ"，法线沿 X 才像两只耳
        root.add_child(ear)
    root.add_child(G.node(G.mesh_cyl(0.105, 0.014, 14),
        M.surface("solid", {"color": Color(0.62, 0.60, 0.56), "rough": 1.0}),
        Vector3(0, 0.335, 0)))
    for i in 3:
        var stick := G.node(G.mesh_cyl(0.0035, 0.20, 5),
            M.surface("solid", {"color": Color(0.52, 0.30, 0.18), "rough": 0.8}),
            Vector3(-0.02 + float(i) * 0.02, 0.43, 0.01 * float(i - 1)))
        stick.rotation.z = 0.05 * float(i - 1)
        root.add_child(stick)
        root.add_child(G.node(G.mesh_sphere(0.004, 6),
            M.surface("emissive", {"color": Color(1.0, 0.42, 0.12), "energy": 2.2}),
            Vector3(-0.02 + float(i) * 0.02, 0.53, 0.01 * float(i - 1))))
    return root


## 红灯笼：上下木盖 + 鼓起的红纱身 + 金边 + 穗子 + 一盏暖光，借植物的风件轻摆
static func lantern_red(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 3041))
    var wood := M.surface("wood", {"tone": Color(0.34, 0.20, 0.12), "seed": seed + 1,
        "planks": 1})
    var gold := M.surface("metal", {"color": Color(0.66, 0.52, 0.22), "seed": seed + 2})
    # 挂点在最上面（ceiling 锚点：整件必须往 -Y 长，穿进天花板的那种摆法一眼就假）。
    # 第一版我把灯笼"往上"建了，结果最高点在挂点之上 0.42m —— 是回归的锚点断言抓出来的。
    root.add_child(G.node(G.mesh_cyl(0.006, 0.14, 6),
        M.surface("solid", {"color": Color(0.30, 0.22, 0.14), "rough": 0.8}),
        Vector3(0, -0.07, 0)))
    var body := Node3D.new()
    body.name = "Sway"
    body.position = Vector3(0, -0.14, 0)
    body.set_meta("base_z", 0.0)
    body.set_meta("base_x", 0.0)
    root.add_child(body)
    # 上木口（绳结到这里）
    body.add_child(G.node(G.mesh_cyl(0.075, 0.030, 14), wood, Vector3(0, -0.015, 0)))
    # 纱身：剖面自下而上写，然后整体往下摆 —— 占 body-local -0.42..-0.02
    var shell := PackedVector2Array()
    shell.append(Vector2(0.0, -0.02))
    shell.append(Vector2(0.070, -0.02))
    shell.append(Vector2(0.135, 0.06))
    shell.append(Vector2(0.155, 0.17))
    shell.append(Vector2(0.135, 0.28))
    shell.append(Vector2(0.070, 0.36))
    shell.append(Vector2(0.0, 0.38))
    var shade := G.lathe(shell, 16, M.surface("fabric", {"color": LANTERN_RED, "seed": seed + 3,
        "thread": 44, "uv": Vector3(3, 2, 1)}), Vector3(0, -0.40, 0))
    body.add_child(shade)
    # 三道金箍：TorusMesh 本来就躺在 XZ，围着一根竖轴不需要再转
    for rr in [[-0.08, 0.118], [-0.21, 0.155], [-0.34, 0.118]]:
        body.add_child(G.node(G.mesh_torus(float(rr[1]), 0.005, 16), gold,
            Vector3(0, float(rr[0]), 0)))
    # 下木口 + 穗子
    body.add_child(G.node(G.mesh_cyl(0.070, 0.028, 14), wood, Vector3(0, -0.435, 0)))
    body.add_child(G.node(G.mesh_cyl(0.004, 0.080, 5), gold, Vector3(0, -0.49, 0)))
    var tassels: Array = []
    for i in 8:
        var a := float(i) / 8.0 * TAU
        tassels.append(Transform3D(Basis(Vector3(0.012, 0, 0), Vector3(0, 0.10, 0),
            Vector3(0, 0, 0.012)), Vector3(cos(a) * 0.014, -0.56, sin(a) * 0.014)))
    body.add_child(G.multi(G.mesh_box(Vector3(1, 1, 1)),
        M.surface("solid", {"color": Color(0.86, 0.66, 0.20), "rough": 0.7}), tassels))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(1.0, 0.62, 0.42)
    light.light_energy = 0.85
    light.omni_range = 4.2
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    body.add_child(light)
    light.position = Vector3(0, -0.22, 0)
    body.add_child(G.node(G.mesh_sphere(0.030, 10),
        M.surface("bulb", {"on": true, "glow": Color(1.0, 0.70, 0.40)}),
        Vector3(0, -0.22, 0)))
    var fx := PlantFxScript.new()
    fx.name = "PlantFx"
    fx.pivots = [body]
    fx.amp = 0.030
    fx.speed = 0.75
    root.add_child(fx)
    return root
