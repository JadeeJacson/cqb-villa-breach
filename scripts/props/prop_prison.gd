extends RefCounted
## 监狱成品：牢房双层床、不锈钢盥洗一体件、铁门栅栏、值班台、审讯桌椅、铁皮储物柜、
## 控制柜、探照灯杆、监控云台、地面格栅、隔离墩、餐盘、证物架、灭火器。
##
## 这个场景的"精细"重点是**金属与混凝土**：
## - 钢件一律给 `metal` 拉丝贴图 + 高 specular，边角再压一条深色倒角，才不像一块灰盒；
## - 混凝土用带麻面与孔洞的贴图（不是纯色），牢房墙根还要一条返潮的深色带；
## - 栅栏、锁孔、通风槽这类"密集重复的小件"全部实例化（见 props_geo.multi）。
##
## 一条边界：`cell_door_barred` 是**视觉铁门**，不做可开合。
## 游戏里能开合的门由 door.gd 那套系统管（踹/推/锁/破），素材层去实现第二套门等于把玩法拆成两半。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_beacon_fx.gd")

const STEEL := Color(0.40, 0.42, 0.45)
const STEEL_DARK := Color(0.22, 0.23, 0.25)
const CONCRETE := Color(0.50, 0.49, 0.47)
const PAINT_GREEN := Color(0.20, 0.28, 0.24)


## 钢架：主梁 + 一条深色倒角（没有这条倒角，钢件在暗灯下就是一块灰板）
static func _steel_box(parent: Node3D, size: Vector3, pos: Vector3, seed: int) -> void:
    parent.add_child(G.node(G.mesh_box(size), M.surface("metal", {"color": STEEL, "seed": seed}), pos))
    var b := size * 0.985
    b.y = size.y * 0.42
    parent.add_child(G.node(G.mesh_box(b),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1}),
        pos + Vector3(0, size.y * 0.24, 0)))


static func cell_bunk(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.98))
    var l := float(opts.get("l", 2.00))
    var seed := int(opts.get("seed", 1301))
    var mattress := M.surface("fabric", {"color": Color(0.44, 0.46, 0.44), "seed": seed + 1,
        "thread": 30, "uv": Vector3(3, 3, 1)})
    # 四根立柱 + 上下两条床框
    var posts: Array = []
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            posts.append(Transform3D(Basis.IDENTITY,
                Vector3(sx * (w * 0.5 - 0.03), 0.90, sz * (l * 0.5 - 0.03))))
    root.add_child(G.multi(G.mesh_box(Vector3(0.055, 1.80, 0.055)),
        M.surface("metal", {"color": STEEL, "seed": seed}), posts))
    for lvl in 2:
        var y := 0.42 if lvl == 0 else 1.24
        root.add_child(G.node(G.mesh_box(Vector3(w, 0.05, l)),
            M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2}), Vector3(0, y, 0)))
        # 床垫：薄薄一层，监狱的床垫不会鼓
        root.add_child(G.rounded_box(Vector3(w - 0.10, 0.11, l - 0.12), 7.0, mattress,
            Vector3(0, y + 0.08, 0), 8))
        # 枕头 + 一条叠好的毯子
        root.add_child(G.rounded_box(Vector3(0.52, 0.07, 0.30), 3.4,
            M.surface("fabric", {"color": Color(0.78, 0.78, 0.74), "seed": seed + 3,
                "thread": 34, "size": 128}), Vector3(0, y + 0.17, -l * 0.5 + 0.24), 8))
        root.add_child(G.rounded_box(Vector3(w - 0.22, 0.06, 0.60), 4.2,
            M.surface("fabric", {"color": Color(0.30, 0.36, 0.32), "seed": seed + 4,
                "thread": 26, "size": 128}), Vector3(0, y + 0.16, l * 0.16), 8))
    # 侧梯：两根竖管 + 四级踏棍（实例化）
    var ladder := Node3D.new()
    ladder.position = Vector3(w * 0.5 - 0.02, 0, l * 0.5 - 0.28)
    root.add_child(ladder)
    for dz in [0.0, 0.20]:
        ladder.add_child(G.node(G.mesh_cyl(0.016, 1.30, 8),
            M.surface("metal", {"color": STEEL, "seed": seed + 5}), Vector3(0, 0.65, dz)))
    var rungs: Array = []
    for i in 4:
        rungs.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.30 + float(i) * 0.28, 0.10)))
    ladder.add_child(G.multi(G.mesh_cyl(0.013, 0.20, 6),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 6}), rungs))
    return root


