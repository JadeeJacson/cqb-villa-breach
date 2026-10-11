extends RefCounted
## 商场成品：货架、收银台、购物车、衣架、模特、售货机、招牌、围栏、长椅、餐桌、垃圾桶。
##
## 商场与别墅的差别不在"件数多"，而在**重复体的量级**：一面中岛货架有几百个商品块，
## 一整排衣架有几十件衣服。这些如果每件一个节点，遍历/剔除/寻路烘焙都要跟着付钱。
## 所以这一类里凡是"成排成阵"的东西一律走 props_geo.multi()（一次实例化、一个节点），
## 只有需要各自受力的件（轮子、抽屉、门）才留独立节点。
##
## 商场的"亮"也是重点：ad_panel / 招牌 / 售货机都是自发光面，
## 但**只有真会照亮周围的那几件**才挂灯并进 villa_lights 组 —— 否则灯预算的账会被招牌灌水。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")
const Wall = preload("res://scripts/props/prop_wall.gd")

const SHELF_METAL := Color(0.62, 0.63, 0.66)
const SHELF_BOARD := Color(0.34, 0.26, 0.20)
const CART_METAL := Color(0.70, 0.71, 0.74)
const CRATE_RED := Color(0.55, 0.16, 0.14)

## 商品块的颜色：固定 6 色循环，不抽随机流
const PACK_COLORS := [
    Color(0.62, 0.20, 0.18), Color(0.20, 0.36, 0.55), Color(0.72, 0.60, 0.28),
    Color(0.24, 0.44, 0.30), Color(0.48, 0.46, 0.50), Color(0.30, 0.22, 0.36),
]


# ============================================================
#  货架
# ============================================================

## 中岛货架：底座 + 四层板 + 背板洞洞板 + 一排排商品（实例化）
static func gondola_shelf(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.60))
    var d := float(opts.get("d", 1.10))
    var h := float(opts.get("h", 1.85))
    var seed := int(opts.get("seed", 701))
    var frame := M.surface("metal", {"color": SHELF_METAL, "seed": seed + 1})
    var board := M.surface("veneer", {"tone": SHELF_BOARD, "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.10, d)), board, Vector3(0, 0.05, 0)))
    # 两侧立柱 + 顶横梁：货架的"骨架"露出来才像能承重
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.05, h, 0.05)), frame,
            Vector3(sx * (w * 0.5 - 0.03), h * 0.5, -d * 0.5 + 0.03)))
        root.add_child(G.node(G.mesh_box(Vector3(0.05, h, 0.05)), frame,
            Vector3(sx * (w * 0.5 - 0.03), h * 0.5, d * 0.5 - 0.03)))
    var tiers := 4
    var xs: Array = []
    for i in tiers:
        var y := 0.30 + float(i) * (h - 0.72) / float(maxi(tiers - 1, 1))
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.028, d - 0.10)), board,
            Vector3(0, y, 0)))
        xs.append(Transform3D(Basis.IDENTITY, Vector3(0, y + 0.016, 0)))
    # 层板前沿的价签条（一条贯穿的浅槽，比每格贴一张纸更读得清）
    for i in tiers:
        var y := 0.30 + float(i) * (h - 0.72) / float(maxi(tiers - 1, 1))
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.05, 0.012)),
            M.surface("solid", {"color": Color(0.86, 0.86, 0.84), "rough": 0.5}),
            Vector3(0, y + 0.03, d * 0.5 - 0.05)))
    for i in tiers:
        var y := 0.30 + float(i) * (h - 0.72) / float(maxi(tiers - 1, 1))
        _stock_blocks(root, w - 0.14, d - 0.24, y + 0.014, seed + i * 57)
    # 背板：洞洞板（一排排小孔用实例化的小圆柱表示）
    _pegboard(root, w, h * 0.55, 0.02, seed + 9, Vector3(0, h * 0.62, -d * 0.5 + 0.02))
    return root


