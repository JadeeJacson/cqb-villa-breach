extends RefCounted
## 图书馆成品：双面书库架、阅览桌、绿罩阅读灯、目录卡柜、借还书台、还书推车、
## 移动爬梯、自习隔间、落地地球仪、报刊架、档案盒、书架分类牌、缩微胶片阅读机。
##
## 这一场的重点是**纸与木**：
## - 一面架的书走 `props_tex.book_spines()`（把书脊画进贴图）+ 架口补十几本真书；
##   逐本建模在修好三角面账之后是 60 本 ×12 面 = 720 面/排，画进贴图是 2 面/排。
## - 木器给真木纹，台面一律 `slab()`（面板 + 一条深色边，桌沿才有厚度感）；
## - 纸品用带纤维的 paper，档案盒与分类牌上的"字"用点阵 plate，能被逐像素断言。
##
## 一条边界：书库架是**能当掩体的实心架**，不做"书被打飞"。
## 掩体判定、寻路、子弹穿透都只看注册表那一个外接盒（见 props_lib 顶部注释），
## 这一层加的只是"看上去是一面书"。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")
const Lighting = preload("res://scripts/props/prop_light.gd")
const Fx = preload("res://scripts/props/prop_beacon_fx.gd")

const WOOD_OAK := Color(0.38, 0.26, 0.16)
const WOOD_DARK := Color(0.20, 0.14, 0.10)
const BRASS := Color(0.60, 0.47, 0.24)
const STEEL := Color(0.44, 0.45, 0.48)
const KRAFT := Color(0.60, 0.46, 0.29)
const PAGE := Color(0.86, 0.83, 0.72)
const LEATHER_RED := Color(0.30, 0.10, 0.09)

const SPINE_COLORS := [
    Color(0.30, 0.12, 0.10), Color(0.11, 0.19, 0.28), Color(0.19, 0.23, 0.13),
    Color(0.40, 0.30, 0.13), Color(0.15, 0.15, 0.17), Color(0.28, 0.20, 0.26),
]


# ============================================================
#  书的两种画法
# ============================================================

## 整面书阵的"主体"：一只深色体积盒 + 前面一片铺了书脊贴图的 quad。
## 为什么不直接把贴图铺在盒子上：BoxMesh 每个面各自 0..1 UV，
## 侧面会把一整排书压成几条彩色竖条，站在通道口一眼就假。
## facing = +1 朝 +Z，-1 朝 -Z（双面架两面共用一个体积，只是 quad 换边）。
static func _book_block(out: Node3D, span: float, base_y: float, z: float,
        depth: float, hmax: float, seed: int, facing: float) -> void:
    var gap := M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 7})
    var spines := M.surface("spines", {"seed": seed, "size": 256,
        "uv": Vector3(maxf(span / 1.10, 1.0), 1.0, 1.0)})
    out.add_child(G.node(G.mesh_box(Vector3(span, hmax, depth * 0.66)), gap,
        Vector3(0, base_y + hmax * 0.5, z - facing * depth * 0.17)))
    var q := G.node(G.mesh_quad(span, hmax, true), spines,
        Vector3(0, base_y + hmax * 0.5, z + facing * (depth * 0.5 - 0.012)))
    if facing < 0.0:
        q.rotation.y = PI
    out.add_child(q)


## 架口的几本**真书**：贴图给的是"远看的一排"，这几本给的是"近看的参差"。
## 一本真书 = 一只缩放过的单位盒实例，按书脊色分 4 组，最多 5 个节点。
## depth 由调用方给（不是从 hmax 推）：书架、推车、隔间里"书能伸出去多少"完全不同，
## 而这个件的外接盒就是掩体判定那一只盒 —— 书必须待在盒子里，否则玩家会撞上一排看不见的书。
static func _loose_books(out: Node3D, span: float, base_y: float, z: float,
        count: int, hmax: float, depth: float, seed: int) -> void:
    var groups: Array = []
    var flats: Array = []
    for gi in 4:
        groups.append([])
    var unit := G.mesh_box(Vector3(1.0, 1.0, 1.0))
    var n := maxi(count, 0)
    for i in n:
        var t := 0.026 + float(absi(hash(seed + i * 17)) % 5) / 100.0
        var hh := hmax * (0.72 + float(absi(hash(seed + i * 29)) % 24) / 100.0)
        var dp := depth * (0.80 + float(absi(hash(seed + i * 53)) % 20) / 100.0)
        var x := -span * 0.5 + (float(i) + 0.5) * span / float(n)
        var grp := absi(hash(seed + i * 5)) % 4
        var lean := 0.0
        if absi(hash(seed + i * 71)) % 6 == 1:
            lean = 0.16
        elif absi(hash(seed + i * 97)) % 7 == 2:
            # 横躺一本：书堆里总有人把书平放。躺着的那本**长边沿排的方向**，
            # 所以长度要夹住这一排的两端，否则整件的包围盒会被一本躺书顶出外接盒。
            var ln := minf(hh, span * 0.16)
            var fb := Basis(Vector3(ln, 0, 0), Vector3(0, t, 0), Vector3(0, 0, dp))
            var fx := clampf(x + t * 0.5, -span * 0.5 + ln * 0.5, span * 0.5 - ln * 0.5)
            flats.append(Transform3D(fb, Vector3(fx, base_y + t * 0.5, z)))
            continue
        var b := Basis(Vector3(t, 0, 0), Vector3(0, hh, 0), Vector3(0, 0, dp))
        if lean != 0.0:
            b = Basis(Vector3(0, 0, 1), lean) * b
        (groups[grp] as Array).append(Transform3D(b, Vector3(x,
            base_y + hh * 0.5 - absf(lean) * hh * 0.12, z)))
    for gi in 4:
        var list: Array = groups[gi]
        if list.is_empty():
            continue
        var mm := G.multi(unit, M.surface("solid", {
            "color": SPINE_COLORS[gi], "rough": 0.56 + float(gi) * 0.06}), list)
        if mm != null:
            out.add_child(mm)
    if not flats.is_empty():
        var fm := G.multi(unit, M.surface("solid", {
            "color": SPINE_COLORS[3], "rough": 0.62}), flats)
        if fm != null:
            out.add_child(fm)