## 不锈钢盥洗一体件：洗手池 + 马桶连体（监狱卫生间的标志物）
static func cell_sink_toilet(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1321))
    var steel := M.surface("metal", {"color": Color(0.60, 0.61, 0.64), "seed": seed + 1,
        "uv": Vector3(2, 2, 2)})
    # 靠墙一整块钢板 + 两个盆体
    root.add_child(G.node(G.mesh_box(Vector3(0.92, 0.86, 0.10)), steel, Vector3(0, 0.43, -0.20)))
    var basin := PackedVector2Array()
    basin.append(Vector2(0.0, 0.0))
    basin.append(Vector2(0.14, 0.0))
    basin.append(Vector2(0.17, 0.06))
    basin.append(Vector2(0.18, 0.16))
    basin.append(Vector2(0.15, 0.15))
    basin.append(Vector2(0.12, 0.05))
    basin.append(Vector2(0.0, 0.045))
    root.add_child(G.lathe(basin, 14, steel, Vector3(-0.24, 0.66, -0.02)))
    var bowl := PackedVector2Array()
    bowl.append(Vector2(0.0, 0.0))
    bowl.append(Vector2(0.15, 0.0))
    bowl.append(Vector2(0.19, 0.10))
    bowl.append(Vector2(0.20, 0.30))
    bowl.append(Vector2(0.17, 0.30))
    bowl.append(Vector2(0.13, 0.10))
    bowl.append(Vector2(0.0, 0.06))
    root.add_child(G.lathe(bowl, 14, steel, Vector3(0.22, 0.06, 0.02)))
    root.add_child(G.node(G.mesh_torus(0.185, 0.016, 14),
        M.surface("solid", {"color": Color(0.72, 0.72, 0.70), "rough": 0.5}),
        Vector3(0.22, 0.37, 0.02)))
    # 冲水踏板 + 水龙头
    root.add_child(G.node(G.mesh_box(Vector3(0.10, 0.024, 0.06)), steel, Vector3(0.22, 0.52, -0.12)))
    root.add_child(G.node(G.mesh_cyl(0.014, 0.10, 8), steel, Vector3(-0.24, 0.79, -0.13)))
    var sp := G.node(G.mesh_cyl(0.011, 0.09, 8), steel, Vector3(-0.24, 0.84, -0.09))
    sp.rotation.x = PI * 0.5 - 0.5
    root.add_child(sp)
    return root


## 牢门栅栏窗 / 整面栅栏：框 + 竖栅（实例化）+ 可选背板玻璃
static func barred_panel(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.20))
    var h := float(opts.get("h", 1.10))
    var bars := int(opts.get("bars", 9))
    var seed := int(opts.get("seed", 1341))
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1})
    var xs: Array = []
    for i in bars:
        xs.append(Transform3D(Basis.IDENTITY,
            Vector3(-w * 0.5 + (float(i) + 0.5) * w / float(bars), 0, 0)))
    root.add_child(G.multi(G.mesh_cyl(0.017, h, 8), steel, _vertical(xs)))
    # 上下横撑 + 两侧立柱
    for dy in [-h * 0.5 + 0.03, h * 0.5 - 0.03]:
        root.add_child(G.node(G.mesh_box(Vector3(w, 0.05, 0.05)), steel, Vector3(0, dy, 0)))
    for dx in [-w * 0.5 + 0.03, w * 0.5 - 0.03]:
        root.add_child(G.node(G.mesh_box(Vector3(0.06, h, 0.06)), steel, Vector3(dx, 0, 0)))
    return root


## 把"立着的圆柱"实例列表转成竖直朝向（mesh_cyl 默认沿 Y，所以这里只需保留位置）
static func _vertical(xs: Array) -> Array:
    return xs