## 端架：四面都能看见的收尾架（商场动线的转角）
static func gondola_end(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.00))
    var h := float(opts.get("h", 1.50))
    var seed := int(opts.get("seed", 721))
    var frame := M.surface("metal", {"color": SHELF_METAL, "seed": seed + 1})
    var board := M.surface("veneer", {"tone": SHELF_BOARD, "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.05, w)), board, Vector3(0, 0.03, 0)))
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            root.add_child(G.node(G.mesh_box(Vector3(0.045, h, 0.045)), frame,
                Vector3(sx * (w * 0.5 - 0.03), h * 0.5, sz * (w * 0.5 - 0.03))))
    var tiers := 3
    for i in tiers:
        var y := 0.34 + float(i) * 0.42
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.05, 0.026, w - 0.05)), board,
            Vector3(0, y, 0)))
        _stock_blocks(root, w - 0.16, w - 0.16, y + 0.013, seed + i * 17)
    # 顶上一块广告牌面（自发光，但不挂灯：它只是"亮面"，不照亮房间）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.30, 0.02)),
        M.surface("emissive", {"color": Color(0.88, 0.82, 0.55), "energy": 1.1}),
        Vector3(0, h + 0.10, 0)))
    return root


## 商品块：一层上排成阵（每层 cols×rows 个盒子），尺寸与颜色按 hash 变。
## 注意这里没抽全局随机流 —— 同一层每次生成完全一样，回归可以按"块数"断言。
static func _stock_blocks(parent: Node3D, span_x: float, span_z: float, base_y: float,
        seed: int) -> void:
    # 一格一件"整箱货"（0.28 / 0.30 见方）：按 0.19 排时一面货架要 336 个盒子，
    # 而在 CQB 的距离上根本读不出那么多格，只读出"面很密"
    var cols := maxi(int(span_x / 0.28), 2)
    var rows := maxi(int(span_z / 0.30), 1)
    for c in cols:
        for r in rows:
            var t := absi(hash(seed + c * 31 + r * 7))
            var bw := 0.17 + float(t % 5) * 0.020
            var bh := 0.15 + float((t >> 3) % 7) * 0.020
            var bd := 0.16 + float((t >> 6) % 4) * 0.020
            var x := -span_x * 0.5 + (float(c) + 0.5) * (span_x / float(cols))
            var z := -span_z * 0.5 + (float(r) + 0.5) * (span_z / float(rows))
            var mat := M.surface("solid", {"color": PACK_COLORS[t % PACK_COLORS.size()],
                "rough": 0.55 + float(t % 3) * 0.1})
            parent.add_child(G.node(G.mesh_box(Vector3(bw, bh, bd)), mat,
                Vector3(x, base_y + bh * 0.5, z), Vector3(0, float(t % 7) * 0.06, 0)))
    blocks_made += cols * rows


static var blocks_made := 0


## 洞洞板：板 + 一排排小孔（实例化短圆柱，轴向转 90° 让孔"扎进"板里）
static func _pegboard(parent: Node3D, w: float, h: float, t: float, seed: int,
        pos: Vector3) -> void:
    # 孔画在贴图上（见 props_tex.pegplate 的注释：摆几何孔会把一件货架顶到 6000 面）
    parent.add_child(G.node(G.mesh_box(Vector3(w, h, t)),
        M.surface("peg", {"color": Color(0.72, 0.68, 0.60), "hole": Color(0.17, 0.16, 0.15),
            "pitch": 0.09, "seed": seed, "uv": Vector3(w / 0.5, h / 0.5, 1), "size": 128}), pos))


# ============================================================
#  收银与购物车
# ============================================================

