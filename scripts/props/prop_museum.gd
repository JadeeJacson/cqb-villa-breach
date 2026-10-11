extends RefCounted
## 博物馆成品：落地玻璃展柜、展台雕塑、鎏金大画、围栏金链、展品说明牌、触控导览台、
## 大理石半身像、轨道射灯、展厅长凳、玻璃罩展台、双耳陶瓶、地面镶嵌展板、活动展墙。
##
## 这一场的"精细"重点是**展厅的光与物**：
## - 展柜的玻璃是**真可碎**的（复用 prop_glass 的 GlassFx：碎完碰撞层归 0，手能伸进去）；
## - 石材一律 marble/陶瓷 lathe 出壁厚与唇口，雕塑用超椭球叠两三块，不是一根柱子顶个球；
## - 挂画复用 `prop_wall._framed()` 的斜接线脚框（鎏金那档），说明牌与编号走点阵 plate。
##
## 一条边界：**射灯轨道一件只挂一盏光**。三盏头三盏光会把展厅的实时灯数推到
## `light_budget.gd` 的限流线上（玩家走到哪都掉帧），所以三个灯头里只有中间那盏带光源，
## 另外两盏是自发光网格 —— 看着一样亮，账差三倍。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Wall = preload("res://scripts/props/prop_wall.gd")
const Glass = preload("res://scripts/props/prop_glass.gd")
const GlassFx = preload("res://scripts/props/prop_glass_fx.gd")

const MARBLE := Color(0.84, 0.83, 0.80)
const BRONZE := Color(0.36, 0.28, 0.16)
const STEEL_DARK := Color(0.20, 0.21, 0.23)
const FABRIC_GREY := Color(0.30, 0.30, 0.33)
const TERRA := Color(0.52, 0.30, 0.20)
const GLASS_TINT := Color(0.70, 0.83, 0.87)


# ============================================================
#  展柜与展台
# ============================================================

## 落地玻璃展柜：石座 + 钢框四柱 + 三面玻璃 + 前面那块可碎 + 柜内一件展品
static func display_vitrine(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.20))
    var h := float(opts.get("h", 1.85))
    var d := float(opts.get("d", 0.80))
    var seed := int(opts.get("seed", 2001))
    var stone := M.surface("marble", {"color": MARBLE.darkened(0.22),
        "vein": Color(0.36, 0.36, 0.40), "seed": seed + 1, "uv": Vector3(2, 2, 1)})
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2})
    var glass_mat := M.surface("glass", {"tint": GLASS_TINT, "clarity": 0.11})
    var base_h := 0.34
    var pane_h := h - base_h - 0.10
    var cy := base_h + pane_h * 0.5
    root.add_child(G.node(G.mesh_box(Vector3(w, base_h, d)), stone, Vector3(0, base_h * 0.5, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.05, 0.04, d + 0.05)), stone,
        Vector3(0, base_h + 0.02, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.03, 0.06, d + 0.03)), steel,
        Vector3(0, h - 0.03, 0)))
    # 四根钢柱：玻璃是夹在柱间的一片，不是"贴在外面的膜"
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            root.add_child(G.node(G.mesh_box(Vector3(0.04, pane_h, 0.04)), steel,
                Vector3(sx * (w * 0.5 - 0.02), cy, sz * (d * 0.5 - 0.02))))
    # 背板是布的（展厅里展柜背面从来不镶玻璃）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, pane_h - 0.04, 0.02)),
        M.surface("fabric", {"color": FABRIC_GREY, "seed": seed + 3, "thread": 34}),
        Vector3(0, cy, -d * 0.5 + 0.03)))
    for sx in [-1.0, 1.0]:
        var side := G.node(G.mesh_quad(d - 0.08, pane_h - 0.04, true), glass_mat,
            Vector3(sx * (w * 0.5 - 0.022), cy, 0))
        side.rotation.y = sx * PI * 0.5
        root.add_child(side)
    var front := G.node(G.mesh_quad(w - 0.08, pane_h - 0.04, true), glass_mat,
        Vector3(0, cy, d * 0.5 - 0.022))
    root.add_child(front)
    var remnant := Glass._broken_remnant(w - 0.08, pane_h - 0.04, GLASS_TINT)
    remnant.position = Vector3(0, cy, d * 0.5 - 0.022)
    remnant.visible = false
    root.add_child(remnant)
    var fx := GlassFx.new()
    fx.name = "GlassFx"
    fx.pane_visual = front
    fx.frame_visuals = [remnant]
    fx.width = w - 0.08
    fx.height = pane_h - 0.04
    root.add_child(fx)
    # 柜内：一只小台 + 一件陶瓶（砸开玻璃之后它就是物证候选）
    root.add_child(G.node(G.mesh_box(Vector3(0.40, 0.34, 0.40)),
        M.surface("solid", {"color": Color(0.24, 0.24, 0.26), "rough": 0.72}),
        Vector3(0, base_h + 0.17, 0)))
    var amph := amphora({"seed": seed + 5, "h": 0.40, "scale": 0.8})
    amph.position = Vector3(0, base_h + 0.34, 0)
    root.add_child(amph)
    return root


