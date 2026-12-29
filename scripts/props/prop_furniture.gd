extends RefCounted
## 家具成品：沙发／椅子／床／桌／柜／架。
##
## 白模期的一件家具 = 一个盒子；这里的一件 = 「外壳盒 + 软包件 + 腿 + 缝与线脚」。
## 碰撞仍然只有一个外接盒（props_lib 统一挂），所以掩体点、寻路、穿弹判定一个都不用改。
##
## 三件让"像家具"而不是"像盒子"的事：
## 1) **软包用超椭球**（props_geo.rounded_box，power 4~7）：坐垫/靠垫/被子是有边有角的鼓，
##    不是胶囊也不是方块。这是沙发和"一坨盒子"之间最大的差距。
## 2) **面板有内凹缝**：柜门、抽屉、床头板都是"主面板 + 内框浅槽"，缝在侧光下才读得出是门。
## 3) **腿是锥的、往外撇**：四条一样的直筒腿一眼假；上粗下细 + 1°~3° 外撇 + 落在地上才像木工。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const FabricChart := preload("res://scripts/props/bed_linen_finish.gd")
const SofaThrow := preload("res://scripts/props/sofa_arm_throw.gd")
const BedThrow := preload("res://scripts/props/bed_throw_finish.gd")
const DeskLaptop := preload("res://scripts/props/desk_laptop_finish.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")

const SOFA_GREEN := Color(0.20, 0.28, 0.24)
const LEATHER_BROWN := Color(0.28, 0.17, 0.12)
const WOOD_MID := Color(0.42, 0.29, 0.18)
const WOOD_DARK := Color(0.26, 0.18, 0.12)
const CREAM := Color(0.80, 0.77, 0.70)


## 四条锥腿：外撇角按对角线方向给，落点在尺寸内侧 inset 处
static func _legs(parent: Node3D, w: float, d: float, h: float, r: float, mat: Material,
        inset := 0.06, splay := 0.035, from_top := false) -> void:
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            var x: float = float(sx) * (w * 0.5 - inset)
            var z: float = float(sz) * (d * 0.5 - inset)
            var leg := G.node(G.mesh_taper(r * 0.62, r, h, 10), mat,
                Vector3(x, (h * 0.5) if not from_top else (-h * 0.5), z))
            leg.rotation.x = sz * splay
            leg.rotation.z = -sx * splay
            parent.add_child(leg)


# ============================================================
#  坐具
# ============================================================

static func sofa_3seat(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.60))
    var d := float(opts.get("d", 0.98))
    var seat_h := 0.42
    var seed := int(opts.get("seed", 411))
    var cloth := M.surface("fabric", {"color": opts.get("tone", SOFA_GREEN), "seed": seed + 1,
        "thread": 30, "uv": Vector3(2, 2, 2), "wear": 0.30})
    var cloth_dark := M.surface("fabric", {"color": Color(0.16, 0.22, 0.19), "seed": seed + 2,
        "thread": 30, "uv": Vector3(2, 2, 2)})
    var wood_leg := M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 3})

    # 座框：底盒 + 后背板（后背比座面高出一截，软包才有个靠的东西）
    root.add_child(FabricChart.panel(Vector3(w, 0.24, d - 0.14), 7.0, cloth_dark,
        Vector3(0, 0.20, 0.02), 12))
    root.add_child(G.node(G.mesh_box(Vector3(w, seat_h + 0.30, 0.16)), cloth_dark,
        Vector3(0, (seat_h + 0.30) * 0.5 + 0.06, -d * 0.5 + 0.11)))
    # 三块坐垫：圆角鼓包，彼此留 8mm 缝
    var cw := (w - 0.30) / 3.0
    for i in 3:
        var cx := -((w - 0.30) * 0.5) + cw * (float(i) + 0.5)
        root.add_child(FabricChart.panel(Vector3(cw - 0.02, 0.17, d - 0.26), 4.6, cloth,
            Vector3(cx, seat_h - 0.02, 0.05), 12))
        # 靠背垫：往后仰 12°，贴在背板上
        var bc := FabricChart.panel(Vector3(cw - 0.03, 0.36, 0.16), 4.2, cloth,
            Vector3(cx, seat_h + 0.24, -d * 0.5 + 0.20), 12)
        bc.rotation.x = 0.21
        root.add_child(bc)
    # 两个扶手：软包 + 顶面略鼓
    for sx in [-1.0, 1.0]:
        root.add_child(FabricChart.panel(Vector3(0.17, seat_h + 0.14, d - 0.10), 6.0, cloth_dark,
            Vector3(sx * (w * 0.5 - 0.085), (seat_h + 0.14) * 0.5 + 0.06, 0.02), 12))
        root.add_child(FabricChart.panel(Vector3(0.19, 0.09, d - 0.06), 3.6, cloth,
            Vector3(sx * (w * 0.5 - 0.085), seat_h + 0.17, 0.02), 10))
    # 扶手前沿的一圈滚边（sweep 出来的圆线，光在上面走出一条高光）
    var piping := M.surface("fabric", {"color": Color(0.34, 0.40, 0.34), "seed": seed + 4,
        "thread": 18})
    for sx in [-1.0, 1.0]:
        root.add_child(G.sweep(PackedVector3Array([
            Vector3(sx * (w * 0.5 - 0.17), seat_h + 0.20, d * 0.5 - 0.06),
            Vector3(sx * (w * 0.5 - 0.085), seat_h + 0.22, d * 0.5 - 0.02),
            Vector3(sx * (w * 0.5 - 0.02), seat_h + 0.20, d * 0.5 - 0.09)]),
            0.010, piping, Vector3.ZERO, false, 5))
    _legs(root, w, d, 0.09, 0.030, wood_leg, 0.14, 0.06)
    # 沙发上随手放的东西：一条毯子搭在扶手上 + 一个抱枕
    var throw_mat := M.surface("fabric", {"color": Color(0.42, 0.30, 0.26), "seed": seed + 5,
        "thread": 24})
    var thr := G.node(SofaThrow.mesh(d), throw_mat,
        Vector3(w * 0.5 - 0.085, seat_h + 0.215, 0.03))
    thr.name = "WovenArmThrow"
    root.add_child(thr)
    var pil := FabricChart.panel(Vector3(0.40, 0.13, 0.40), 3.4,
        M.surface("fabric", {"color": Color(0.48, 0.36, 0.28), "seed": seed + 6, "thread": 26}),
        Vector3(-w * 0.5 + 0.42, seat_h + 0.10, -0.02), 10)
    pil.rotation.z = 0.28
    pil.rotation.x = -0.18
    root.add_child(pil)
    return root