static func checkout_lane(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 741))
    var body := M.surface("solid", {"color": Color(0.80, 0.80, 0.78), "rough": 0.5})
    var steel := M.surface("metal", {"color": SHELF_METAL, "seed": seed + 1})
    # 台体 + 传送带（带面给一条深色橡胶 + 两端滚轴）
    root.add_child(G.node(G.mesh_box(Vector3(1.60, 0.92, 0.62)), body, Vector3(0, 0.46, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(1.30, 0.035, 0.44)),
        M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.85}),
        Vector3(-0.10, 0.94, 0)))
    for sx in [-0.72, 0.52]:
        root.add_child(G.node(G.mesh_cyl(0.028, 0.44, 10), steel,
            Vector3(sx, 0.93, 0), Vector3(PI * 0.5, 0, 0)))
    # 收银机：斜面屏 + 键盘 + 小票口
    var reg := Node3D.new()
    reg.position = Vector3(0.55, 0.96, -0.02)
    root.add_child(reg)
    reg.add_child(G.node(G.mesh_box(Vector3(0.34, 0.10, 0.28)),
        M.surface("solid", {"color": Color(0.20, 0.20, 0.22), "rough": 0.6})))
    var screen := G.node(G.mesh_quad(0.26, 0.16, true),
        M.surface("emissive", {"color": Color(0.22, 0.48, 0.62), "energy": 1.6}),
        Vector3(0, 0.10, 0.10))
    screen.rotation.x = -0.42
    reg.add_child(screen)
    reg.add_child(G.node(G.mesh_box(Vector3(0.20, 0.012, 0.10)),
        M.surface("solid", {"color": Color(0.86, 0.86, 0.84), "rough": 0.7}),
        Vector3(0.0, 0.055, 0.16)))
    # 立杆 + 显示屏朝顾客
    root.add_child(G.node(G.mesh_cyl(0.022, 1.35, 8), steel, Vector3(0.74, 1.30, -0.24)))
    root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.16, 0.05)),
        M.surface("emissive", {"color": Color(0.90, 0.72, 0.20), "energy": 1.4}),
        Vector3(0.74, 1.92, -0.24)))
    # 塑料袋架：一根竖杆 + 一圈圈袋
    root.add_child(G.node(G.mesh_cyl(0.02, 0.62, 8), steel, Vector3(-0.86, 0.31, 0.30)))
    for i in 3:
        root.add_child(G.node(G.mesh_box(Vector3(0.20, 0.16, 0.10)),
            M.surface("solid", {"color": Color(0.88, 0.88, 0.90), "rough": 0.75}),
            Vector3(-0.86, 0.20 + float(i) * 0.18, 0.30)))
    return root


static func shopping_cart(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 761))
    var steel := M.surface("metal", {"color": CART_METAL, "seed": seed + 1})
    var plast := M.surface("solid", {"color": Color(0.55, 0.12, 0.12), "rough": 0.5})
    # 篮筐：底 + 四壁用实例化钢丝（比一个透明盒子真得多，斜看能透过它看见后面）
    var wire := G.mesh_box(Vector3(0.008, 0.008, 0.60))
    var xs: Array = []
    for i in 11:
        xs.append(Transform3D(Basis.IDENTITY, Vector3(-0.40 + float(i) * 0.08, 0.66, 0)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.008, 0.60, 0.008)), steel,
        _rot_all(xs, PI * 0.5)))
    root.add_child(G.node(G.mesh_box(Vector3(0.86, 0.02, 0.60)), steel, Vector3(0, 0.40, 0)))
    for sz in [-0.29, 0.29]:
        var wall: Array = []
        for i in 12:
            wall.append(Transform3D(Basis.IDENTITY,
                Vector3(-0.42 + float(i) * 0.077, 0.68, sz)))
        root.add_child(G.multi(G.mesh_box(Vector3(0.008, 0.55, 0.008)), steel, wall))
    # 四根立柱 + 把手 + 四个轮
    for sx in [-0.40, 0.40]:
        for sz in [-0.28, 0.28]:
            root.add_child(G.node(G.mesh_cyl(0.014, 0.42, 6), steel,
                Vector3(sx, 0.21, sz)))
            var wheel := G.node(G.mesh_cyl(0.055, 0.024, 10), plast,
                Vector3(sx, 0.055, sz), Vector3(0, 0, PI * 0.5))
            root.add_child(wheel)
    root.add_child(G.node(G.mesh_cyl(0.020, 0.86, 8), plast,
        Vector3(0, 0.96, -0.30), Vector3(0, 0, PI * 0.5)))
    # 儿童座椅翻下来那块板
    root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.02, 0.16)), plast,
        Vector3(0, 0.72, -0.24), Vector3(-0.35, 0, 0)))
    return root