## 展台 + 抽象雕塑：方座 + 三块超椭球按不同角度叠（"看不懂的现代作品"最像博物馆）
static func pedestal_sculpt(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2021))
    root.add_child(G.node(G.mesh_box(Vector3(0.66, 0.98, 0.66)),
        M.surface("conpanel", {"color": Color(0.56, 0.55, 0.53), "seed": seed + 1,
            "cells_x": 1, "uv": Vector3(1, 2, 1)}), Vector3(0, 0.49, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.72, 0.03, 0.72)),
        M.surface("marble", {"color": MARBLE, "vein": Color(0.44, 0.44, 0.48),
            "seed": seed + 2}), Vector3(0, 1.0, 0)))
    var br := M.surface("metal", {"color": BRONZE, "seed": seed + 3, "uv": Vector3(2, 2, 2)})
    var soft := M.surface("metal", {"color": BRONZE.lightened(0.12), "seed": seed + 4})
    # 三块：一块立着的扁体、一块穿过去的环状体、一块斜靠的卵形
    var a := G.rounded_box(Vector3(0.16, 0.62, 0.30), 4.2, br, Vector3(0, 1.31, 0), 9)
    a.rotation.z = 0.18
    root.add_child(a)
    var b := G.rounded_box(Vector3(0.44, 0.13, 0.20), 6.0, soft, Vector3(0.04, 1.52, 0.02), 8)
    b.rotation.y = -0.62
    root.add_child(b)
    root.add_child(G.node(G.mesh_torus(0.15, 0.035, 12), br, Vector3(-0.02, 1.72, 0),
        Vector3(1.24, 0.3, 0)))
    # 底座一道黄铜铭牌
    var tag := G.node(G.mesh_quad(0.24, 0.07, true), M.surface("plate", {
        "text": String(opts.get("text", "1907")), "color": Color(0.34, 0.26, 0.12),
        "accent": Color(0.90, 0.86, 0.70), "size": 64}), Vector3(0, 0.60, 0.335))
    root.add_child(tag)
    return root


## 玻璃罩展台：木台 + 一只车出来的玻璃钟罩 + 里面一件小物
## 罩子**不接可碎**：一件只挂一个 GlassFx（props_lib 只认一个 "GlassFx" 节点），
## 展柜那块前面板已经用掉了；而且 30cm 的罩子在 CQB 距离上碎了也看不见。
static func cloche_display(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2041))
    var wood := M.surface("wood", {"tone": Color(0.28, 0.19, 0.13), "seed": seed + 1,
        "planks": 2, "uv": Vector3(2, 1, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(0.56, 0.92, 0.56)), wood, Vector3(0, 0.46, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.60, 0.03, 0.60)),
        M.surface("marble", {"color": MARBLE, "vein": Color(0.42, 0.42, 0.46), "seed": seed + 2}),
        Vector3(0, 0.935, 0)))
    # 钟罩：剖面从底沿往上收口（用 lathe，不用 hemisphere —— 那玩意的 aabb 仍是整球高）
    var dome := PackedVector2Array()
    dome.append(Vector2(0.20, 0.0))
    dome.append(Vector2(0.205, 0.012))
    dome.append(Vector2(0.195, 0.10))
    dome.append(Vector2(0.165, 0.20))
    dome.append(Vector2(0.105, 0.27))
    dome.append(Vector2(0.035, 0.305))
    dome.append(Vector2(0.020, 0.325))
    dome.append(Vector2(0.0, 0.33))
    root.add_child(G.lathe(dome, 18, M.surface("glass", {"tint": GLASS_TINT, "clarity": 0.10}),
        Vector3(0, 0.95, 0)))
    root.add_child(G.node(G.mesh_torus(0.021, 0.008, 10),
        M.surface("metal", {"color": BRONZE, "seed": seed + 3}), Vector3(0, 1.282, 0)))
    # 罩里：一只小碗 + 两枚币
    root.add_child(G.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.055, 0.0),
        Vector2(0.085, 0.035), Vector2(0.095, 0.075), Vector2(0.082, 0.072),
        Vector2(0.045, 0.032), Vector2(0.0, 0.028)]), 14,
        M.surface("ceramic", {"color": Color(0.62, 0.44, 0.24), "seed": seed + 4}),
        Vector3(0, 0.965, 0)))
    var coins: Array = []
    for i in 3:
        coins.append(Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
            * Basis(Vector3(0, 0, 1), 0.5 * float(i)),
            Vector3(-0.06 + float(i) * 0.05, 0.972 + float(i) * 0.004, 0.10)))
    root.add_child(G.multi(G.mesh_cyl(0.026, 0.005, 10),
        M.surface("metal", {"color": Color(0.58, 0.48, 0.24), "seed": seed + 5}), coins))
    return root