static func _plate_quad(w: float, h: float, text: String, bg: Color, fg: Color,
        size: int = 128) -> MeshInstance3D:
    return G.node(G.mesh_quad(w, h, true), M.surface("plate", {
        "text": text, "color": bg, "accent": fg, "size": size, "face_aspect": w / h}))


# ============================================================
#  书库与阅览室
# ============================================================

## 双面书库架：钢立柱 + 共享层板 + 四面书阵 + 侧板 + 顶冠 + 两端分类牌
static func stacks_bay(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.60))
    var h := float(opts.get("h", 1.85))
    var d := float(opts.get("d", 0.60))
    var seed := int(opts.get("seed", 1601))
    var wood := M.surface("wood", {"tone": WOOD_OAK, "seed": seed + 1, "planks": 3,
        "uv": Vector3(3, 2, 1)})
    var dark := M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 2})
    var steel := M.surface("metal", {"color": STEEL, "seed": seed + 3})
    # 立柱三根：两端 + 中央。跨 2.6m 的层板没有中柱会看着要塌。
    # 两端那两根要往里让出柱自身的一半宽，否则整件比"外接盒"胖出 2.5cm（量出来的）。
    var posts: Array = []
    for i in 3:
        var px := -w * 0.5 + 0.024 + float(i) * (w - 0.048) * 0.5
        posts.append(Transform3D(Basis.IDENTITY, Vector3(px, h * 0.5, 0)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.048, h, d - 0.05)), steel, posts))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.022, h, d)), wood,
            Vector3(sx * (w * 0.5 - 0.011), h * 0.5, 0)))
    # 中央背板：书不会穿过中柱插进对面那一排
    root.add_child(G.node(G.mesh_box(Vector3(0.014, h - 0.08, d - 0.12)), dark,
        Vector3(0, h * 0.5, 0)))
    var levels: Array = [0.06, 0.50, 0.94, 1.38]
    for y in levels:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.024, d - 0.02)), wood,
            Vector3(0, y, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.05, d)), wood, Vector3(0, h - 0.025, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.14, 0.05, d - 0.14)), dark,
        Vector3(0, 0.025, 0)))
    # 书阵：每层两面，各一格贴图书墙 + 架口 7 本真书
    for li in levels.size():
        var y := float(levels[li])
        for fz in [1.0, -1.0]:
            var sd := seed + li * 311 + int((float(fz) + 1.0) * 0.5) * 97
            _book_block(root, w - 0.16, y + 0.012, fz * (d * 0.25), 0.22, 0.36, sd, fz)
            _loose_books(root, w - 0.20, y + 0.014, fz * (d * 0.5 - 0.10), 7, 0.34, 0.18, sd + 7)
    # 两端分类牌：站在通道口就能读到这面架归哪类
    for sx in [-1.0, 1.0]:
        var p := _plate_quad(0.20, 0.07, String(opts.get("label", "800")),
            Color(0.12, 0.20, 0.36), Color(0.90, 0.88, 0.80), 64)
        p.position = Vector3(sx * (w * 0.5 + 0.002), 1.62, 0)
        p.rotation.y = sx * PI * 0.5
        root.add_child(p)
    return root