## 铁皮储物柜：一排柜门（实例化）+ 每三门通风槽 + 把手
static func wall_locker(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var n := int(opts.get("count", 5))
    var cw := 0.38
    var h := float(opts.get("h", 1.78))
    var seed := int(opts.get("seed", 1361))
    var body := M.surface("metal", {"color": PAINT_GREEN, "seed": seed + 1, "uv": Vector3(2, 2, 2)})
    root.add_child(G.node(G.mesh_box(Vector3(cw * float(n), h, 0.42)), body,
        Vector3(0, h * 0.5, 0)))
    # 顶盖往前探一点 + 底下支脚内缩：柜子才不是"贴在地板上的箱"
    root.add_child(G.node(G.mesh_box(Vector3(cw * float(n) + 0.03, 0.03, 0.46)), body,
        Vector3(0, h + 0.015, 0.01)))
    var doors: Array = []
    var handles: Array = []
    var vents: Array = []
    for i in n:
        var x := -cw * float(n) * 0.5 + (float(i) + 0.5) * cw
        doors.append(Transform3D(Basis.IDENTITY, Vector3(x, h * 0.5, 0.215)))
        handles.append(Transform3D(Basis.IDENTITY, Vector3(x + cw * 0.32, h * 0.62, 0.245)))
        for v in 3:
            vents.append(Transform3D(Basis(Vector3.UP, PI * 0.5),
                Vector3(x, h * 0.86 - float(v) * 0.05, 0.218)))
    root.add_child(G.multi(G.mesh_box(Vector3(cw - 0.03, h - 0.06, 0.016)),
        M.surface("metal", {"color": Color(0.24, 0.32, 0.28), "seed": seed + 2}), doors))
    root.add_child(G.multi(G.mesh_box(Vector3(0.02, 0.11, 0.02)),
        M.surface("metal", {"color": STEEL, "seed": seed + 3}), handles))
    root.add_child(G.multi(G.mesh_box(Vector3(0.09, 0.010, 0.008)),
        M.surface("solid", {"color": Color(0.10, 0.11, 0.11), "rough": 0.8}), vents))
    return root


## 控制柜：一排仪表 + 会闪的指示灯 + 两个大开关
static func control_panel(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.20))
    var seed := int(opts.get("seed", 1381))
    var shell := M.surface("metal", {"color": Color(0.34, 0.36, 0.38), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(w, 1.60, 0.36)), shell, Vector3(0, 0.80, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.08, 0.86, 0.02)),
        M.surface("solid", {"color": Color(0.14, 0.16, 0.17), "rough": 0.7}),
        Vector3(0, 1.16, 0.19)))
    var lamps: Array = []
    var face := Color(0.90, 0.20, 0.14)
    for i in 8:
        var x := -w * 0.5 + 0.14 + float(i % 4) * 0.24
        var y := 1.36 - float(i / 4) * 0.22
        var mi := G.node(G.mesh_sphere(0.020, 8),
            M.surface("emissive", {"color": face if i % 3 == 0 else Color(0.20, 0.86, 0.34),
                "energy": 2.6}), Vector3(x, y, 0.21))
        root.add_child(mi)
        lamps.append(mi)
    # 表盘：三个圆 + 一根指针（不接时间，纯"看着像有读数"）
    for i in 3:
        root.add_child(G.node(G.mesh_cyl(0.075, 0.02, 14),
            M.surface("paper", {"color": Color(0.86, 0.84, 0.76), "seed": seed + 2, "size": 64}),
            Vector3(-w * 0.28 + float(i) * w * 0.28, 0.86, 0.20), Vector3(PI * 0.5, 0, 0)))
        root.add_child(G.node(G.mesh_box(Vector3(0.006, 0.055, 0.004)),
            M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.6}),
            Vector3(-w * 0.28 + float(i) * w * 0.28 + 0.012, 0.875, 0.213),
            Vector3(0, 0, -0.7 - float(i) * 0.5)))
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.BLINK
    fx.targets = lamps
    fx.speed = 1.4
    fx.on_energy = 3.2
    fx.off_energy = 0.25
    root.add_child(fx)
    return root