## 双耳陶瓶：lathe 瓶身 + 两道扫出来的耳 + 一圈暗色纹带
static func amphora(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 0.58))
    var s := float(opts.get("scale", 1.0))
    var seed := int(opts.get("seed", 2061))
    var clay := M.surface("ceramic", {"color": TERRA, "seed": seed + 1,
        "uv": Vector3(2, 2, 1)})
    var dark := M.surface("solid", {"color": Color(0.16, 0.10, 0.09), "rough": 0.62})
    var body := PackedVector2Array()
    body.append(Vector2(0.0, 0.0))
    body.append(Vector2(0.055 * s, 0.0))
    body.append(Vector2(0.062 * s, 0.02 * h))
    body.append(Vector2(0.115 * s, 0.16 * h))
    body.append(Vector2(0.150 * s, 0.34 * h))
    body.append(Vector2(0.135 * s, 0.52 * h))
    body.append(Vector2(0.080 * s, 0.68 * h))
    body.append(Vector2(0.070 * s, 0.86 * h))
    body.append(Vector2(0.095 * s, 0.95 * h))
    body.append(Vector2(0.088 * s, 1.0 * h))
    body.append(Vector2(0.0, 1.0 * h))
    root.add_child(G.lathe(body, 16, clay))
    # 纹带：两道，一粗一细（希腊瓶画就是靠这两圈读出来的）
    root.add_child(G.node(G.mesh_torus(0.148 * s, 0.010 * h, 16), dark,
        Vector3(0, 0.36 * h, 0)))
    root.add_child(G.node(G.mesh_torus(0.082 * s, 0.006 * h, 14), dark,
        Vector3(0, 0.74 * h, 0)))
    # 两只耳：从口沿扫到肩，对称两份
    for sx in [-1.0, 1.0]:
        var pts := PackedVector3Array()
        pts.append(Vector3(sx * 0.085 * s, 0.93 * h, 0))
        pts.append(Vector3(sx * 0.175 * s, 0.80 * h, 0))
        pts.append(Vector3(sx * 0.185 * s, 0.58 * h, 0))
        pts.append(Vector3(sx * 0.135 * s, 0.46 * h, 0))
        root.add_child(G.sweep(pts, 0.014 * s, clay, Vector3.ZERO, false, 7))
    return root


# ============================================================
#  墙面与隔断
# ============================================================

## 大厅鎏金大画：复用 prop_wall 的斜接线脚框（gilt 档），画布给一幅"肖像"
static func paint_gilt(opts: Dictionary) -> Node3D:
    var o := opts.duplicate()
    o["w"] = float(opts.get("w", 1.50))
    o["h"] = float(opts.get("h", 1.10))
    o["bar"] = float(opts.get("bar", 0.10))
    o["depth"] = float(opts.get("depth", 0.075))
    o["gilt"] = true
    var mat := M.surface("art", {"style": String(opts.get("style", "portrait")),
        "seed": int(opts.get("seed", 2081)), "uv": Vector3(1, 1, 1)})
    return Wall._framed(o, mat)