static func _rot_all(xs: Array, ang: float) -> Array:
    var out: Array = []
    for x in xs:
        var t := x as Transform3D
        out.append(Transform3D(Basis(Vector3.UP, ang), t.origin))
    return out


# ============================================================
#  服装区
# ============================================================

## 衣架：一根杆 + 一排挂着的衣服（每件一个 curved_quad，颜色按 hash 循环）
static func clothing_rail(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.60))
    var seed := int(opts.get("seed", 781))
    var steel := M.surface("metal", {"color": SHELF_METAL, "seed": seed + 1})
    for sx in [-w * 0.5 + 0.04, w * 0.5 - 0.04]:
        root.add_child(G.node(G.mesh_cyl(0.020, 1.45, 8), steel, Vector3(sx, 0.72, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.03, 0.34)), steel,
            Vector3(sx, 0.015, 0)))
    root.add_child(G.node(G.mesh_cyl(0.016, w - 0.06, 8), steel,
        Vector3(0, 1.44, 0), Vector3(0, 0, PI * 0.5)))
    var n := int((w - 0.52) / 0.115)
    var cloth_cols := [Color(0.36, 0.20, 0.24), Color(0.20, 0.26, 0.36),
        Color(0.72, 0.70, 0.64), Color(0.24, 0.34, 0.26), Color(0.48, 0.44, 0.40)]
    for i in n:
        var x := -(w * 0.5 - 0.26) + float(i) * (w - 0.52) / float(maxi(n - 1, 1))
        var t := absi(hash(seed + i * 13))
        var hem := 0.62 + float(t % 6) * 0.09
        # 衣架钩：一小段弯金属
        root.add_child(G.node(G.mesh_cyl(0.004, 0.10, 5), steel, Vector3(x, 1.40, 0)))
        var body := G.node(G.curved_quad(0.40, hem, 0.10, 0.06, 6),
            M.surface("fabric", {"color": cloth_cols[t % cloth_cols.size()],
                "seed": seed + i, "thread": 30, "size": 128}),
            Vector3(x, 1.40, 0.01), Vector3(PI, 0, 0))     # 翻过来 = 往下垂
        root.add_child(body)
        # 肩部两个小三角，衣服才有"肩"
        for sx in [-0.16, 0.16]:
            root.add_child(G.node(G.mesh_box(Vector3(0.10, 0.03, 0.05)),
                M.surface("fabric", {"color": cloth_cols[t % cloth_cols.size()],
                    "seed": seed + i, "thread": 30, "size": 128}),
                Vector3(x + sx, 1.33, 0.0)))
    return root


## 服装模特：无脸的头 + 躯干 + 髋 + 一根立柱
static func mannequin(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 801))
    var mat := M.surface("solid", {"color": Color(0.88, 0.87, 0.84), "rough": 0.35})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.14, 0.0))
    prof.append(Vector2(0.15, 0.02))
    prof.append(Vector2(0.0, 0.03))
    root.add_child(G.lathe(prof, 14, M.surface("metal", {"color": SHELF_METAL, "seed": seed})))
    root.add_child(G.node(G.mesh_cyl(0.018, 0.90, 8),
        M.surface("metal", {"color": SHELF_METAL, "seed": seed + 1}), Vector3(0, 0.47, 0)))
    # 躯干：一个上下都收的椭球，比盒子像人体得多
    var torso := G.rounded_box(Vector3(0.34, 0.52, 0.20), 3.4, mat, Vector3(0, 1.16, 0), 12)
    root.add_child(torso)
    var hips := G.rounded_box(Vector3(0.32, 0.22, 0.22), 3.6, mat, Vector3(0, 0.88, 0), 10)
    root.add_child(hips)
    var neck := G.node(G.mesh_cyl(0.035, 0.09, 8), mat, Vector3(0, 1.45, 0))
    root.add_child(neck)
    root.add_child(G.node(G.mesh_sphere(0.085, 12), mat, Vector3(0, 1.57, 0)))
    # 肩上搭一件衣服（模特不穿衣服就是个体操器材）
    var coat := G.node(G.curved_quad(0.44, 0.72, 0.14, 0.10, 6),
        M.surface("fabric", {"color": Color(0.24, 0.20, 0.34), "seed": seed + 3,
            "thread": 26, "size": 128}),
        Vector3(0, 1.30, 0.02))
    root.add_child(coat)
    return root