static func armchair(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 0.94
    var d := 0.90
    var seed := int(opts.get("seed", 421))
    var hide := M.surface("leather", {"color": LEATHER_BROWN, "seed": seed + 1,
        "uv": Vector3(2, 2, 2)})
    var hide_dark := M.surface("leather", {"color": Color(0.20, 0.12, 0.09), "seed": seed + 2})
    root.add_child(G.rounded_box(Vector3(w, 0.22, d - 0.12), 7.0, hide_dark, Vector3(0, 0.22, 0.02), 12))
    root.add_child(G.rounded_box(Vector3(w - 0.24, 0.16, d - 0.26), 4.4, hide, Vector3(0, 0.40, 0.05), 12))
    # 高靠背：皮面 + 中间两道横向拉扣缝
    root.add_child(G.rounded_box(Vector3(w, 0.60, 0.18), 6.5, hide,
        Vector3(0, 0.58, -d * 0.5 + 0.12), 12))
    for i in 2:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.28, 0.012, 0.02)), hide_dark,
            Vector3(0, 0.46 + float(i) * 0.24, -d * 0.5 + 0.215)))
    # 卷扶手：一段半圆扫掠（这就是"英式扶手椅"的那个卷）
    for sx in [-1.0, 1.0]:
        root.add_child(G.rounded_box(Vector3(0.15, 0.52, d - 0.10), 6.0, hide_dark,
            Vector3(sx * (w * 0.5 - 0.075), 0.32, 0.02), 10))
        var arc := PackedVector3Array()
        for k in 9:
            var a := PI * (float(k) / 8.0)
            arc.append(Vector3(sx * (w * 0.5 - 0.075) + cos(a) * 0.07 * sx,
                0.58 + sin(a) * 0.07, d * 0.5 - 0.08))
        root.add_child(G.sweep(arc, 0.052, hide, Vector3.ZERO, false, 8))
    _legs(root, w, d, 0.12, 0.032, M.surface("veneer", {"tone": WOOD_DARK, "seed": seed + 3}),
        0.10, 0.05)
    return root


