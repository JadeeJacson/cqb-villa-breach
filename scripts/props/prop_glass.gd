extends RefCounted
## 玻璃成品：窗玻璃（可碎）、裂而不掉的玻璃、展示柜、水杯、高脚杯、玻璃罐。
##
## 这台 4.7 的 StandardMaterial3D **没有** transmission / ior（实测属性表里没有），
## 所以"真实玻璃"只能这么凑：低 alpha + roughness 0.03 + 全 specular + refraction_enabled
## （屏幕空间折射）+ `shadow_to_opacity`（不让玻璃在地上投出一块死黑影子）。
## 投影这条很容易被忽略：玻璃不投影子的话，玩家第一反应是"那儿没东西"。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_glass_fx.gd")
const GlassFxScript = Fx   # 给回归一个静态入口读 alive_shards()

const FRAME_WOOD := Color(0.26, 0.19, 0.13)


# ============================================================
#  窗玻璃
# ============================================================

## 一整块能被打碎的窗玻璃。锚点 hang（贴墙、正面朝 +Z）。
## 碎完之后框上留一圈锯齿 —— 用 frame_visuals 交给行为件点亮，不是再建一套系统。
static func glass_pane(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.20))
    var h := float(opts.get("h", 1.10))
    var seed := int(opts.get("seed", 311))
    var tint: Color = opts.get("tint", Color(0.62, 0.78, 0.86))
    var pane := G.node(G.mesh_quad(w, h, true),
        M.surface("glass", {"tint": tint, "clarity": float(opts.get("clarity", 0.13))}),
        Vector3(0, 0, 0))
    root.add_child(pane)
    _window_frame(root, w, h, seed, bool(opts.get("muntin", true)))
    var remnant := _broken_remnant(w, h, tint)
    remnant.visible = false
    root.add_child(remnant)

    var fx := Fx.new()
    fx.name = "GlassFx"
    fx.pane_visual = pane
    fx.frame_visuals = [remnant]
    fx.width = w
    fx.height = h
    root.add_child(fx)
    return root


## 裂了但还立着：同一块面换成带裂纹的玻璃贴图，仍然可碎
static func glass_pane_cracked(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.20))
    var h := float(opts.get("h", 1.10))
    var seed := int(opts.get("seed", 321))
    var pane := G.node(G.mesh_quad(w, h, true),
        M.surface("cracked_glass", {"seed": seed + 1, "clarity": 0.13, "size": 128}),
        Vector3(0, 0, 0))
    root.add_child(pane)
    _window_frame(root, w, h, seed, bool(opts.get("muntin", true)))
    var remnant := _broken_remnant(w, h, Color(0.62, 0.78, 0.86))
    remnant.visible = false
    root.add_child(remnant)
    var fx := Fx.new()
    fx.name = "GlassFx"
    fx.pane_visual = pane
    fx.frame_visuals = [remnant]
    fx.width = w
    fx.height = h
    root.add_child(fx)
    return root


## 窗框：外框四根 + 可选的十字格条（老别墅那种）。碎完之后这些**不消失**。
static func _window_frame(root: Node3D, w: float, h: float, seed: int, muntin: bool) -> void:
    var mat := M.surface("veneer", {"tone": FRAME_WOOD, "seed": seed + 2})
    var bar := 0.055
    var depth := 0.05
    var outer := G.sweep_profile(G.frame_path(w + bar, h + bar),
        G.moulding_profile(bar, depth, 0.5), mat, Vector3(0, 0, -depth * 0.35), true,
        Vector3(0, 0, 1))
    root.add_child(outer)
    if muntin:
        root.add_child(G.node(G.mesh_box(Vector3(bar * 0.55, h, depth * 0.5)), mat,
            Vector3(0, 0, -0.004)))
        root.add_child(G.node(G.mesh_box(Vector3(w, bar * 0.55, depth * 0.5)), mat,
            Vector3(0, 0, -0.004)))
    # 窗台板：碎玻璃的渣会落在这里，视觉上有得堆
    root.add_child(G.node(G.mesh_box(Vector3(w + bar * 2.4, 0.028, 0.15)), mat,
        Vector3(0, -h * 0.5 - bar * 0.9, 0.055)))