# ============================================================
#  机器与招牌
# ============================================================

## 自动售货机：柜体 + 玻璃门里的饮料阵 + 冷白光（这一件真挂灯，它自己就是个光源）
static func vending_machine(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 821))
    var shell := M.surface("metal", {"color": Color(0.24, 0.30, 0.44), "seed": seed + 1})
    root.add_child(G.rounded_box(Vector3(0.92, 1.92, 0.78), 8.0, shell,
        Vector3(0, 0.96, 0), 8))
    # 展示窗：玻璃 + 里面四层饮料（实例化罐子）
    root.add_child(G.node(G.mesh_box(Vector3(0.72, 1.30, 0.03)),
        M.surface("solid", {"color": Color(0.06, 0.07, 0.09), "rough": 0.9}),
        Vector3(-0.06, 1.16, 0.38)))
    var cans: Array = []
    for t in 4:
        for c in 5:
            for r in 2:
                cans.append(Transform3D(Basis.IDENTITY, Vector3(
                    -0.36 + float(c) * 0.15, 0.58 + float(t) * 0.34,
                    0.30 + float(r) * 0.09)))
    root.add_child(G.multi(G.mesh_cyl(0.035, 0.11, 8),
        M.surface("metal", {"color": Color(0.62, 0.18, 0.16), "seed": seed + 2}), cans))
    var glass := G.node(G.mesh_quad(0.72, 1.30, true),
        M.surface("glass", {"tint": Color(0.78, 0.86, 0.88), "clarity": 0.12}),
        Vector3(-0.06, 1.16, 0.40))
    root.add_child(glass)
    # 右侧操作柱：投币口、按键、取货口
    root.add_child(G.node(G.mesh_box(Vector3(0.16, 1.30, 0.04)),
        M.surface("solid", {"color": Color(0.86, 0.86, 0.84), "rough": 0.6}),
        Vector3(0.36, 1.16, 0.40)))
    for i in 6:
        root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.03, 0.012)),
            M.surface("solid", {"color": Color(0.20, 0.20, 0.22), "rough": 0.6}),
            Vector3(0.36, 1.48 - float(i) * 0.09, 0.425)))
    root.add_child(G.node(G.mesh_box(Vector3(0.13, 0.02, 0.012)),
        M.surface("emissive", {"color": Color(0.90, 0.20, 0.14), "energy": 2.0}),
        Vector3(0.36, 0.92, 0.425)))
    # 顶部灯箱：整块自发光 + 一盏真灯（照亮机器前那一小块地）
    root.add_child(G.node(G.mesh_box(Vector3(0.92, 0.30, 0.06)),
        M.surface("emissive", {"color": Color(0.92, 0.86, 0.55), "energy": 1.8}),
        Vector3(0, 1.78, 0.36)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.92, 0.90, 0.78)
    light.light_energy = 0.55
    light.omni_range = 3.4
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 1.7, 0.7)
    return root