static func chair_wood(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 0.46
    var d := 0.50
    var sh := 0.46
    var seed := int(opts.get("seed", 431))
    var wood := M.surface("wood", {"tone": WOOD_MID, "seed": seed + 1, "planks": 1,
        "uv": Vector3(2, 2, 2), "size": 128})
    # 座板 + 坐垫（布面，四角略鼓）
    root.add_child(G.rounded_box(Vector3(w, 0.045, d), 8.0, wood, Vector3(0, sh, 0), 8))
    root.add_child(G.rounded_box(Vector3(w - 0.05, 0.05, d - 0.05), 3.8,
        M.surface("fabric", {"color": Color(0.36, 0.30, 0.26), "seed": seed + 2, "thread": 26,
            "size": 128}), Vector3(0, sh + 0.04, 0), 10))
    # 四条腿：前腿短、后腿向上延成靠背柱
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            var back: bool = float(sz) < 0.0
            var h: float = (0.94 - sh) if back else sh
            var y: float = (sh + h * 0.5) if back else (h * 0.5)
            var leg: MeshInstance3D = G.node(G.mesh_taper(0.014, 0.019, h, 8), wood,
                Vector3(sx * (w * 0.5 - 0.045), y, sz * (d * 0.5 - 0.045)))
            leg.rotation.x = sz * 0.035
            leg.rotation.z = -sx * 0.035
            root.add_child(leg)
    # 靠背：5 根竖条 + 顶横档
    var top_y := sh + 0.42
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.055, 0.024)), wood,
        Vector3(0, top_y, -d * 0.5 + 0.045)))
    for i in 5:
        var x := -(w - 0.12) * 0.5 + float(i) / 4.0 * (w - 0.12)
        root.add_child(G.node(G.mesh_box(Vector3(0.026, 0.36, 0.014)), wood,
            Vector3(x, sh + 0.22, -d * 0.5 + 0.045)))
    # 座下方的横撑（四边各一根，椅子不晃的就是它）
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.022, 0.022, d - 0.10)), wood,
            Vector3(sx * (w * 0.5 - 0.05), sh - 0.12, 0)))
    for sz in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.022, 0.022)), wood,
            Vector3(0, sh - 0.12, sz * (d * 0.5 - 0.05))))
    return root


# ============================================================
#  桌 / 几
# ============================================================

static func table_coffee(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 1.24
    var d := 0.72
    var h := 0.44
    var seed := int(opts.get("seed", 441))
    var wood := M.surface("wood", {"tone": WOOD_MID, "seed": seed + 1, "planks": 2,
        "uv": Vector3(2, 1, 2)})
    # 面板：主盒 + 一圈比面板矮 2mm 的"边"，侧看得到一个倒角
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.040, d)), wood, Vector3(0, h, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.012, 0.026, d - 0.012)), wood,
        Vector3(0, h - 0.028, 0)))
    # 一个抽屉：面板 + 内凹缝 + 铜把手
    root.add_child(G.door_panel(w * 0.46, 0.12, 0.02, wood,
        M.surface("metal", {"color": Color(0.58, 0.46, 0.24), "seed": seed + 2}),
        Vector3(-w * 0.24, h - 0.10, d * 0.5 - 0.005)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.05, 0.02)), wood,
        Vector3(w * 0.24, h - 0.10, d * 0.5 - 0.012)))
    # 下层搁板（放杂志的那层）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.20, 0.016, d - 0.16)), wood,
        Vector3(0, 0.12, 0)))
    _legs(root, w, d, h - 0.02, 0.035, wood, 0.08, 0.03)
    # 桌上的东西：两本书 + 一个杯垫上的水杯
    var b1 := Clutter.book_standalone({"seed": seed + 11, "t": 0.030, "ln": 0.22, "dp": 0.15,
        "flat": true})
    b1.position = Vector3(-0.22, h + 0.022, 0.06)
    b1.rotation.y = 0.3
    root.add_child(b1)
    var b2 := Clutter.book_standalone({"seed": seed + 12, "t": 0.026, "ln": 0.20, "dp": 0.14,
        "flat": true})
    b2.position = Vector3(-0.20, h + 0.050, 0.03)
    b2.rotation.y = 0.1
    root.add_child(b2)
    return root


static func table_dining(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 1.74
    var d := 1.00
    var h := 0.75
    var seed := int(opts.get("seed", 451))
    var wood := M.surface("wood", {"tone": WOOD_MID, "seed": seed + 1, "planks": 3,
        "uv": Vector3(3, 1, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.042, d)), wood, Vector3(0, h, 0)))
    # 牙板（apron）：面板下面那一圈，是真木桌的受力件，也是"像不像"的关键
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.13, d - 0.16)), wood,
            Vector3(sx * (w * 0.5 - 0.075), h - 0.09, 0)))
    for sz in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.30, 0.13, 0.05)), wood,
            Vector3(0, h - 0.09, sz * (d * 0.5 - 0.075))))
    _legs(root, w, d, h - 0.02, 0.048, wood, 0.11, 0.028)
    # 横撑：短边两根 + 长边各一根
    for sz in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.32, 0.045, 0.045)), wood,
            Vector3(0, 0.22, sz * (d * 0.5 - 0.11))))
    root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.045, d - 0.30)), wood, Vector3(0, 0.22, 0)))
    # 桌上的桌旗（一块搭下来的布）与两个杯子
    var runner := M.surface("fabric", {"color": Color(0.52, 0.48, 0.40), "seed": seed + 3,
        "thread": 28, "size": 128})
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.30, 0.006, 0.34)), runner,
        Vector3(0, h + 0.024, 0)))
    for i in 2:
        var cup := Clutter.mug_ceramic({"seed": seed + 13 + i})
        cup.position = Vector3(-0.30 + float(i) * 0.62, h + 0.021, 0.14)
        root.add_child(cup)
    return root