## 探照灯杆：立杆 + 平台 + 会来回扫的灯头（真挂一盏 SpotLight）
static func searchlight_pole(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 4.20))
    var seed := int(opts.get("seed", 1401))
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1})
    root.add_child(G.node(G.mesh_cyl(0.16, 0.10, 12), steel, Vector3(0, 0.05, 0)))
    root.add_child(G.node(G.mesh_cyl(0.075, h, 10), steel, Vector3(0, h * 0.5, 0)))
    # 平台：一圈栏杆 + 花格板
    root.add_child(G.node(G.mesh_cyl(0.62, 0.04, 14), steel, Vector3(0, h - 0.10, 0)))
    var rail := G.node(G.mesh_torus(0.60, 0.022, 16), steel, Vector3(0, h + 0.30, 0))
    root.add_child(rail)
    var posts: Array = []
    for i in 8:
        var a := float(i) / 8.0 * TAU
        posts.append(Transform3D(Basis.IDENTITY,
            Vector3(cos(a) * 0.60, h + 0.10, sin(a) * 0.60)))
    root.add_child(G.multi(G.mesh_cyl(0.014, 0.40, 6), steel, posts))
    # 灯头：可扫动的云台
    var head := Node3D.new()
    head.name = "Head"
    head.position = Vector3(0, h + 0.02, 0)
    root.add_child(head)
    head.add_child(G.node(G.mesh_box(Vector3(0.10, 0.26, 0.10)), steel, Vector3(0, -0.10, 0)))
    var can := G.node(G.mesh_cyl(0.16, 0.26, 14),
        M.surface("metal", {"color": Color(0.48, 0.49, 0.50), "seed": seed + 2}),
        Vector3(0, 0.06, 0), Vector3(PI * 0.5, 0, 0))
    head.add_child(can)
    var lens := G.node(G.mesh_cyl(0.145, 0.02, 14),
        M.surface("emissive", {"color": Color(1.0, 0.96, 0.84), "energy": 5.0}),
        Vector3(0, 0.06, 0.14), Vector3(PI * 0.5, 0, 0))
    head.add_child(lens)
    var spot := SpotLight3D.new()
    spot.name = "Light"
    spot.light_color = Color(1.0, 0.95, 0.82)
    spot.light_energy = 3.2
    spot.spot_range = 26.0
    spot.spot_angle = 14.0 * 0.0174532925199433
    spot.shadow_enabled = false
    spot.add_to_group("villa_lights")
    head.add_child(spot)
    spot.position = Vector3(0, 0.06, 0.16)
    spot.rotation.x = 0.42
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.SWEEP
    fx.targets = [head]
    fx.speed = 0.32
    fx.sweep_deg = 46.0
    root.add_child(fx)
    return root


## 监控云台：支架 + 机身 + 缓慢来回转的镜头 + 一颗常亮红点
static func cctv_camera(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1421))
    var shell := M.surface("solid", {"color": Color(0.84, 0.84, 0.82), "rough": 0.5})
    root.add_child(G.node(G.mesh_box(Vector3(0.10, 0.03, 0.10)),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1}), Vector3(0, 0, 0)))
    root.add_child(G.node(G.mesh_cyl(0.018, 0.16, 8),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2}), Vector3(0, -0.09, 0)))
    var head := Node3D.new()
    head.name = "Head"
    head.position = Vector3(0, -0.17, 0)
    root.add_child(head)
    head.add_child(G.rounded_box(Vector3(0.20, 0.10, 0.13), 5.0, shell, Vector3(0, 0, 0), 8))
    head.add_child(G.node(G.mesh_cyl(0.038, 0.05, 12),
        M.surface("solid", {"color": Color(0.08, 0.09, 0.10), "rough": 0.3}),
        Vector3(0, -0.02, 0.09), Vector3(PI * 0.5, 0, 0)))
    head.add_child(G.node(G.mesh_sphere(0.010, 8),
        M.surface("emissive", {"color": Color(0.95, 0.16, 0.12), "energy": 3.0}),
        Vector3(0.07, 0.04, 0.05)))
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.SWEEP
    fx.targets = [head]
    fx.speed = 0.22
    fx.sweep_deg = 34.0
    root.add_child(fx)
    return root