## 霓虹招牌：底板 + 一圈霓虹管（扫掠）+ 一块字牌面
static func neon_sign(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 3.0))
    var h := float(opts.get("h", 0.70))
    var seed := int(opts.get("seed", 841))
    var glow: Color = opts.get("color", Color(1.0, 0.30, 0.42))
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.06)),
        M.surface("solid", {"color": Color(0.10, 0.10, 0.12), "rough": 0.7}),
        Vector3(0, 0, -0.04)))
    # 管子沿矩形绕一圈：unshaded 高自发光，glow 会把它"烧"出一圈光晕
    var tube := G.sweep_profile(G.frame_path(w - 0.10, h - 0.10),
        _circle_profile(0.022), M.surface("filament", {"color": glow, "energy": 5.0}),
        Vector3(0, 0, 0.0), true, Vector3(0, 0, 1))
    root.add_child(tube)
    # 中间的字：用号牌点阵当"店名"，比画一根根随机笔画更像有意的排版
    var txt := String(opts.get("text", "OPEN"))
    root.add_child(G.node(G.mesh_quad(w - 0.44, h - 0.30, true),
        M.surface("plate", {"text": txt, "color": Color(0.06, 0.05, 0.07),
            "accent": glow, "size": 128, "frame": false}),
        Vector3(0, 0, 0.0)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = glow
    light.light_energy = float(opts.get("energy", 0.85))
    light.omni_range = 4.6
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 0, 0.5)
    return root


static func _circle_profile(r: float, seg: int = 6) -> PackedVector2Array:
    var p := PackedVector2Array()
    for i in seg:
        var a := float(i) / float(seg) * TAU
        p.append(Vector2(cos(a) * r, sin(a) * r))
    return p


# ============================================================
#  公共家具
# ============================================================

## 围栏立柱 + 绒绳：排队区、限流区、博物馆展区分隔都用它
static func stanchion_rope(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var span := float(opts.get("span", 4.0))
    var posts := int(opts.get("posts", 3))
    var seed := int(opts.get("seed", 861))
    var steel := M.surface("metal", {"color": Color(0.66, 0.66, 0.68), "seed": seed + 1})
    var velvet := M.surface("fabric", {"color": Color(0.44, 0.10, 0.14), "seed": seed + 2,
        "thread": 22, "size": 128})
    var ps: Array = []
    for i in posts:
        var x := -span * 0.5 + span * float(i) / float(maxi(posts - 1, 1))
        ps.append(Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
    # 立柱：底盘 + 杆 + 球头，一次实例化三批
    root.add_child(G.multi(G.mesh_cyl(0.16, 0.026, 12), steel, ps))
    root.add_child(G.multi(G.mesh_cyl(0.026, 0.92, 8), steel,
        _lift(ps, 0.49)))
    root.add_child(G.multi(G.mesh_sphere(0.038, 10), steel, _lift(ps, 0.97)))
    # 绒绳：两段悬链（中间垂 12cm）
    for i in posts - 1:
        var x0 := -span * 0.5 + span * float(i) / float(maxi(posts - 1, 1))
        var x1 := -span * 0.5 + span * float(i + 1) / float(maxi(posts - 1, 1))
        root.add_child(G.sweep(PackedVector3Array([Vector3(x0, 0.90, 0),
            Vector3((x0 + x1) * 0.5, 0.74, 0), Vector3(x1, 0.90, 0)]),
            0.016, velvet, Vector3.ZERO, false, 5))
    return root


static func _lift(xs: Array, dy: float) -> Array:
    var out: Array = []
    for x in xs:
        var t := x as Transform3D
        out.append(Transform3D(t.basis, t.origin + Vector3(0, dy, 0)))
    return out


## 商场长椅：木条坐面（实例化）+ 两条金属腿 + 靠背
static func bench_mall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.80))
    var seed := int(opts.get("seed", 881))
    var wood := M.surface("wood", {"tone": Color(0.44, 0.30, 0.19), "seed": seed + 1,
        "planks": 1, "uv": Vector3(2, 1, 2), "size": 128})
    var steel := M.surface("metal", {"color": Color(0.28, 0.29, 0.30), "seed": seed + 2})
    var slats: Array = []
    for i in 5:
        slats.append(Transform3D(Basis.IDENTITY, Vector3(0, 0.44, -0.20 + float(i) * 0.10)))
    root.add_child(G.multi(G.mesh_box(Vector3(w, 0.036, 0.085)), wood, slats))
    var back: Array = []
    for i in 3:
        back.append(Transform3D(Basis(Vector3.UP, 0.0), Vector3(0, 0.66 + float(i) * 0.12, -0.26)))
    root.add_child(G.multi(G.mesh_box(Vector3(w, 0.036, 0.075)), wood, back))
    for sx in [-w * 0.5 + 0.10, w * 0.5 - 0.10]:
        root.add_child(G.node(G.mesh_box(Vector3(0.06, 0.44, 0.44)), steel,
            Vector3(sx, 0.22, -0.02)))
        root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.52, 0.05)), steel,
            Vector3(sx, 0.66, -0.26), Vector3(-0.18, 0, 0)))
    return root