# ============================================================
#  床 / 卧房
# ============================================================

static func bed_double(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 2.00
    var d := 2.10
    var frame_h := 0.30
    var seed := int(opts.get("seed", 461))
    var wood := M.surface("wood", {"tone": WOOD_DARK, "seed": seed + 1, "planks": 2,
        "uv": Vector3(2, 2, 2)})
    var linen := M.surface("fabric", {"color": Color(0.78, 0.76, 0.72), "seed": seed + 2,
        "thread": 34, "uv": Vector3(3, 3, 3), "wear": 0.16})
    # 床框 + 两条侧板
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.14, d)), wood, Vector3(0, frame_h - 0.05, 0)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.07, 0.20, d)), wood,
            Vector3(sx * (w * 0.5 - 0.035), frame_h - 0.02, 0)))
    # 床头板：主面板 + 两块内凹芯 + 顶线脚 + 两根柱子
    var hb_z := -d * 0.5 + 0.04
    root.add_child(G.node(G.mesh_box(Vector3(w, 1.05, 0.06)), wood,
        Vector3(0, 0.56, hb_z)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(w * 0.36, 0.60, 0.018)), wood,
            Vector3(sx * w * 0.21, 0.66, hb_z + 0.038)))
        root.add_child(G.node(G.mesh_taper(0.045, 0.055, 1.18, 10), wood,
            Vector3(sx * (w * 0.5 - 0.05), 0.59, hb_z)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.04, 0.055, 0.09)), wood,
        Vector3(0, 1.12, hb_z + 0.01)))
    # 床尾板矮一截
    var fb_z := d * 0.5 - 0.04
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.46, 0.05)), wood, Vector3(0, 0.42, fb_z)))
    # 床垫 + 被褥：被子是一条鼓起的超椭球，翻边是另一块略小的
    root.add_child(FabricChart.panel(Vector3(w - 0.10, 0.26, d - 0.14), 9.0, linen,
        Vector3(0, frame_h + 0.13, 0), 14))
    var quilt := FabricChart.panel(Vector3(w - 0.06, 0.14, d * 0.62), 5.0,
        M.surface("fabric", {"color": Color(0.30, 0.34, 0.40), "seed": seed + 3, "thread": 30,
            "uv": Vector3(3, 3, 3)}), Vector3(0, frame_h + 0.30, d * 0.13), 12)
    quilt.name = "BedCoverlet"
    root.add_child(quilt)
    root.add_child(FabricChart.panel(Vector3(w - 0.10, 0.07, 0.34), 3.6, linen,
        Vector3(0, frame_h + 0.36, -d * 0.20), 10))
    # 两个枕头：压扁的圆角块，各歪一点
    for sx in [-1.0, 1.0]:
        var p := FabricChart.panel(Vector3(0.62, 0.14, 0.36), 3.2,
            M.surface("fabric", {"color": Color(0.86, 0.85, 0.82), "seed": seed + 4,
                "thread": 36, "size": 128}),
            Vector3(sx * 0.42, frame_h + 0.32, -d * 0.5 + 0.32), 10)
        p.rotation.y = sx * 0.07
        p.rotation.x = -0.06
        root.add_child(p)
    # 床尾搭的毯子
    var runner := G.node(BedThrow.mesh(quilt.mesh),
        M.surface("fabric", {"color": Color(0.44, 0.30, 0.24), "seed": seed + 5, "thread": 22,
            "size": 128}), quilt.position)
    runner.name = "WovenBedThrow"
    root.add_child(runner)
    _legs(root, w - 0.10, d - 0.20, 0.16, 0.040, wood, 0.06, 0.02)
    return root


static func nightstand(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 0.48
    var d := 0.44
    var h := 0.58
    var seed := int(opts.get("seed", 471))
    var wood := M.surface("wood", {"tone": WOOD_DARK, "seed": seed + 1, "planks": 1,
        "uv": Vector3(2, 2, 2), "size": 128})
    root.add_child(G.node(G.mesh_box(Vector3(w, h, d)), wood, Vector3(0, h * 0.5 + 0.06, 0)))
    # 顶板：比柜体大 8mm，四周探出一圈
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.016, 0.026, d + 0.016)), wood,
        Vector3(0, h + 0.075, 0)))
    # 一个抽屉（面板内凹缝 + 铜拉手）
    root.add_child(G.door_panel(w - 0.07, h * 0.52, 0.018, wood,
        M.surface("metal", {"color": Color(0.58, 0.46, 0.24), "seed": seed + 2}),
        Vector3(0, h * 0.52, d * 0.5 + 0.002)))
    # 背板贴墙（不留缝，白模期这里能看见穿帮）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.04, h - 0.06, 0.012)),
        M.surface("veneer", {"tone": Color(0.20, 0.15, 0.11), "seed": seed + 3}),
        Vector3(0, h * 0.5 + 0.06, -d * 0.5 + 0.010)))
    _legs(root, w, d, 0.08, 0.024, wood, 0.05, 0.05)
    # 台面上的东西：一盏台灯的位置（实验室里真摆，关卡里由 builder 决定）
    return root