## 阅览桌：厚木面 + 中缝灯槽 + 四条榫接桌腿 + 底下行李搁板
static func library_table(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.74))
    var d := float(opts.get("d", 1.00))
    var seed := int(opts.get("seed", 1621))
    var wood := M.surface("wood", {"tone": WOOD_OAK, "seed": seed + 1, "planks": 4,
        "uv": Vector3(4, 1, 2)})
    var edge := M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 2})
    root.add_child(G.slab(Vector3(w, 0.045, d), wood, edge, Vector3(0, 0.755, 0)))
    # 桌面中缝：两个人对坐时各自的书不会滑到对方那边
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.20, 0.030, 0.055)), edge,
        Vector3(0, 0.775, 0)))
    for sx in [-w * 0.5 + 0.10, w * 0.5 - 0.10]:
        for sz in [-d * 0.5 + 0.10, d * 0.5 - 0.10]:
            root.add_child(G.leg(0.036, 0.028, 0.73, wood, Vector3(sx, 0.735, sz)))
    # 下层的行李搁板：阅览桌底下总有个放包的地方
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.30, 0.022, 0.34)), edge,
        Vector3(0, 0.22, -d * 0.5 + 0.28)))
    # 四条横撑（桌腿之间，桌子才不是一张薄板踩高跷）
    for sz in [-d * 0.5 + 0.10, d * 0.5 - 0.10]:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.20, 0.045, 0.030)), wood,
            Vector3(0, 0.30, sz)))
    return root


## 绿罩阅读灯（banker's lamp）：黄铜座 + 两头灯柱 + 一块斜扣的绿玻璃罩 + 真灯
static func reading_lamp(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1641))
    var brass := M.surface("metal", {"color": BRASS, "seed": seed + 1})
    var brass_dark := M.surface("metal", {"color": BRASS.darkened(0.42), "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.016, 0.16)), brass, Vector3(0, 0.008, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.25, 0.014, 0.12)), brass_dark,
        Vector3(0, 0.023, 0)))
    for sx in [-0.115, 0.115]:
        root.add_child(G.knob(0.017, brass, Vector3(sx, 0.050, 0)))
        root.add_child(G.node(G.mesh_cyl(0.0065, 0.085, 6), brass, Vector3(sx, 0.098, 0)))
    # 罩：绿玻璃 + 从里面透出来的光。emission 直接写在这块**新建**的材质上
    # （M.glass() 每次返回新对象，不像 surface() 走缓存，所以不会串到别的玻璃件）
    var shade_mat := M.glass(Color(0.10, 0.34, 0.20), 0.32)
    shade_mat.emission_enabled = true
    shade_mat.emission = Color(0.24, 0.54, 0.32)
    shade_mat.emission_energy_multiplier = 0.55
    var shade := G.node(G.mesh_box(Vector3(0.29, 0.070, 0.145)), shade_mat,
        Vector3(0, 0.163, 0))
    shade.rotation.x = -0.13
    root.add_child(shade)
    # 罩上下两道黄铜压边
    for sx in [-0.145, 0.145]:
        var rib := G.node(G.mesh_box(Vector3(0.006, 0.076, 0.152)), brass,
            Vector3(sx, 0.163, 0))
        rib.rotation.x = -0.13
        root.add_child(rib)
    var b := Lighting.bulb_node(0.019, 2900.0, bool(opts.get("on", true)), true,
        float(opts.get("energy", 0.55)), 3.2)
    (b["node"] as Node3D).position = Vector3(0, 0.122, 0.004)
    root.add_child(b["node"])
    var fx: Node = b["fx"]
    fx.shade = shade
    fx.base_energy = float(opts.get("energy", 0.55))
    # 灯座侧面的一个小拨钮（开关）：不接玩法，纯读得出来
    root.add_child(G.node(G.mesh_cyl(0.006, 0.026, 6), brass_dark,
        Vector3(0.115, 0.030, 0.075), Vector3(PI * 0.5, 0, 0)))
    return root