## 破碎后留在框上的锯齿：沿四条边贴几个小三角片（用薄盒凑，朝向各边）
static func _broken_remnant(w: float, h: float, tint: Color) -> Node3D:
    var root := Node3D.new()
    var mat := M.surface("glass", {"tint": tint, "clarity": 0.30})
    var n := 4
    for i in n:
        var t := float(i) / float(n) - 0.5
        root.add_child(G.node(G.mesh_box(Vector3(w * 0.16, 0.055, 0.004)), mat,
            Vector3(t * w * 0.8, h * 0.5 - 0.028, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(0.05, h * 0.18, 0.004)), mat,
            Vector3(w * 0.5 - 0.025, t * h * 0.7, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(w * 0.13, 0.05, 0.004)), mat,
            Vector3(-t * w * 0.7, -h * 0.5 + 0.025, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(0.048, h * 0.15, 0.004)), mat,
            Vector3(-w * 0.5 + 0.024, -t * h * 0.6, 0)))
    return root


# ============================================================
#  展示柜（商场图/物证柜都用得上）
# ============================================================

static func glass_case(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.10))
    var h := float(opts.get("h", 1.05))
    var d := float(opts.get("d", 0.50))
    var seed := int(opts.get("seed", 331))
    var base_mat := M.surface("veneer", {"tone": Color(0.22, 0.17, 0.13), "seed": seed + 1})
    var glass_mat := M.surface("glass", {"tint": Color(0.70, 0.82, 0.86), "clarity": 0.12})
    # 底座与顶：各带一层线脚
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.12, d)), base_mat, Vector3(0, 0.06, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.04, 0.035, d + 0.04)), base_mat,
        Vector3(0, 0.135, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w, h - 0.30, 0.02)), base_mat,
        Vector3(0, 0.16 + (h - 0.30) * 0.5, -d * 0.5 + 0.01)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.03, 0.045, d + 0.03)), base_mat,
        Vector3(0, h - 0.02, 0)))
    # 四角立柱
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            root.add_child(G.node(G.mesh_box(Vector3(0.035, h - 0.30, 0.035)), base_mat,
                Vector3(sx * (w * 0.5 - 0.018), 0.16 + (h - 0.30) * 0.5, sz * (d * 0.5 - 0.018))))
    # 前面与两侧的玻璃：只有前面这块可碎（玩家是从正面砸的）
    var front := G.node(G.mesh_quad(w - 0.07, h - 0.32, true), glass_mat,
        Vector3(0, 0.16 + (h - 0.30) * 0.5, d * 0.5 - 0.02))
    root.add_child(front)
    for sx in [-1.0, 1.0]:
        var side := G.node(G.mesh_quad(d - 0.07, h - 0.32, true), glass_mat,
            Vector3(sx * (w * 0.5 - 0.02), 0.16 + (h - 0.30) * 0.5, 0))
        side.rotation.y = PI * 0.5 * sx
        root.add_child(side)
    var remnant := _broken_remnant(w - 0.07, h - 0.32, Color(0.70, 0.82, 0.86))
    remnant.position = Vector3(0, 0.16 + (h - 0.30) * 0.5, d * 0.5 - 0.02)
    remnant.visible = false
    root.add_child(remnant)
    var fx := Fx.new()
    fx.name = "GlassFx"
    fx.pane_visual = front
    fx.frame_visuals = [remnant]
    fx.width = w - 0.07
    fx.height = h - 0.32
    root.add_child(fx)
    # 柜里摆一件东西：物证的候选台面之一
    var vase := G.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.055, 0.0),
        Vector2(0.06, 0.03), Vector2(0.085, 0.09), Vector2(0.06, 0.16), Vector2(0.048, 0.2),
        Vector2(0.0, 0.21)]), 14,
        M.surface("ceramic", {"color": Color(0.32, 0.42, 0.52), "seed": seed + 3}),
        Vector3(0, 0.145, 0))
    root.add_child(vase)
    return root