# ============================================================
#  柜 / 架
# ============================================================

static func bookshelf(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 0.94
    var d := 0.34
    var h := 1.86
    var seed := int(opts.get("seed", 481))
    var wood := M.surface("wood", {"tone": WOOD_DARK, "seed": seed + 1, "planks": 2,
        "uv": Vector3(2, 2, 2)})
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.030, h, d)), wood,
            Vector3(sx * (w * 0.5 - 0.015), h * 0.5, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.012)),
        M.surface("veneer", {"tone": Color(0.18, 0.13, 0.10), "seed": seed + 2}),
        Vector3(0, h * 0.5, -d * 0.5 + 0.008)))
    # 顶板探出一点 + 底脚内缩
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.04, 0.032, d + 0.02)), wood,
        Vector3(0, h - 0.014, 0.008)))
    var shelf_y := [0.06, 0.46, 0.86, 1.26, 1.64]
    for y in shelf_y:
        root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.022, d - 0.02)), wood,
            Vector3(0, y, 0)))
    # 每层一排书：高度/颜色/歪斜都由 hash 决定，同一种子永远同一排
    var spines := Clutter.SPINE_COLORS
    var n_books := 0
    for si in range(shelf_y.size() - 1):
        var y0 := float(shelf_y[si])
        var gap := float(shelf_y[si + 1]) - y0 - 0.03
        var x := -w * 0.5 + 0.05
        var i := si * 7
        while x < w * 0.5 - 0.07:
            var hh := 0.20 + float(absi(hash(seed + i * 13)) % 9) / 100.0
            if hh > gap - 0.02:
                hh = gap - 0.04
            var bw := 0.022 + float(absi(hash(seed + i * 29)) % 3) / 100.0
            if float(absi(hash(seed + i * 37)) % 13) == 0.0:
                x += 0.02
                i += 1
                continue                 # 偶尔空一格，书才会显得被人抽过
            var bk := Clutter.book_standalone({"seed": seed + i, "ln": hh, "t": bw,
                "dp": d - 0.10, "cover": spines[absi(hash(seed + i * 5)) % spines.size()]})
            bk.position = Vector3(x + bw * 0.5, y0 + 0.011 + hh * 0.5, 0.02)
            var crooked := absi(hash(seed + i * 71)) % 11
            if crooked == 3:
                bk.rotation.z = 0.16
                bk.position.y -= 0.008
            root.add_child(bk)
            x += bw + 0.0028
            n_books += 1
            i += 1
    books_count = n_books
    # 最上层横着摞两本（书架永远是"竖排 + 一坨横的"）
    for k in 2:
        var flat := Clutter.book_standalone({"seed": seed + 900 + k, "t": 0.032, "ln": 0.24,
            "dp": 0.17, "flat": true})
        flat.position = Vector3(w * 0.5 - 0.20, float(shelf_y[4]) + 0.028 + k * 0.034, 0.02)
        flat.rotation.y = 0.2 - k * 0.3
        root.add_child(flat)
    return root


static func wardrobe(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 1.90
    var d := 0.58
    var h := 2.10
    var seed := int(opts.get("seed", 491))
    var wood := M.surface("wood", {"tone": WOOD_DARK, "seed": seed + 1, "planks": 3,
        "uv": Vector3(3, 3, 2)})
    var inner := M.surface("veneer", {"tone": Color(0.20, 0.15, 0.11), "seed": seed + 2})
    # 柜体（左右侧板 + 顶底 + 背板），留出 6mm 的门缝
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.032, h, d)), wood,
            Vector3(sx * (w * 0.5 - 0.016), h * 0.5, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.028, d - 0.02)), wood,
        Vector3(0, h - 0.030, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.06, 0.032, d - 0.02)), wood,
        Vector3(0, 0.10, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.05, h - 0.12, 0.014)), inner,
        Vector3(0, h * 0.5, -d * 0.5 + 0.012)))
    # 底座（内缩 3cm，柜子才不是"贴在地板上的盒子"）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.09, d - 0.08)), inner,
        Vector3(0, 0.045, 0)))
    # 两扇门 + 中缝 + 内凹芯 + 铜把手
    var dw := (w - 0.075) * 0.5
    for sx in [-1.0, 1.0]:
        var door := G.door_panel(dw, h - 0.16, 0.022, wood,
            M.surface("metal", {"color": Color(0.56, 0.44, 0.22), "seed": seed + 3}),
            Vector3(sx * (dw * 0.5 + 0.02), 0.10 + (h - 0.16) * 0.5, d * 0.5 - 0.010))
        root.add_child(door)
    # 顶部线脚：三层递减的盒条
    for i in 3:
        root.add_child(G.node(G.mesh_box(Vector3(w + 0.03 - i * 0.016, 0.026, d + 0.02 - i * 0.01)),
            wood, Vector3(0, h + 0.012 + i * 0.024, 0)))
    # 门半开一条缝时能看见里面的挂衣杆
    var rod := G.node(G.mesh_cyl(0.017, w - 0.14, 10),
        M.surface("metal", {"color": Color(0.55, 0.55, 0.58), "seed": seed + 4}),
        Vector3(0, h - 0.42, -0.04), Vector3(0, 0, PI * 0.5))
    root.add_child(rod)
    return root