## 展品说明牌：一块磨砂亚克力 + 点阵编号 + 两颗铜钉（挂在展柜/墙上）
static func wall_label(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.36))
    var seed := int(opts.get("seed", 2101))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.20, 0.012)),
        M.surface("solid", {"color": Color(0.16, 0.16, 0.18), "rough": 0.55}),
        Vector3(0, 0, 0.006)))
    var body := G.node(G.mesh_quad(w - 0.05, 0.115, true), M.surface("plate", {
        "text": String(opts.get("text", "NO. 12")), "color": Color(0.90, 0.89, 0.85),
        "accent": Color(0.10, 0.10, 0.12), "size": 256, "frame": false}),
        Vector3(0, 0.012, 0.013))
    root.add_child(body)
    var sub := G.node(G.mesh_quad(w - 0.09, 0.030, true), M.surface("paper", {
        "color": Color(0.72, 0.71, 0.68), "seed": seed + 1, "size": 64}),
        Vector3(0, -0.062, 0.013))
    root.add_child(sub)
    for sx in [-1.0, 1.0]:
        root.add_child(G.knob(0.008, M.surface("metal", {"color": BRONZE, "seed": seed + 2}),
            Vector3(sx * (w * 0.5 - 0.022), 0.078, 0.014)))
    return root


## 活动展墙：布面墙板 + 两只配重脚 + 墙上挂一幅画与一块说明牌
static func gallery_partition(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.40))
    var h := float(opts.get("h", 2.30))
    var seed := int(opts.get("seed", 2121))
    var fabric := M.surface("fabric", {"color": Color(0.34, 0.33, 0.36), "seed": seed + 1,
        "thread": 30, "uv": Vector3(4, 3, 1)})
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.10)), fabric, Vector3(0, h * 0.5, 0)))
    # 上下两道钢夹条：展墙是"夹"在脚上的，不是从地里长出来的
    for dy in [0.03, h - 0.03]:
        root.add_child(G.node(G.mesh_box(Vector3(w + 0.04, 0.05, 0.14)), steel,
            Vector3(0, dy, 0)))
    for sx in [-w * 0.5 + 0.16, w * 0.5 - 0.16]:
        root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.05, 0.46)), steel,
            Vector3(sx, 0.025, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(0.06, 0.16, 0.06)), steel,
            Vector3(sx, 0.10, 0)))
    # 墙上作品：画在视线高度，牌子在右侧
    var art := paint_gilt({"w": 0.92, "h": 1.16, "bar": 0.062, "depth": 0.05,
        "style": "landscape", "seed": seed + 3})
    art.position = Vector3(-0.24, 1.42, 0.055)
    root.add_child(art)
    var lab := wall_label({"w": 0.30, "text": "OIL 1873", "seed": seed + 4})
    lab.position = Vector3(0.72, 1.16, 0.055)
    root.add_child(lab)
    return root


## 地面镶嵌展板：外圈石材 + 中间一块花纹拼花（大厅地面用来分区/引导动线）
static func mosaic_panel(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.60))
    var seed := int(opts.get("seed", 2141))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.035, w)),
        M.surface("marble", {"color": MARBLE.darkened(0.10), "vein": Color(0.40, 0.40, 0.44),
            "seed": seed + 1, "uv": Vector3(2, 1, 2)}), Vector3(0, 0.0175, 0)))
    # 中间那块用 rug 的花心图案：它有圆形 medallion，正好当拼花
    var inner := G.node(G.mesh_quad(w - 0.34, w - 0.34), M.surface("pattern_carpet", {
        "color": Color(0.30, 0.20, 0.14), "accent": Color(0.66, 0.54, 0.30),
        "seed": seed + 2, "uv": Vector3(1, 1, 1)}), Vector3(0, 0.036, 0))
    root.add_child(inner)
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.06, 0.045, w - 0.10)),
            M.surface("marble", {"color": MARBLE.darkened(0.42),
                "vein": Color(0.30, 0.30, 0.34), "seed": seed + 3}),
            Vector3(sx * (w * 0.5 - 0.03), 0.0225, 0)))
    return root


# ============================================================
#  光、坐具与围栏
# ============================================================