## 目录卡片柜：4×3 抽屉面（实例化）+ 铜拉环 + 一格拉开的抽屉 + 顶上一块斜面标牌
static func card_catalog(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.10))
    var d := float(opts.get("d", 0.55))
    var seed := int(opts.get("seed", 1661))
    var wood := M.surface("wood", {"tone": WOOD_OAK.darkened(0.12), "seed": seed + 1,
        "planks": 3, "uv": Vector3(3, 2, 1)})
    var brass := M.surface("metal", {"color": BRASS, "seed": seed + 2})
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.04, 0.80, d - 0.03)), wood,
        Vector3(0, 0.43, 0)))
    root.add_child(G.slab(Vector3(w, 0.05, d), wood,
        M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 3}), Vector3(0, 0.855, 0)))
    for sx in [-w * 0.5 + 0.07, w * 0.5 - 0.07]:
        for sz in [-d * 0.5 + 0.06, d * 0.5 - 0.06]:
            root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.03, 0.05)), wood,
                Vector3(sx, 0.015, sz)))
    # 12 格抽屉面 + 拉环：两次实例化
    var fronts: Array = []
    var pulls: Array = []
    var cw := (w - 0.10) / 4.0
    var ch := (0.80 - 0.10) / 3.0
    for r in 3:
        for c in 4:
            if r == 1 and c == 2:
                continue          # 这一格是拉开的那一格，单独摆
            var x := -w * 0.5 + 0.05 + (float(c) + 0.5) * cw
            var y := 0.10 + (float(r) + 0.5) * ch
            fronts.append(Transform3D(Basis.IDENTITY, Vector3(x, y, d * 0.5 - 0.004)))
            pulls.append(Transform3D(Basis(Vector3.UP, PI * 0.5),
                Vector3(x, y - ch * 0.14, d * 0.5 + 0.018)))
    root.add_child(G.multi(G.mesh_box(Vector3(cw - 0.012, ch - 0.012, 0.016)),
        M.surface("veneer", {"tone": WOOD_OAK.lightened(0.06), "seed": seed + 4}), fronts))
    root.add_child(G.multi(G.mesh_torus(0.020, 0.004, 7), brass, pulls))
    # 拉开的那一格：面板 + 两侧帮 + 里头一叠卡片
    var ox := -w * 0.5 + 0.05 + 2.5 * cw
    var oy := 0.10 + 1.5 * ch
    var oz := d * 0.5 + 0.16
    root.add_child(G.node(G.mesh_box(Vector3(cw - 0.012, ch - 0.012, 0.016)),
        M.surface("veneer", {"tone": WOOD_OAK.lightened(0.06), "seed": seed + 4}),
        Vector3(ox, oy, oz)))
    root.add_child(G.node(G.mesh_box(Vector3(cw - 0.02, 0.012, 0.17)), wood,
        Vector3(ox, oy - ch * 0.4, oz - 0.09)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.010, ch * 0.7, 0.17)), wood,
            Vector3(ox + sx * (cw * 0.5 - 0.014), oy, oz - 0.09)))
    var cards: Array = []
    for i in 5:
        cards.append(Transform3D(Basis(Vector3(0, 0, 1), 0.02 * float(i - 2)),
            Vector3(ox - 0.03 + float(i) * 0.014, oy + ch * 0.05, oz - 0.10)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.004, ch * 0.52, 0.11)),
        M.surface("paper", {"color": Color(0.90, 0.88, 0.78), "seed": seed + 5, "size": 64}),
        cards))
    var pull := G.node(G.mesh_torus(0.020, 0.004, 7), brass, Vector3(ox, oy - ch * 0.14, oz + 0.010))
    pull.rotation.x = PI * 0.5
    root.add_child(pull)
    # 顶上斜放的"卡片目录"牌
    var sign := _plate_quad(0.42, 0.09, String(opts.get("text", "CAT")),
        Color(0.14, 0.22, 0.40), Color(0.90, 0.88, 0.80), 128)
    sign.position = Vector3(0, 0.90, d * 0.5 - 0.06)
    sign.rotation.x = -0.62
    root.add_child(sign)
    return root


## 借还书台：柜身 + 台面 + 前沿交易台 + 还书口 + 一台日期章 + 一块 RETURN 牌
static func lending_desk(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 3.40))
    var d := float(opts.get("d", 0.62))
    var seed := int(opts.get("seed", 1681))
    var wood := M.surface("veneer", {"tone": WOOD_OAK.darkened(0.10), "seed": seed + 1})
    var dark := M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 2})
    var steel := M.surface("metal", {"color": STEEL, "seed": seed + 3})
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.80, d - 0.06)), wood,
        Vector3(0, 0.40, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.76, 0.02)), dark,
        Vector3(0, 0.40, -d * 0.5 + 0.02)))
    root.add_child(G.slab(Vector3(w, 0.05, d), wood, dark, Vector3(0, 0.825, 0)))
    # 前沿交易台：读者把书递上来的那一格，比台面高一截
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.10, 0.15)), wood,
        Vector3(0, 0.90, d * 0.5 - 0.06)))
    # 还书口：台面后段一个斜下来的暗口 + 里面一只筐
    root.add_child(G.node(G.mesh_box(Vector3(0.42, 0.012, 0.30)),
        M.surface("solid", {"color": Color(0.05, 0.05, 0.06), "rough": 0.9}),
        Vector3(w * 0.5 - 0.42, 0.845, -0.06)))
    root.add_child(G.node(G.mesh_box(Vector3(0.40, 0.20, 0.28)), steel,
        Vector3(w * 0.5 - 0.42, 0.72, -0.06)))
    # 日期章：底座 + 手柄 + 一小条印台
    root.add_child(G.node(G.mesh_box(Vector3(0.09, 0.05, 0.06)), dark,
        Vector3(-w * 0.5 + 0.36, 0.875, 0.06)))
    root.add_child(G.node(G.mesh_cyl(0.010, 0.06, 8), dark,
        Vector3(-w * 0.5 + 0.36, 0.93, 0.06)))
    root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.016, 0.03)),
        M.surface("metal", {"color": BRASS, "seed": seed + 4}),
        Vector3(-w * 0.5 + 0.36, 0.962, 0.06)))
    root.add_child(G.node(G.mesh_box(Vector3(0.07, 0.018, 0.05)),
        M.surface("solid", {"color": Color(0.16, 0.10, 0.28), "rough": 0.6}),
        Vector3(-w * 0.5 + 0.50, 0.875, 0.06)))
    # 一台小显示器（不算灯：只有一张静态画面，没挂光源）
    root.add_child(G.node(G.mesh_box(Vector3(0.34, 0.26, 0.035)),
        M.surface("solid", {"color": Color(0.10, 0.10, 0.12), "rough": 0.55}),
        Vector3(-w * 0.5 + 0.90, 0.96, -0.10)))
    var scr := G.node(G.mesh_quad(0.30, 0.21, true), M.surface("screen",
        {"channel": "slate", "phase": 0, "size": 128, "energy": 0.7}),
        Vector3(-w * 0.5 + 0.90, 0.96, -0.08))
    scr.rotation.x = -0.10
    root.add_child(scr)
    var sign := _plate_quad(0.54, 0.10, String(opts.get("text", "RETURN")),
        Color(0.10, 0.26, 0.20), Color(0.92, 0.90, 0.82), 128)
    sign.position = Vector3(-w * 0.5 + 1.20, 0.44, d * 0.5 + 0.012)
    root.add_child(sign)
    return root