static func desk_wood(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 1.40
    var d := 0.68
    var h := 0.75
    var seed := int(opts.get("seed", 501))
    var wood := M.surface("wood", {"tone": WOOD_MID, "seed": seed + 1, "planks": 2,
        "uv": Vector3(3, 1, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.038, d)), wood, Vector3(0, h, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.02, 0.02, d - 0.02)), wood,
        Vector3(0, h - 0.026, 0)))
    # 右侧三个抽屉的柜体
    var cab_w := 0.42
    root.add_child(G.node(G.mesh_box(Vector3(cab_w, h - 0.09, d - 0.08)), wood,
        Vector3(w * 0.5 - cab_w * 0.5 - 0.04, (h - 0.09) * 0.5 + 0.03, -0.01)))
    var brass := M.surface("metal", {"color": Color(0.56, 0.44, 0.22), "seed": seed + 2})
    for i in 3:
        root.add_child(G.door_panel(cab_w - 0.05, 0.19, 0.016, wood, brass,
            Vector3(w * 0.5 - cab_w * 0.5 - 0.04, 0.16 + float(i) * 0.215, (d - 0.08) * 0.5 - 0.02)))
    # 左侧一条腿 + 侧挡裙板（膝部空间是空的，人才坐得进去）
    root.add_child(G.node(G.mesh_box(Vector3(0.032, h - 0.06, d - 0.08)), wood,
        Vector3(-w * 0.5 + 0.05, (h - 0.06) * 0.5 + 0.03, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w * 0.42, 0.22, 0.022)), wood,
        Vector3(-w * 0.22, h - 0.18, -d * 0.5 + 0.06)))
    # 桌面上一台摊开的笔记本 + 笔（读得出"有人在这儿坐过"）
    var laptop := G.node(G.mesh_box(Vector3(0.34, 0.012, 0.24)),
        M.surface("metal", {"color": Color(0.42, 0.43, 0.45), "seed": seed + 3}),
        Vector3(-0.12, h + 0.026, -0.02))
    laptop.name = "DeskNotebook"
    laptop.rotation.y = 0.12
    root.add_child(laptop)
    var lid := G.node(G.mesh_box(Vector3(0.34, 0.22, 0.010)),
        M.surface("metal", {"color": Color(0.42, 0.43, 0.45), "seed": seed + 4}),
        Vector3.ZERO)
    lid.name = "NotebookLid"
    DeskLaptop.install(laptop,lid)
    return root


static func dresser_4draw(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 1.12
    var d := 0.44
    var h := 0.86
    var seed := int(opts.get("seed", 511))
    var wood := M.surface("wood", {"tone": WOOD_DARK, "seed": seed + 1, "planks": 2,
        "uv": Vector3(2, 2, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(w, h, d)), wood, Vector3(0, h * 0.5 + 0.05, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.022, 0.028, d + 0.022)), wood,
        Vector3(0, h + 0.065, 0)))
    var brass := M.surface("metal", {"color": Color(0.56, 0.44, 0.22), "seed": seed + 2})
    for i in 4:
        var dh := h * 0.22
        root.add_child(G.door_panel(w - 0.06, dh, 0.018, wood, brass,
            Vector3(0, 0.12 + float(i) * (h * 0.235), d * 0.5 + 0.003)))
    _legs(root, w, d, 0.07, 0.026, wood, 0.06, 0.045)
    # 柜顶：一面小镜的位置留给 builder，这里只放一个首饰盒
    var box := G.rounded_box(Vector3(0.20, 0.08, 0.14), 5.5,
        M.surface("veneer", {"tone": Color(0.34, 0.20, 0.16), "seed": seed + 3}),
        Vector3(-w * 0.28, h + 0.12, 0), 8)
    root.add_child(box)
    return root


# ============================================================
#  厨房 / 客厅大件
# ============================================================