# ============================================================
#  杯子罐子（桌面上的小件，折射最出效果的地方）
# ============================================================

static func glass_tumbler(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 341))
    var gm := M.surface("glass", {"tint": Color(0.78, 0.88, 0.9), "clarity": 0.10})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.032, 0.0))
    prof.append(Vector2(0.036, 0.006))
    prof.append(Vector2(0.036, 0.05))
    prof.append(Vector2(0.042, 0.10))
    prof.append(Vector2(0.043, 0.115))
    prof.append(Vector2(0.038, 0.112))
    prof.append(Vector2(0.031, 0.05))
    prof.append(Vector2(0.0, 0.006))
    root.add_child(G.lathe(prof, 16, gm))
    # 半杯水：水面是一个略低于杯口的圆面 + 下面一段水体
    var water := M.surface("glass", {"tint": Color(0.55, 0.74, 0.80), "clarity": 0.42})
    root.add_child(G.node(G.mesh_cyl(0.034, 0.052, 14), water, Vector3(0, 0.032, 0)))
    root.add_child(G.node(G.mesh_cyl(0.0345, 0.003, 14), water, Vector3(0, 0.058, 0)))
    return root


static func glass_wine(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var gm := M.surface("glass", {"tint": Color(0.82, 0.88, 0.9), "clarity": 0.09})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.038, 0.0))
    prof.append(Vector2(0.040, 0.004))
    prof.append(Vector2(0.012, 0.010))
    prof.append(Vector2(0.0075, 0.02))
    prof.append(Vector2(0.0075, 0.075))
    prof.append(Vector2(0.030, 0.095))
    prof.append(Vector2(0.038, 0.13))
    prof.append(Vector2(0.034, 0.175))
    prof.append(Vector2(0.030, 0.19))
    prof.append(Vector2(0.026, 0.175))
    prof.append(Vector2(0.030, 0.13))
    prof.append(Vector2(0.022, 0.098))
    prof.append(Vector2(0.0, 0.088))
    root.add_child(G.lathe(prof, 18, gm))
    # 杯底剩的一点酒：暗红的水体
    root.add_child(G.node(G.mesh_cyl(0.026, 0.022, 14),
        M.surface("glass", {"tint": Color(0.34, 0.05, 0.08), "clarity": 0.72}),
        Vector3(0, 0.106, 0)))
    return root


static func glass_jar(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 351))
    var gm := M.surface("glass", {"tint": Color(0.76, 0.84, 0.78), "clarity": 0.13})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.052, 0.0))
    prof.append(Vector2(0.058, 0.008))
    prof.append(Vector2(0.060, 0.06))
    prof.append(Vector2(0.056, 0.11))
    prof.append(Vector2(0.044, 0.13))
    prof.append(Vector2(0.044, 0.15))
    prof.append(Vector2(0.050, 0.155))
    prof.append(Vector2(0.046, 0.16))
    prof.append(Vector2(0.0, 0.16))
    root.add_child(G.lathe(prof, 16, gm))
    # 里面的存货：一小堆颜色不明的块（腌菜/钉子/证物都靠它）
    var stuff := M.surface("solid", {"color": Color(0.42, 0.36, 0.16), "rough": 0.75})
    for i in 5:
        var a := float(i) * 1.7 + float(seed % 5)
        root.add_child(G.rounded_box(Vector3(0.03, 0.026, 0.03), 3.5, stuff,
            Vector3(cos(a) * 0.022, 0.026 + float(i % 3) * 0.026, sin(a) * 0.022), 7))
    # 铁盖
    root.add_child(G.node(G.mesh_cyl(0.050, 0.016, 16),
        M.surface("metal", {"color": Color(0.44, 0.42, 0.36), "seed": seed + 2}),
        Vector3(0, 0.158, 0)))
    return root


## 找出一件成品里所有玻璃行为件（实验场按键、回归断言都用它，不去猜节点名）
static func panes_in(n: Node, out: Array = []) -> Array:
    if n.name == "GlassFx":
        out.append(n)
    for c in n.get_children():
        panes_in(c, out)
    return out