## 还书推车：两层板 + 四立柱 + 推手 + 四轮 + 车上几本乱书
static func book_cart(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.92))
    var d := float(opts.get("d", 0.55))
    var seed := int(opts.get("seed", 1701))
    var wood := M.surface("wood", {"tone": WOOD_OAK, "seed": seed + 1, "planks": 2,
        "uv": Vector3(2, 1, 1)})
    var steel := M.surface("metal", {"color": STEEL, "seed": seed + 2})
    for y in [0.24, 0.66]:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.04, 0.022, d - 0.04)), wood,
            Vector3(0, y, 0)))
        # 三边围边：书不会从车上滑下来
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.04, 0.07, 0.016)), wood,
            Vector3(0, y + 0.045, -d * 0.5 + 0.03)))
        for sx in [-w * 0.5 + 0.03, w * 0.5 - 0.03]:
            root.add_child(G.node(G.mesh_box(Vector3(0.016, 0.07, d - 0.06)), wood,
                Vector3(sx, y + 0.045, 0)))
    for sx in [-w * 0.5 + 0.035, w * 0.5 - 0.035]:
        for sz in [-d * 0.5 + 0.035, d * 0.5 - 0.035]:
            root.add_child(G.node(G.mesh_cyl(0.016, 0.64, 8), steel,
                Vector3(sx, 0.32, sz)))
            var wheel := G.node(G.mesh_cyl(0.045, 0.026, 10),
                M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.75}),
                Vector3(sx, 0.045, sz))
            wheel.rotation.z = PI * 0.5
            root.add_child(wheel)
    # 推手：一根横杆 + 两段立杆（在 +Z 那侧）
    root.add_child(G.node(G.mesh_cyl(0.014, 0.44, 8), steel, Vector3(0, 0.86, d * 0.5 - 0.02),
        Vector3(0, 0, PI * 0.5)))
    for sx in [-0.20, 0.20]:
        root.add_child(G.node(G.mesh_cyl(0.014, 0.22, 8), steel,
            Vector3(sx, 0.75, d * 0.5 - 0.02)))
    _loose_books(root, w - 0.16, 0.682, 0.0, 9, 0.30, 0.32, seed + 11)
    _loose_books(root, w - 0.20, 0.262, 0.02, 6, 0.30, 0.30, seed + 23)
    return root


## 移动爬梯：两侧斜边 + 六级踏棍（实例化）+ 顶部小平台 + 扶手环 + 两只脚轮
static func rolling_ladder(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 2.40))
    var seed := int(opts.get("seed", 1721))
    var wood := M.surface("wood", {"tone": WOOD_OAK.darkened(0.08), "seed": seed + 1,
        "planks": 2, "uv": Vector3(1, 3, 1)})
    var steel := M.surface("metal", {"color": STEEL, "seed": seed + 2})
    var body := Node3D.new()
    body.rotation.x = -0.055            # 微微靠向书架：站上去才够得到第五层
    root.add_child(body)
    for sx in [-0.22, 0.22]:
        body.add_child(G.node(G.mesh_box(Vector3(0.05, h, 0.05)), wood,
            Vector3(sx, h * 0.5, 0)))
    var rungs: Array = []
    for i in 6:
        rungs.append(Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5),
            Vector3(0, 0.30 + float(i) * 0.34, 0)))
    body.add_child(G.multi(G.mesh_cyl(0.017, 0.40, 8), wood, rungs))
    # 顶部平台 + 扶手环（环用三段扫出来的，比一个 torus 更像"工地上焊的管子"）
    body.add_child(G.node(G.mesh_box(Vector3(0.50, 0.035, 0.42)), steel,
        Vector3(0, 2.14, 0.02)))
    for sx in [-0.22, 0.22]:
        body.add_child(G.node(G.mesh_cyl(0.014, 0.34, 8), steel,
            Vector3(sx, 2.32, 0.16)))
    body.add_child(G.sweep(PackedVector3Array([Vector3(-0.22, 2.49, 0.16),
        Vector3(0.0, 2.55, 0.20), Vector3(0.22, 2.49, 0.16)]),
        0.014, steel, Vector3.ZERO, false, 6))
    for sx in [-0.22, 0.22]:
        var wheel := G.node(G.mesh_cyl(0.038, 0.024, 10),
            M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.7}),
            Vector3(sx, 0.038, 0.18))
        wheel.rotation.z = PI * 0.5
        root.add_child(wheel)
    return root