## 快餐桌椅：圆桌 + 两把注塑椅 + 桌上的托盘
static func food_court_table(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 901))
    var top := M.surface("solid", {"color": Color(0.86, 0.84, 0.80), "rough": 0.35})
    var steel := M.surface("metal", {"color": Color(0.58, 0.59, 0.61), "seed": seed + 1})
    root.add_child(G.node(G.mesh_cyl(0.52, 0.036, 20), top, Vector3(0, 0.74, 0)))
    root.add_child(G.node(G.mesh_cyl(0.045, 0.70, 10), steel, Vector3(0, 0.37, 0)))
    root.add_child(G.node(G.mesh_cyl(0.24, 0.028, 16), steel, Vector3(0, 0.014, 0)))
    var chair_mat := M.surface("solid", {"color": Color(0.72, 0.24, 0.18), "rough": 0.5})
    for i in 2:
        var a := PI * float(i)
        var c := Node3D.new()
        c.position = Vector3(cos(a) * 0.86, 0, sin(a) * 0.86)
        c.rotation.y = -a + PI * 0.5
        root.add_child(c)
        c.add_child(G.node(G.mesh_box(Vector3(0.42, 0.036, 0.42)), chair_mat, Vector3(0, 0.45, 0)))
        c.add_child(G.node(G.mesh_box(Vector3(0.42, 0.40, 0.032)), chair_mat,
            Vector3(0, 0.66, -0.20), Vector3(0.10, 0, 0)))
        for sx in [-0.18, 0.18]:
            for sz in [-0.18, 0.18]:
                c.add_child(G.node(G.mesh_cyl(0.016, 0.45, 6), steel,
                    Vector3(sx, 0.225, sz)))
    # 桌上的托盘 + 杯子（"刚有人坐过"）
    root.add_child(G.node(G.mesh_box(Vector3(0.34, 0.018, 0.26)),
        M.surface("solid", {"color": Color(0.62, 0.20, 0.16), "rough": 0.6}),
        Vector3(0.08, 0.77, 0.02)))
    var cup := Clutter.mug_ceramic({"seed": seed + 7})
    cup.position = Vector3(0.08, 0.78, 0.02)
    cup.scale = Vector3(0.9, 0.9, 0.9)
    root.add_child(cup)
    return root


## 公共垃圾桶：金属环身 + 内袋 + 翻盖
static func trash_bin_public(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 921))
    var steel := M.surface("metal", {"color": Color(0.52, 0.53, 0.55), "seed": seed + 1})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.19, 0.0))
    prof.append(Vector2(0.21, 0.05))
    prof.append(Vector2(0.23, 0.42))
    prof.append(Vector2(0.24, 0.50))
    prof.append(Vector2(0.20, 0.48))
    prof.append(Vector2(0.18, 0.06))
    prof.append(Vector2(0.0, 0.03))
    root.add_child(G.lathe(prof, 18, steel))
    # 袋口一圈塑料边
    root.add_child(G.node(G.mesh_torus(0.215, 0.014, 14),
        M.surface("solid", {"color": Color(0.86, 0.86, 0.88), "rough": 0.6}),
        Vector3(0, 0.49, 0)))
    # 翻盖：一块半开的圆板
    var lid := G.node(G.mesh_cyl(0.225, 0.02, 16),
        M.surface("solid", {"color": Color(0.24, 0.26, 0.28), "rough": 0.6}),
        Vector3(0, 0.54, 0.06))
    lid.rotation.x = -0.5
    root.add_child(lid)
    # 顶上的投放口标识
    root.add_child(G.node(G.mesh_quad(0.14, 0.14, true),
        M.surface("plate", {"text": "A", "color": Color(0.86, 0.84, 0.78),
            "accent": Color(0.20, 0.20, 0.22), "size": 64, "frame": false}),
        Vector3(0, 0.505, -0.14)))
    return root