## 轨道射灯：一根轨 + 三个灯头，**只有中间那盏挂真光源**（见文件头那条账）
static func spotlight_track(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.40))
    var seed := int(opts.get("seed", 2161))
    var steel := M.surface("metal", {"color": Color(0.26, 0.27, 0.29), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.05, 0.07)), steel, Vector3(0, 0, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.016, 0.10)), steel, Vector3(0, -0.03, 0)))
    for i in 3:
        var x := -w * 0.5 + (float(i) + 0.5) * w / 3.0
        root.add_child(G.node(G.mesh_cyl(0.012, 0.07, 8), steel, Vector3(x, -0.07, 0)))
        var head := Node3D.new()
        head.position = Vector3(x, -0.11, 0)
        head.rotation.x = 0.62 + float(i - 1) * 0.16
        root.add_child(head)
        var prof := PackedVector2Array()
        prof.append(Vector2(0.0, 0.0))
        prof.append(Vector2(0.035, 0.0))
        prof.append(Vector2(0.048, -0.05))
        prof.append(Vector2(0.062, -0.11))
        prof.append(Vector2(0.0, -0.115))
        head.add_child(G.lathe(prof, 12, steel))
        var lens := G.node(G.mesh_cyl(0.055, 0.008, 12), M.surface("emissive", {
            "color": Color(1.0, 0.95, 0.84), "energy": 4.0 if i == 1 else 2.2}),
            Vector3(0, -0.112, 0))
        lens.rotation.x = PI * 0.5
        head.add_child(lens)
        if i == 1:
            var light := OmniLight3D.new()
            light.name = "Light"
            light.light_color = Color(1.0, 0.94, 0.80)
            light.light_energy = 1.35
            light.omni_range = 6.5
            light.shadow_enabled = true
            light.add_to_group("villa_lights")
            head.add_child(light)
            light.position = Vector3(0, -0.16, 0)
    return root


## 展厅长凳：软包坐面（超椭球）+ 两条实木腿 + 一根横撑
static func bench_museum(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.80))
    var seed := int(opts.get("seed", 2181))
    var wood := M.surface("wood", {"tone": Color(0.30, 0.21, 0.15), "seed": seed + 1,
        "planks": 3, "uv": Vector3(3, 1, 1)})
    root.add_child(G.rounded_box(Vector3(w, 0.11, 0.44), 5.5, M.surface("leather", {
        "color": Color(0.24, 0.20, 0.18), "seed": seed + 2}), Vector3(0, 0.435, 0), 9))
    # 坐面下面垫一层板：软包直接悬在腿上会看着像浮着
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.04, 0.40)), wood, Vector3(0, 0.36, 0)))
    for sx in [-w * 0.5 + 0.16, w * 0.5 - 0.16]:
        root.add_child(G.node(G.mesh_box(Vector3(0.08, 0.34, 0.38)), wood,
            Vector3(sx, 0.17, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.44, 0.05, 0.06)), wood,
        Vector3(0, 0.12, 0)))
    return root


## 围栏金链：三根立柱（实例化）+ 两段悬链 + 立柱头的环
static func rope_barrier(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 3.00))
    var seed := int(opts.get("seed", 2201))
    var brass := M.surface("metal", {"color": BRONZE.lightened(0.14), "seed": seed + 1})
    var dark := M.surface("metal", {"color": Color(0.18, 0.17, 0.16), "seed": seed + 2})
    var posts: Array = []
    var balls: Array = []
    var feet: Array = []
    for i in 3:
        var x := -w * 0.5 + float(i) * w * 0.5
        posts.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.44, 0)))
        balls.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.90, 0)))
        feet.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.012, 0)))
    root.add_child(G.multi(G.mesh_cyl(0.026, 0.88, 10), brass, posts))
    root.add_child(G.multi(G.mesh_sphere(0.036, 10), brass, balls))
    root.add_child(G.multi(G.mesh_cyl(0.11, 0.024, 12), dark, feet))
    # 两段链：三点悬链（中间垂 9cm），链环再沿路径实例化一圈小环
    for k in 2:
        var x0 := -w * 0.5 + float(k) * w * 0.5
        var x1 := x0 + w * 0.5
        var pts := PackedVector3Array()
        pts.append(Vector3(x0, 0.80, 0))
        pts.append(Vector3((x0 + x1) * 0.5, 0.71, 0))
        pts.append(Vector3(x1, 0.80, 0))
        root.add_child(G.sweep(pts, 0.008, brass, Vector3.ZERO, false, 6))
        var links: Array = []
        for i in 9:
            var t := float(i + 1) / 10.0
            var p := pts[0].lerp(pts[2], t)
            p.y = 0.80 - (1.0 - absf(t * 2.0 - 1.0) * absf(t * 2.0 - 1.0)) * 0.09
            # 链环**已经是尺寸好的网格**，所以这里只给朝向不给缩放
            # （第一版顺手写了个 diag(0.016,…) 的 Basis，把每个环缩成了看不见的一点）
            var twist := 0.0
            if i % 2 == 1:
                twist = PI * 0.5
            var b := Basis(Vector3(1, 0, 0), twist)
            links.append(Transform3D(b, p))
        root.add_child(G.multi(G.mesh_torus(0.016, 0.0045, 6), brass, links))
    return root