## 自习隔间：桌面 + 三面围板 + 顶上一格搁书 + 一盏夹灯（真发光）
static func study_carrel(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.40))
    var d := float(opts.get("d", 0.68))
    var seed := int(opts.get("seed", 1741))
    var wood := M.surface("wood", {"tone": WOOD_OAK, "seed": seed + 1, "planks": 3,
        "uv": Vector3(3, 2, 1)})
    var dark := M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 2})
    root.add_child(G.slab(Vector3(w - 0.04, 0.045, d), wood, dark, Vector3(0, 0.735, 0)))
    for sx in [-w * 0.5 + 0.02, w * 0.5 - 0.02]:
        root.add_child(G.node(G.mesh_box(Vector3(0.04, 0.66, d)), wood,
            Vector3(sx, 1.06, 0)))
        for sz in [-d * 0.5 + 0.08, d * 0.5 - 0.08]:
            root.add_child(G.leg(0.030, 0.024, 0.71, wood, Vector3(sx, 0.71, sz)))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.66, 0.035)), wood,
        Vector3(0, 1.06, -d * 0.5 + 0.018)))
    # 围板内侧那格搁书的小板 + 一小排书（书不能高出隔间，否则外接盒包不住）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.12, 0.022, 0.22)), dark,
        Vector3(0, 1.22, -d * 0.5 + 0.15)))
    _loose_books(root, w - 0.30, 1.232, -d * 0.5 + 0.16, 8, 0.15, 0.14, seed + 9)
    # 夹灯：一根可弯的臂 + 一个小铝罩 + 一盏往桌面打的光
    var lamp := Node3D.new()
    lamp.position = Vector3(w * 0.5 - 0.16, 0.76, -d * 0.5 + 0.12)
    root.add_child(lamp)
    lamp.add_child(G.node(G.mesh_cyl(0.011, 0.40, 6),
        M.surface("metal", {"color": STEEL, "seed": seed + 3}), Vector3(0, 0.20, 0)))
    lamp.add_child(G.node(G.mesh_cyl(0.011, 0.18, 6),
        M.surface("metal", {"color": STEEL, "seed": seed + 4}),
        Vector3(-0.08, 0.40, 0.0), Vector3(0, 0, 1.15)))
    var head := Node3D.new()
    head.position = Vector3(-0.17, 0.42, 0.02)
    head.rotation.x = 0.55
    lamp.add_child(head)
    var prof := PackedVector2Array()
    prof.append(Vector2(0.02, 0.0))
    prof.append(Vector2(0.055, -0.03))
    prof.append(Vector2(0.070, -0.075))
    prof.append(Vector2(0.0, -0.078))
    head.add_child(G.lathe(prof, 12, M.surface("metal", {"color": Color(0.52, 0.53, 0.55),
        "seed": seed + 5}), Vector3(0, 0, 0)))
    head.add_child(G.node(G.mesh_sphere(0.017, 8),
        M.surface("emissive", {"color": Color(1.0, 0.92, 0.74), "energy": 4.2}),
        Vector3(0, -0.05, 0)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(1.0, 0.90, 0.70)
    light.light_energy = 0.42
    light.omni_range = 2.4
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    head.add_child(light)
    light.position = Vector3(0, -0.09, 0.04)
    return root


# ============================================================
#  阅览室里的"公共件"
# ============================================================

## 落地地球仪：木座 + 黄铜柱 + 斜轴 + 真的世界地图球 + 子午环（缓慢自转）
static func globe_stand(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1761))
    var wood := M.surface("wood", {"tone": WOOD_OAK.darkened(0.14), "seed": seed + 1,
        "planks": 2, "uv": Vector3(2, 1, 2)})
    var brass := M.surface("metal", {"color": BRASS, "seed": seed + 2})
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.20, 0.0))
    prof.append(Vector2(0.205, 0.012))
    prof.append(Vector2(0.150, 0.030))
    prof.append(Vector2(0.070, 0.050))
    prof.append(Vector2(0.045, 0.140))
    prof.append(Vector2(0.038, 0.620))
    prof.append(Vector2(0.060, 0.660))
    prof.append(Vector2(0.0, 0.670))
    root.add_child(G.lathe(prof, 16, wood))
    var tilt := Node3D.new()
    tilt.name = "Axis"
    tilt.position = Vector3(0, 0.70, 0)
    tilt.rotation.z = 0.4098            # 23.5°：地轴本来就是歪的
    root.add_child(tilt)
    var sphere := G.node(G.mesh_sphere(0.175, 20),
        M.surface("globe", {"seed": seed + 3, "size": 256}), Vector3(0, 0.18, 0))
    sphere.name = "Globe"
    tilt.add_child(sphere)
    # 子午环：TorusMesh 本来就躺在 XZ，转 90° 才立起来变成"围着球的圈"
    var ring := G.node(G.mesh_torus(0.192, 0.008, 20), brass, Vector3(0, 0.18, 0))
    ring.rotation.x = PI * 0.5
    tilt.add_child(ring)
    for sy in [-1.0, 1.0]:
        tilt.add_child(G.node(G.mesh_cyl(0.012, 0.026, 8), brass,
            Vector3(0, 0.18 + sy * 0.192, 0)))
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.SPIN
    fx.targets = [sphere]
    fx.speed = 0.055
    tilt.add_child(fx)
    return root