static func kitchen_island(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 2.20
    var d := 0.92
    var h := 0.90
    var seed := int(opts.get("seed", 521))
    var cabinet := M.surface("solid", {"color": Color(0.72, 0.73, 0.74), "rough": 0.45})
    var stone := M.surface("marble", {"color": Color(0.80, 0.79, 0.77),
        "vein": Color(0.42, 0.44, 0.46), "seed": seed + 1, "uv": Vector3(2, 2, 1)})
    # 柜体（比台面缩 4cm，台面才有个沿）+ 底下内缩的踢脚
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.08, h - 0.12, d - 0.08)), cabinet,
        Vector3(0, (h - 0.12) * 0.5 + 0.10, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.20, 0.10, d - 0.20)),
        M.surface("solid", {"color": Color(0.20, 0.20, 0.21), "rough": 0.8}),
        Vector3(0, 0.05, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.045, d)), stone, Vector3(0, h - 0.022, 0)))
    # 台面的前缘倒角：一条比面板矮 1cm 的浅边
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.006, 0.012, d - 0.006)), stone,
        Vector3(0, h - 0.052, 0)))
    # 两格开放储物（里面看得见叠的盘子）
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.52, 0.30, 0.02)),
            M.surface("solid", {"color": Color(0.24, 0.24, 0.25), "rough": 0.85}),
            Vector3(sx * 0.55, 0.42, -d * 0.5 + 0.05)))
        for k in 3:
            var pl := G.node(G.mesh_cyl(0.11, 0.012, 14),
                M.surface("ceramic", {"color": Color(0.86, 0.87, 0.88), "seed": seed + 3}),
                Vector3(sx * 0.55, 0.30 + k * 0.014, -d * 0.5 + 0.05))
            root.add_child(pl)
    # 侧面一根毛巾杆（sweep + 两个座）
    var rod_mat := M.surface("metal", {"color": Color(0.6, 0.6, 0.62), "seed": seed + 4})
    root.add_child(G.node(G.mesh_cyl(0.011, 0.9, 10), rod_mat, Vector3(0, 0.62, d * 0.5 + 0.03),
        Vector3(0, 0, PI * 0.5)))
    for sx in [-0.42, 0.42]:
        root.add_child(G.node(G.mesh_box(Vector3(0.024, 0.024, 0.05)), rod_mat,
            Vector3(sx, 0.62, d * 0.5 + 0.01)))
    # 挂在杆上的一条毛巾
    root.add_child(G.node(G.curtain_mesh(0.42, 0.55, 4, 0.03, 8),
        M.surface("fabric", {"color": Color(0.55, 0.60, 0.58), "seed": seed + 5, "thread": 24,
            "size": 128}), Vector3(-0.12, 0.34, d * 0.5 + 0.035)))
    # 台面上的两个罐子
    var jar := Clutter.vase_ceramic({"seed": seed + 21, "h": 0.22})
    jar.position = Vector3(0.72, h, 0.0)
    root.add_child(jar)
    return root


static func fridge_tall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 0.78
    var d := 0.74
    var h := 1.86
    var seed := int(opts.get("seed", 531))
    var steel := M.surface("metal", {"color": Color(0.72, 0.73, 0.75), "seed": seed + 1,
        "uv": Vector3(2, 3, 2)})
    root.add_child(G.rounded_box(Vector3(w, h, d), 9.0, steel, Vector3(0, h * 0.5 + 0.02, 0), 8))
    # 冷冻/冷藏的分缝 + 两道门的把手（竖杆 + 两个座）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.02, 0.010, 0.006)),
        M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.9}),
        Vector3(0, h * 0.62, d * 0.5 + 0.004)))
    var bar := M.surface("metal", {"color": Color(0.55, 0.56, 0.58), "seed": seed + 2})
    for yy in [h * 0.78, h * 0.44]:
        root.add_child(G.node(G.mesh_cyl(0.014, 0.34, 10), bar,
            Vector3(w * 0.5 - 0.08, yy, d * 0.5 + 0.045)))
        for dy in [-0.15, 0.15]:
            root.add_child(G.node(G.mesh_box(Vector3(0.03, 0.03, 0.05)), bar,
                Vector3(w * 0.5 - 0.08, yy + dy, d * 0.5 + 0.018)))
    # 顶部散热栅 + 底部踢脚 + 一个门上的小磁贴（生活痕迹）
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.08, 0.028, d - 0.10)),
        M.surface("solid", {"color": Color(0.20, 0.20, 0.21), "rough": 0.8}),
        Vector3(0, h + 0.015, -0.03)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.04, 0.05, d - 0.06)),
        M.surface("solid", {"color": Color(0.16, 0.16, 0.17), "rough": 0.85}),
        Vector3(0, 0.03, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.09, 0.11, 0.004)),
        M.surface("paper", {"color": Color(0.90, 0.86, 0.62), "seed": seed + 3, "size": 64}),
        Vector3(-w * 0.16, h * 0.75, d * 0.5 + 0.006)))
    # 状态灯：待机时一颗绿点
    root.add_child(G.node(G.mesh_sphere(0.005, 6),
        M.surface("emissive", {"color": Color(0.20, 0.85, 0.35), "energy": 2.4}),
        Vector3(-w * 0.5 + 0.05, h * 0.70, d * 0.5 + 0.006)))
    return root