## 触控导览台：斜屏（真发光）+ 立杆 + 石座 + 侧面一块小号牌
static func info_kiosk(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2221))
    var stone := M.surface("conpanel", {"color": Color(0.44, 0.44, 0.46), "seed": seed + 1,
        "cells_x": 1, "uv": Vector3(1, 1, 1)})
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(0.52, 0.10, 0.42)), stone, Vector3(0, 0.05, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.16, 0.86, 0.14)), steel, Vector3(0, 0.53, -0.04)))
    var head := Node3D.new()
    head.position = Vector3(0, 1.02, 0.02)
    head.rotation.x = -0.62
    root.add_child(head)
    head.add_child(G.node(G.mesh_box(Vector3(0.56, 0.40, 0.05)),
        M.surface("solid", {"color": Color(0.14, 0.15, 0.16), "rough": 0.5}), Vector3.ZERO))
    var scr := G.node(G.mesh_quad(0.50, 0.34, true), M.surface("screen", {
        "channel": "news", "phase": 0, "size": 128, "energy": 1.0}),
        Vector3(0, 0, 0.028))
    head.add_child(scr)
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.80, 0.88, 1.0)
    light.light_energy = 0.30
    light.omni_range = 2.6
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    head.add_child(light)
    light.position = Vector3(0, 0, 0.16)
    var tag := G.node(G.mesh_quad(0.30, 0.07, true), M.surface("plate", {
        "text": String(opts.get("text", "MAP")), "color": Color(0.12, 0.20, 0.34),
        "accent": Color(0.90, 0.90, 0.86), "size": 128}), Vector3(0, 0.62, -0.075))
    root.add_child(tag)
    return root


## 大理石半身像：方座 + 胸廓（lathe）+ 颈 + 头 + 一块垂下来的披袍
static func statue_bust(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2241))
    var marble := M.surface("marble", {"color": MARBLE, "vein": Color(0.52, 0.52, 0.56),
        "seed": seed + 1, "uv": Vector3(2, 2, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(0.52, 0.86, 0.46)),
        M.surface("conpanel", {"color": Color(0.52, 0.51, 0.50), "seed": seed + 2,
            "cells_x": 1}), Vector3(0, 0.43, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.56, 0.03, 0.50)), marble,
        Vector3(0, 0.875, 0)))
    # 胸廓：从底座往上收成一个肩台（剖面自下而上，半径就是 x）
    var chest := PackedVector2Array()
    chest.append(Vector2(0.0, 0.0))
    chest.append(Vector2(0.20, 0.0))
    chest.append(Vector2(0.215, 0.06))
    chest.append(Vector2(0.19, 0.18))
    chest.append(Vector2(0.135, 0.30))
    chest.append(Vector2(0.10, 0.36))
    chest.append(Vector2(0.055, 0.40))
    chest.append(Vector2(0.0, 0.41))
    root.add_child(G.lathe(chest, 16, marble, Vector3(0, 0.89, 0)))
    var neck := G.node(G.mesh_cyl(0.052, 0.09, 12), marble, Vector3(0, 1.33, 0.005))
    root.add_child(neck)
    var head_mi := G.node(G.mesh_sphere(0.088, 16), marble, Vector3(0, 1.44, 0.01))
    head_mi.scale = Vector3(0.88, 1.12, 0.94)
    root.add_child(head_mi)
    # 下巴与额：一颗小盒压出侧脸，不然就是一个蛋
    var jaw := G.node(G.mesh_box(Vector3(0.075, 0.05, 0.07)), marble, Vector3(0, 1.395, 0.06))
    jaw.rotation.x = 0.22
    root.add_child(jaw)
    # 披袍：curved_quad 从肩上垂到胸廓，兜得住光
    var drape := G.node(G.curved_quad(0.30, 0.34, 0.30, 0.16, 6),
        M.surface("marble", {"color": MARBLE.lightened(0.04), "vein": Color(0.50, 0.50, 0.54),
            "seed": seed + 3}), Vector3(-0.10, 1.16, 0.14))
    drape.rotation.y = 0.34
    root.add_child(drape)
    var tag := G.node(G.mesh_quad(0.22, 0.06, true), M.surface("plate", {
        "text": String(opts.get("text", "ROMA")), "color": Color(0.30, 0.24, 0.12),
        "accent": Color(0.90, 0.86, 0.72), "size": 128}), Vector3(0, 0.52, 0.235))
    root.add_child(tag)
    return root