## 报刊架：两侧框 + 三层斜板 + 每层一叠折报 + 顶上一块 NEWS 牌
static func newspaper_rack(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.82))
    var seed := int(opts.get("seed", 1781))
    var steel := M.surface("metal", {"color": STEEL, "seed": seed + 1})
    var paper := M.surface("paper", {"color": Color(0.90, 0.88, 0.82), "seed": seed + 2,
        "size": 64})
    for sx in [-w * 0.5, w * 0.5]:
        root.add_child(G.node(G.mesh_box(Vector3(0.028, 1.20, 0.46)), steel,
            Vector3(sx, 0.60, 0)))
    var unit := G.mesh_box(Vector3(1.0, 1.0, 1.0))
    var stacks: Array = []
    for ti in 3:
        var y := 0.30 + float(ti) * 0.34
        var tier := G.node(G.mesh_box(Vector3(w - 0.04, 0.016, 0.36)), steel,
            Vector3(0, y, 0.02))
        tier.rotation.x = -0.38
        root.add_child(tier)
        stacks.append_array(_newspaper_poses(w, seed, ti, tier.transform))
    var folded_papers := G.multi(unit, paper, stacks)
    folded_papers.name = "NewspaperStacks"
    root.add_child(folded_papers)
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.04, 0.03, 0.10)), steel,
        Vector3(0, 1.16, -0.16)))
    var sign := _plate_quad(0.46, 0.11, String(opts.get("text", "NEWS")),
        Color(0.34, 0.10, 0.09), Color(0.92, 0.90, 0.82), 128)
    sign.position = Vector3(0, 1.30, -0.14)
    sign.rotation.x = -0.16
    # The printed face previously floated above the rail. A slim backing and
    # one centered metal bracket connect it without changing its printed UVs.
    var backing := G.node(G.mesh_box(Vector3(0.46, 0.11, 0.012)), steel,
        sign.position + sign.basis * Vector3(0, 0, -0.007), sign.rotation)
    backing.name = "NewspaperSignBacking"
    root.add_child(backing)
    var bracket := G.node(G.mesh_box(Vector3(0.034, 0.115, 0.022)), steel,
        Vector3(0, 1.2225, -0.155))
    bracket.name = "NewspaperSignBracket"
    root.add_child(bracket)
    root.add_child(sign)
    return root


## Six decorative folded-paper stacks. Work in shelf-local coordinates so
## the entire bottom face rests exactly on the sloped board; only the paper
## poses change, not the rack, sign, material or instance count.
static func _newspaper_poses(w: float, seed: int, tier: int, shelf: Transform3D) -> Array[Transform3D]:
    var result: Array[Transform3D] = []
    var inside := maxf(w - 0.04, 0.001)
    var gap := minf(0.02, inside * 0.05)
    var paper_width := minf(0.32, (inside - gap) * 0.46)
    for k in 2:
        var hh := 0.018 + float(absi(hash(seed + tier * 17 + k * 5)) % 12) / 1000.0
        # The unit BoxMesh needs three orthogonal scale columns, not a
        # single diagonal column and two zeros (which flattened the papers).
        var scale_basis := Basis.from_scale(Vector3(paper_width, hh, 0.24))
        var center := Vector3((float(k) - 0.5) * (paper_width + gap), 0.008 + hh * 0.5, 0.02)
        result.append(shelf * Transform3D(scale_basis, center))
    return result