## 值班台：台面 + 挡板 + 两台监控小屏 + 一盏台灯位
static func guard_desk(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.80))
    var seed := int(opts.get("seed", 1441))
    var body := M.surface("solid", {"color": Color(0.30, 0.32, 0.34), "rough": 0.6})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.05, 0.72)),
        M.surface("veneer", {"tone": Color(0.34, 0.26, 0.20), "seed": seed + 1}),
        Vector3(0, 0.75, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.10, 0.68, 0.06)), body,
        Vector3(0, 0.38, -0.30)))
    for sx in [-w * 0.5 + 0.06, w * 0.5 - 0.06]:
        root.add_child(G.node(G.mesh_box(Vector3(0.06, 0.73, 0.66)), body,
            Vector3(sx, 0.365, 0)))
    # 两台小监控屏：一台灰板一台"雪花"，值班室的屏不会都是同一个画面
    var chans := ["static", "slate"]
    for i in 2:
        var mon := G.node(G.mesh_box(Vector3(0.40, 0.32, 0.05)),
            M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.6}),
            Vector3(-0.34 + float(i) * 0.68, 0.95, -0.16))
        mon.rotation.x = -0.12
        root.add_child(mon)
        var scr := G.node(G.mesh_quad(0.34, 0.26, true),
            M.surface("screen", {"channel": chans[i], "phase": i, "size": 128, "energy": 0.9}),
            Vector3(-0.34 + float(i) * 0.68, 0.955, -0.132))
        scr.rotation.x = -0.12
        root.add_child(scr)
    # 台面上的对讲机 + 一杯凉掉的咖啡
    root.add_child(G.rounded_box(Vector3(0.09, 0.16, 0.05), 4.0,
        M.surface("solid", {"color": Color(0.10, 0.10, 0.12), "rough": 0.55}),
        Vector3(w * 0.5 - 0.24, 0.85, 0.10), 8))
    var cup := G.node(G.mesh_cyl(0.038, 0.09, 12),
        M.surface("ceramic", {"color": Color(0.86, 0.86, 0.84), "seed": seed + 2}),
        Vector3(-w * 0.5 + 0.26, 0.82, 0.14))
    root.add_child(cup)
    return root


## 审讯桌椅：一张钢桌 + 两把椅 + 桌面一盏吊下来的灯（真挂灯，光打在桌上）
static func interrogation_set(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1461))
    var steel := M.surface("metal", {"color": Color(0.52, 0.53, 0.55), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(1.40, 0.045, 0.80)), steel, Vector3(0, 0.74, 0)))
    for sx in [-0.62, 0.62]:
        for sz in [-0.32, 0.32]:
            root.add_child(G.node(G.mesh_cyl(0.026, 0.72, 8), steel,
                Vector3(sx, 0.36, sz)))
    # 桌子中央一个固定环（审讯桌的手铐环就是它，不做玩法，只是读得出来）
    root.add_child(G.node(G.mesh_torus(0.055, 0.012, 12), steel, Vector3(0, 0.775, 0)))
    var chair_mat := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2})
    for i in 2:
        var c := Node3D.new()
        var z := 0.78 if i == 0 else -0.78
        c.position = Vector3(0, 0, z)
        c.rotation.y = PI if i == 0 else 0.0
        root.add_child(c)
        c.add_child(G.node(G.mesh_box(Vector3(0.42, 0.035, 0.42)), chair_mat, Vector3(0, 0.45, 0)))
        c.add_child(G.node(G.mesh_box(Vector3(0.42, 0.44, 0.035)), chair_mat,
            Vector3(0, 0.68, -0.20)))
        for sx in [-0.18, 0.18]:
            for sz in [-0.18, 0.18]:
                c.add_child(G.node(G.mesh_cyl(0.016, 0.45, 6), chair_mat,
                    Vector3(sx, 0.225, sz)))
    # 吊灯：一根线 + 一个钢罩 + 一盏往下的光
    var lamp := Node3D.new()
    lamp.position = Vector3(0, 2.30, 0)
    root.add_child(lamp)
    lamp.add_child(G.node(G.mesh_cyl(0.004, 0.55, 5),
        M.surface("solid", {"color": Color(0.12, 0.12, 0.13), "rough": 0.7}),
        Vector3(0, 0.28, 0)))
    var shade := PackedVector2Array()
    shade.append(Vector2(0.02, 0.0))
    shade.append(Vector2(0.05, -0.02))
    shade.append(Vector2(0.19, -0.14))
    shade.append(Vector2(0.20, -0.16))
    shade.append(Vector2(0.16, -0.14))
    shade.append(Vector2(0.03, -0.02))
    lamp.add_child(G.lathe(shade, 16, steel, Vector3(0, 0.0, 0)))
    lamp.add_child(G.node(G.mesh_sphere(0.026, 10),
        M.surface("emissive", {"color": Color(1.0, 0.92, 0.74), "energy": 5.0}),
        Vector3(0, -0.10, 0)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(1.0, 0.92, 0.76)
    light.light_energy = 1.5
    light.omni_range = 4.0
    light.shadow_enabled = true
    light.add_to_group("villa_lights")
    lamp.add_child(light)
    light.position = Vector3(0, -0.14, 0)
    return root


## 地面排水格栅：框 + 一排条（实例化）
static func floor_grate(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.80))
    var d := float(opts.get("d", 0.40))
    var seed := int(opts.get("seed", 1481))
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.022, d)), steel, Vector3(0, 0.005, 0)))
    var bars: Array = []
    var n := int(w / 0.055)
    for i in n:
        bars.append(Transform3D(Basis.IDENTITY,
            Vector3(-w * 0.5 + (float(i) + 0.5) * w / float(n), 0.020, 0)))
    root.add_child(G.multi(G.mesh_box(Vector3(0.022, 0.014, d - 0.06)),
        M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.85}), bars))
    return root