## 街机柜：斜面的屏 + 摇杆与按钮 + 顶灯箱。屏幕复用电视那套换帧材质（同一批图，不多占缓存）。
static func arcade_cabinet(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 941))
    var shell := M.surface("solid", {"color": Color(0.12, 0.10, 0.18), "rough": 0.5})
    var trim := M.surface("metal", {"color": Color(0.52, 0.50, 0.56), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(0.80, 1.42, 0.86)), shell, Vector3(0, 0.71, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.84, 0.05, 0.90)), trim, Vector3(0, 0.03, 0)))
    # 屏面：朝上斜 22°，站在机器前正好看得见画面
    var scr := G.node(G.mesh_quad(0.58, 0.44, true),
        M.surface("screen", {"channel": "cartoon", "phase": 0, "size": 128, "energy": 1.3}),
        Vector3(0, 1.06, 0.16))
    scr.rotation.x = -0.38
    root.add_child(scr)
    var bezel := G.node(G.mesh_box(Vector3(0.66, 0.50, 0.03)),
        M.surface("solid", {"color": Color(0.06, 0.06, 0.08), "rough": 0.7}),
        Vector3(0, 1.05, 0.145))
    bezel.rotation.x = -0.38
    root.add_child(bezel)
    # 控制台：斜面 + 摇杆 + 两颗按钮
    root.add_child(G.node(G.mesh_box(Vector3(0.72, 0.04, 0.30)), trim,
        Vector3(0, 0.90, 0.42), Vector3(-0.30, 0, 0)))
    root.add_child(G.node(G.mesh_cyl(0.012, 0.11, 6),
        M.surface("solid", {"color": Color(0.10, 0.10, 0.11), "rough": 0.6}),
        Vector3(-0.14, 0.96, 0.42)))
    root.add_child(G.node(G.mesh_sphere(0.030, 10),
        M.surface("emissive", {"color": Color(0.86, 0.16, 0.14), "energy": 1.6}),
        Vector3(-0.14, 1.02, 0.42)))
    for i in 2:
        root.add_child(G.node(G.mesh_cyl(0.022, 0.014, 8),
            M.surface("emissive", {"color": Color(0.20, 0.62, 0.86) if i == 0
                else Color(0.90, 0.76, 0.20), "energy": 1.2}),
            Vector3(0.10 + float(i) * 0.12, 0.945, 0.44)))
    # 侧板贴一张"关卡海报"（点阵字面，读得出是块印刷品而不是一块色板）
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_quad(0.66, 1.10, true),
            M.surface("plate", {"text": "GAME", "color": Color(0.16, 0.10, 0.26),
                "accent": Color(0.92, 0.76, 0.30), "size": 128}),
            Vector3(sx * 0.405, 0.74, 0.0), Vector3(0, PI * 0.5 * sx, 0)))
    # 顶灯箱 + 一盏真灯（街机区在商场里就是一块亮地方）
    root.add_child(G.node(G.mesh_box(Vector3(0.82, 0.28, 0.20)),
        M.surface("emissive", {"color": Color(0.92, 0.44, 0.72), "energy": 1.9}),
        Vector3(0, 1.56, 0)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.92, 0.55, 0.72)
    light.light_energy = 0.60
    light.omni_range = 3.6
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 1.5, 0.3)
    return root