## 档案盒一排：牛皮纸盒（实例化，每只宽度/高度略不同）+ 白标签 + 一只斜靠的盖子
static func archive_boxes(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.20))
    var seed := int(opts.get("seed", 1801))
    var kraft := M.surface("crate", {"tone": KRAFT, "seed": seed + 1})
    var unit := G.mesh_box(Vector3(1.0, 1.0, 1.0))
    var boxes: Array = []
    var labels: Array = []
    var x := -w * 0.5
    var i := 0
    while x < w * 0.5 - 0.10:
        var bw := 0.14 + float(absi(hash(seed + i * 23)) % 6) / 100.0
        var bh := 0.24 + float(absi(hash(seed + i * 37)) % 8) / 100.0
        # 装不下的那只别硬摆：一整排盒子的外接宽度会被最后一只顶出去
        if x + bw > w * 0.5 - 0.005:
            break
        boxes.append(Transform3D(Basis(Vector3(bw, 0, 0), Vector3(0, bh, 0),
            Vector3(0, 0, 0.30)), Vector3(x + bw * 0.5, bh * 0.5, 0)))
        # 标签贴在盒子的前唇（开口朝外，站着就能读）
        labels.append(Transform3D(Basis.IDENTITY,
            Vector3(x + bw * 0.5, bh * 0.62, 0.1515)))
        x += bw + 0.006
        i += 1
    root.add_child(G.multi(unit, kraft, boxes))
    # 标签：一只 0.18×0.07 的白面 quad 实例化。为什么不用一个 quad 贴一整条：
    # 每只盒子宽度不同，标签要各自居中。
    var lab := G.mesh_quad(0.16, 0.062, true)
    root.add_child(G.multi(lab, M.surface("paper", {"color": Color(0.93, 0.92, 0.88),
        "seed": seed + 2, "size": 64}), labels))
    # 最右一只盖着但没压严：盖子斜靠上去，档案室永远是这个样子
    var lid := G.node(G.mesh_box(Vector3(0.20, 0.012, 0.30)),
        M.surface("crate", {"tone": KRAFT.darkened(0.12), "seed": seed + 3}),
        Vector3(w * 0.5 - 0.12, 0.30, 0.03))
    lid.rotation.x = -0.42
    lid.rotation.z = 0.06
    root.add_child(lid)
    # 敞口的两三只文件夹探出来
    var folders: Array = []
    for k in 3:
        folders.append(Transform3D(
            Basis(Vector3(0.012, 0, 0), Vector3(0, 0.20, 0), Vector3(0, 0, 0.26))
            * Basis(Vector3(0, 0, 1), 0.10 * float(k - 1)),
            Vector3(-w * 0.5 + 0.20 + float(k) * 0.34, 0.24, 0.0)))
    root.add_child(G.multi(unit, M.surface("paper", {"color": Color(0.80, 0.78, 0.70),
        "seed": seed + 4, "size": 64}), folders))
    return root


## 书架侧面的分类牌：铜框 + 点阵数字 + 两只上墙夹片
static func shelf_sign(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1821))
    var brass := M.surface("metal", {"color": BRASS, "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.15, 0.012)),
        M.surface("solid", {"color": Color(0.12, 0.16, 0.22), "rough": 0.5}),
        Vector3(0, 0, 0.006)))
    root.add_child(G.frame_bars(0.30, 0.15, 0.014, 0.020, brass, Vector3(0, 0, 0.010)))
    var face := _plate_quad(0.25, 0.10, String(opts.get("text", "800")),
        Color(0.10, 0.14, 0.20), Color(0.92, 0.88, 0.72), 64)
    face.position = Vector3(0, 0, 0.014)
    root.add_child(face)
    for sy in [-0.055, 0.055]:
        root.add_child(G.node(G.mesh_box(Vector3(0.018, 0.020, 0.048)), brass,
            Vector3(0, sy, -0.024)))
    return root


## 缩微胶片阅读机：机身 + 斜控制台 + 一块亮着的屏（画面不动，看的是文件）+ 键盘阵
static func microfiche_reader(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1841))
    var shell := M.surface("solid", {"color": Color(0.80, 0.79, 0.74), "rough": 0.55})
    var dark := M.surface("solid", {"color": Color(0.14, 0.15, 0.16), "rough": 0.6})
    root.add_child(G.node(G.mesh_box(Vector3(0.58, 0.16, 0.42)), shell, Vector3(0, 0.08, 0)))
    var console := G.node(G.mesh_box(Vector3(0.58, 0.05, 0.30)), shell, Vector3(0, 0.19, 0.14))
    console.rotation.x = -0.36
    root.add_child(console)
    # 屏：一台老 CRT 的样子——鼓面 + 深罩
    root.add_child(G.node(G.mesh_box(Vector3(0.50, 0.34, 0.06)), dark, Vector3(0, 0.40, -0.16)))
    var scr := G.node(G.mesh_quad(0.42, 0.27, true),
        M.surface("screen", {"channel": "news", "phase": 0, "size": 128, "energy": 0.85}),
        Vector3(0, 0.40, -0.125))
    scr.rotation.x = -0.06
    root.add_child(scr)
    for sx in [-0.26, 0.26]:
        root.add_child(G.node(G.mesh_box(Vector3(0.03, 0.36, 0.30)), dark,
            Vector3(sx, 0.40, -0.02)))
    root.add_child(G.node(G.mesh_box(Vector3(0.52, 0.03, 0.10)), dark, Vector3(0, 0.585, -0.14)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.86, 0.92, 1.0)
    light.light_energy = 0.30
    light.omni_range = 2.2
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 0.42, 0.14)
    # 键盘：3×6 一小排键帽（实例化）
    var keys: Array = []
    for r in 3:
        for c in 6:
            keys.append(Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)),
                Vector3(-0.20 + float(c) * 0.08, 0.168 + float(r) * 0.006,
                    0.26 - float(r) * 0.06)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.055, 0.014, 0.045)),
        M.surface("solid", {"color": Color(0.30, 0.31, 0.33), "rough": 0.7}), keys))
    return root