## 水泥隔离墩：斜台面 + 一道反光条
static func concrete_barrier(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.60))
    var seed := int(opts.get("seed", 1501))
    var cm := M.surface("conpanel", {"color": CONCRETE, "seed": seed + 1, "cells_x": 2,
        "uv": Vector3(2, 1, 1), "size": 128})
    var body := G.node(G.mesh_box(Vector3(w, 0.80, 0.52)), cm, Vector3(0, 0.40, 0))
    root.add_child(body)
    root.add_child(G.node(G.mesh_box(Vector3(w * 0.92, 0.16, 0.44)), cm, Vector3(0, 0.86, 0)))
    # 吊装孔
    root.add_child(G.node(G.mesh_torus(0.06, 0.022, 12),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2}),
        Vector3(0, 0.95, 0)))
    for sx in [-0.34, 0.34]:
        root.add_child(G.node(G.mesh_box(Vector3(0.30, 0.10, 0.012)),
            M.surface("emissive", {"color": Color(0.90, 0.86, 0.80), "energy": 0.5}),
            Vector3(sx * w, 0.52, 0.268)))
    return root


## 牢饭餐盘：分格钢盘 + 一只杯子
static func prison_tray(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1521))
    var steel := M.surface("metal", {"color": Color(0.66, 0.67, 0.69), "seed": seed + 1})
    root.add_child(G.node(G.mesh_box(Vector3(0.46, 0.016, 0.32)), steel, Vector3(0, 0.008, 0)))
    for sx in [-0.225, 0.225]:
        root.add_child(G.node(G.mesh_box(Vector3(0.014, 0.05, 0.32)), steel, Vector3(sx, 0.025, 0)))
    for sz in [-0.155, 0.155]:
        root.add_child(G.node(G.mesh_box(Vector3(0.46, 0.05, 0.014)), steel, Vector3(0, 0.025, sz)))
    # 三个分格的内凹（四壁内缩一圈，读得出"格"）
    var inner := M.surface("metal", {"color": Color(0.55, 0.56, 0.58), "seed": seed + 2})
    for i in 3:
        var x := -0.14 + float(i) * 0.14
        root.add_child(G.node(G.mesh_box(Vector3(0.12, 0.010, 0.26)), inner, Vector3(x, 0.020, 0)))
    root.add_child(G.node(G.mesh_cyl(0.038, 0.075, 12), inner, Vector3(0.17, 0.055, 0.09)))
    return root


## 灭火器：红罐 + 顶阀 + 喷管 + 墙挂架
static func fire_extinguisher(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 1541))
    var red := M.surface("solid", {"color": Color(0.62, 0.12, 0.10), "rough": 0.35, "metal": 0.15})
    var body := PackedVector2Array()
    body.append(Vector2(0.0, 0.0))
    body.append(Vector2(0.075, 0.0))
    body.append(Vector2(0.085, 0.03))
    body.append(Vector2(0.085, 0.30))
    body.append(Vector2(0.070, 0.36))
    body.append(Vector2(0.026, 0.40))
    body.append(Vector2(0.024, 0.44))
    body.append(Vector2(0.0, 0.45))
    root.add_child(G.lathe(body, 14, red))
    root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.05, 0.06)),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1}), Vector3(0, 0.47, 0)))
    root.add_child(G.sweep(PackedVector3Array([Vector3(0.03, 0.46, 0.02),
        Vector3(0.10, 0.36, 0.05), Vector3(0.11, 0.20, 0.06)]),
        0.010, M.surface("solid", {"color": Color(0.10, 0.10, 0.11), "rough": 0.8}),
        Vector3.ZERO, false, 5))
    # 一圈白色标识带
    root.add_child(G.node(G.mesh_torus(0.086, 0.008, 14),
        M.surface("solid", {"color": Color(0.88, 0.88, 0.86), "rough": 0.6}),
        Vector3(0, 0.22, 0)))
    return root