static func tv_console(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := 2.40
    var d := 0.46
    var h := 0.46
    var seed := int(opts.get("seed", 541))
    var wood := M.surface("wood", {"tone": WOOD_DARK, "seed": seed + 1, "planks": 3,
        "uv": Vector3(3, 1, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.028, d)), wood, Vector3(0, h, 0)))
    # Real open cabinet bays. An opaque, full-depth box used to hide both
    # receivers and most of the two rear panels. The base sits on the legs.
    var carcass_w := w - 0.06
    var carcass_d := d - 0.04
    var shelf_top := 0.10
    var cap_bottom := h - 0.014
    var side_t := 0.028
    var span := cap_bottom - shelf_top
    root.add_child(G.node(G.mesh_box(Vector3(carcass_w, 0.04, carcass_d)), wood,
        Vector3(0, shelf_top - 0.02, 0)))
    var sides := G.mesh_box(Vector3(side_t, span, carcass_d))
    for sign_x: float in [-1.0, 1.0]:
        root.add_child(G.node(sides, wood,
            Vector3(sign_x * (carcass_w - side_t) * 0.5, shelf_top + span * 0.5, 0)))
    # Close the centre only. Its front meets the back face of the drawer.
    root.add_child(G.node(G.mesh_box(Vector3(0.62, span, carcass_d + 0.008)), wood,
        Vector3(0, shelf_top + span * 0.5, 0.004)))
    var rear_mat := M.surface("solid", {"color": Color(0.10, 0.10, 0.11), "rough": 0.85})
    var bay_w := (carcass_w - 0.62) * 0.5 - side_t
    var rear_mesh := G.mesh_box(Vector3(bay_w, span, 0.014))
    var receiver_mesh := G.mesh_box(Vector3(0.48, 0.08, 0.30))
    var receiver_mat := M.surface("solid", {"color": Color(0.14, 0.14, 0.16), "rough": 0.6})
    for sx: float in [-1.0, 1.0]:
        root.add_child(G.node(rear_mesh, rear_mat,
            Vector3(sx * (0.31 + bay_w * 0.5), shelf_top + span * 0.5, -carcass_d * 0.5 + 0.007)))
        root.add_child(G.node(receiver_mesh, receiver_mat,
            Vector3(sx * 0.78, shelf_top + 0.04, 0)))
    root.add_child(G.door_panel(0.52, 0.22, 0.016, wood,
        M.surface("metal", {"color": Color(0.56, 0.44, 0.22), "seed": seed + 2}),
        Vector3(0, h * 0.52, d * 0.5 - 0.004)))
    _legs(root, w, d, 0.08, 0.026, wood, 0.10, 0.05)
    # 后面一堆线：三束从设备到墙（这是客厅最容易被忽略的细节）
    var wire := M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.7})
    for i in 3:
        root.add_child(G.sweep(PackedVector3Array([
            Vector3(-0.6 + float(i) * 0.6, 0.24, -d * 0.5 + 0.02),
            Vector3(-0.55 + float(i) * 0.62, 0.06, -d * 0.5 - 0.06),
            Vector3(-0.5 + float(i) * 0.66, 0.02, -d * 0.5 - 0.14)]),
            0.005, wire, Vector3.ZERO, false, 4))
    return root


static func rug_oriental(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 3.40))
    var d := float(opts.get("d", 2.60))
    var seed := int(opts.get("seed", 551))
    var mat := M.surface("rug", {"color": Color(0.34, 0.17, 0.15),
        "accent": Color(0.68, 0.54, 0.30), "seed": seed})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.016, d)), mat, Vector3(0, 0.008, 0)))
    # 两端流苏：一根根短线头，地毯是不是"一块布"就看这个
    # 流苏：一整条带子（不是 w/3cm 根小盒）。226 个盒子量到 5448 三角面，
    # 而地毯在别墅里一铺就是两三张 —— 换成两条布带，观感靠布贴图本身的绒线纹。
    var fringe := M.surface("fabric", {"color": Color(0.78, 0.74, 0.64), "seed": seed + 1,
        "thread": 40, "size": 128})
    for sz in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(w, 0.010, 0.040)), fringe,
            Vector3(0, 0.005, sz * (d * 0.5 + 0.020))))
    return root


## 给实验场/回归读：这次生成放了多少本书（书架最容易写成"空架子"）
static var books_count := 0
