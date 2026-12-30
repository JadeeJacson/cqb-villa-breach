extends RefCounted
## 电视台成品：主播台、演播室灯架、摄像机、提词器、监视墙、导播台、绿幕、
## 吊杆话筒、电缆盘、地面定位标记、发言台、演播转椅、ON AIR 灯箱。
##
## 这一场的"精细"重点是**电与画面**：
## - 会闪的东西一律走通用行为件 BeaconFx（REC 灯、导播台按钮、ON AIR 灯箱的频闪），
##   被逐帧写的材质先 duplicate —— 材质工厂给的是缓存共享对象，不复制就会全屋一起闪；
## - 监视墙九块屏是九张**不同画面**（每块一个 channel），这才是"监控/导播"的读感；
##   但整面只挂一盏光：九块屏九盏灯会把实时灯数直接推爆（见 PROPS.md 那条灯账）。
## - 绿幕是 `curtain_mesh` 绷出来的布，不是平面：布有折、往下兜，边缘还要压条与夹子。
##
## 一条边界：摄像机/导播台都**不带玩法**。真正的"砸掉设备让敌人看不见"要动
## 摄像头与视野系统，那是玩法层的事（而且正被并行 agent 改），素材层先只负责像。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_beacon_fx.gd")

const PLASTIC_DARK := Color(0.12, 0.12, 0.14)
const STEEL_DARK := Color(0.22, 0.23, 0.25)
const ALU := Color(0.52, 0.53, 0.55)
const FOAM := Color(0.24, 0.26, 0.24)
const GREEN_SCREEN := Color(0.10, 0.46, 0.16)
const TAPE_YELLOW := Color(0.86, 0.74, 0.14)


## 一台会闪的自发光小件（REC 灯、ON AIR 字、按钮）：造好网格并登记给 BeaconFx
static func _blink_light(parent: Node3D, mesh: Mesh, color: Color, energy: float,
        pos: Vector3, on_e: float, off_e: float, speed: float) -> void:
    var mi := G.node(mesh, M.surface("emissive", {"color": color, "energy": energy}), pos)
    parent.add_child(mi)
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.BLINK
    fx.targets = [mi]
    fx.speed = speed
    fx.on_energy = on_e
    fx.off_energy = off_e
    parent.add_child(fx)


# ============================================================
#  演播区
# ============================================================

## 主播台：弧面柜身 + 台面 + 前面一块发光台标 + 台面上的稿子与笔
static func news_desk(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.40))
    var seed := int(opts.get("seed", 2401))
    var veneer := M.surface("veneer", {"tone": Color(0.20, 0.24, 0.34), "seed": seed + 1})
    var stone := M.surface("marble", {"color": Color(0.80, 0.80, 0.82),
        "vein": Color(0.42, 0.44, 0.48), "seed": seed + 2})
    root.add_child(G.arc_panel(w, 0.86, 0.07, float(opts.get("arc_deg", 40.0)), 9, veneer,
        Vector3(0, 0.43, 0.06)))
    root.add_child(G.node(G.mesh_box(Vector3(w * 0.86, 0.80, 0.70)),
        M.surface("solid", {"color": Color(0.16, 0.17, 0.20), "rough": 0.7}),
        Vector3(0, 0.42, -0.16)))
    root.add_child(G.slab(Vector3(w, 0.05, 0.92), stone,
        M.surface("veneer", {"tone": Color(0.14, 0.16, 0.22), "seed": seed + 3}),
        Vector3(0, 0.885, 0)))
    # 前面那块台标：导播一切到这里就有"这是哪个台"的信息
    var logo := G.node(G.mesh_quad(w * 0.46, 0.20, true), M.surface("plate", {
        "text": String(opts.get("text", "NEWS 24")), "color": Color(0.06, 0.10, 0.22),
        "accent": Color(0.94, 0.92, 0.86), "size": 256}), Vector3(0, 0.52, 0.42))
    root.add_child(logo)
    # 台面上的稿子（三张错开的纸）+ 一支笔
    var sheets: Array = []
    for i in 3:
        var b := Basis(Vector3(0.21, 0, 0), Vector3(0, 0.004, 0), Vector3(0, 0, 0.29))
        sheets.append(Transform3D(b, Vector3(-0.30 + float(i) * 0.05, 0.915 + float(i) * 0.003,
            -0.16 + float(i) * 0.03)))
    root.add_child(G.multi(G.mesh_box(Vector3(1, 1, 1)), M.surface("paper", {
        "color": Color(0.92, 0.91, 0.88), "seed": seed + 4, "size": 64}), sheets))
    var pen := G.node(G.mesh_cyl(0.006, 0.14, 6),
        M.surface("solid", {"color": Color(0.10, 0.10, 0.28), "rough": 0.35}),
        Vector3(0.34, 0.917, -0.10))
    pen.rotation.z = PI * 0.5
    pen.rotation.y = 0.4
    root.add_child(pen)
    return root


## 演播室灯架：三脚底座 + 立杆 + 横臂 + 两盏菲涅尔聚光（真挂两盏光，斜打向主播位）
static func studio_light_rig(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var h := float(opts.get("h", 2.72))
    var seed := int(opts.get("seed", 2421))
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1})
    var alu := M.surface("metal", {"color": ALU, "seed": seed + 2})
    for i in 3:
        var a := float(i) / 3.0 * TAU
        var leg := G.node(G.mesh_cyl(0.022, 0.92, 8), steel,
            Vector3(cos(a) * 0.34, 0.44, sin(a) * 0.34))
        leg.rotation.z = cos(a) * 0.42
        leg.rotation.x = -sin(a) * 0.42
        root.add_child(leg)
        root.add_child(G.node(G.mesh_cyl(0.055, 0.026, 10),
            M.surface("solid", {"color": Color(0.10, 0.10, 0.11), "rough": 0.8}),
            Vector3(cos(a) * 0.62, 0.026, sin(a) * 0.62)))
    root.add_child(G.node(G.mesh_cyl(0.030, h - 0.5, 10), steel, Vector3(0, (h - 0.5) * 0.5 + 0.30, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.16, 0.10, 0.16)), steel, Vector3(0, h - 0.18, 0)))
    # 横臂 + 两盏头：一盏往前打、一盏往侧后打（三点布光里的 key 与 back）
    root.add_child(G.node(G.mesh_cyl(0.020, 1.50, 8), steel, Vector3(0, h - 0.10, 0),
        Vector3(0, 0, PI * 0.5)))
    for i in 2:
        var x := -0.62 + float(i) * 1.24
        var head := Node3D.new()
        head.position = Vector3(x, h - 0.22, 0)
        head.rotation.x = 0.62 if i == 0 else -0.42
        root.add_child(head)
        var prof := PackedVector2Array()
        prof.append(Vector2(0.0, 0.0))
        prof.append(Vector2(0.10, 0.0))
        prof.append(Vector2(0.115, 0.06))
        prof.append(Vector2(0.135, 0.20))
        prof.append(Vector2(0.150, 0.24))
        prof.append(Vector2(0.0, 0.245))
        head.add_child(G.lathe(prof, 14, alu))
        # 菲涅尔透镜：一圈一圈的同心环用贴图给不了，就给一片亮面 + 一圈压环
        head.add_child(G.node(G.mesh_cyl(0.135, 0.012, 14), M.surface("emissive", {
            "color": Color(1.0, 0.96, 0.86), "energy": 5.0}), Vector3(0, 0.24, 0),
            Vector3(PI * 0.5, 0, 0)))
        head.add_child(G.node(G.mesh_torus(0.148, 0.010, 14), steel, Vector3(0, 0.245, 0)))
        # 灯架后面那块散热尾罩
        head.add_child(G.node(G.mesh_box(Vector3(0.20, 0.16, 0.10)), alu, Vector3(0, -0.06, -0.02)))
        var light := SpotLight3D.new()
        light.name = "Light"
        light.light_color = Color(1.0, 0.93, 0.80)
        light.light_energy = 1.6 if i == 0 else 0.9
        light.spot_range = 9.0
        light.spot_angle = 26.0 * 0.0174532925199433
        light.shadow_enabled = false
        light.add_to_group("villa_lights")
        head.add_child(light)
        light.position = Vector3(0, 0.26, 0.02)
        light.rotation.x = PI * 0.5
    return root


## 演播室摄像机：三脚 + 云台 + 机身 + 遮光斗 + 顶置取景器 + 会闪的 REC 灯
static func camera_studio(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2441))
    var dark := M.surface("solid", {"color": PLASTIC_DARK, "rough": 0.5})
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1})
    for i in 3:
        var a := float(i) / 3.0 * TAU + 0.5
        var leg := G.node(G.mesh_cyl(0.018, 1.02, 8), steel,
            Vector3(cos(a) * 0.20, 0.50, sin(a) * 0.20))
        leg.rotation.z = cos(a) * 0.34
        leg.rotation.x = -sin(a) * 0.34
        root.add_child(leg)
    root.add_child(G.node(G.mesh_box(Vector3(0.26, 0.05, 0.26)), steel, Vector3(0, 1.02, 0)))
    root.add_child(G.node(G.mesh_cyl(0.055, 0.10, 12), dark, Vector3(0, 1.09, 0)))
    var body := G.rounded_box(Vector3(0.30, 0.26, 0.52), 4.0, dark, Vector3(0, 1.28, -0.02), 9)
    root.add_child(body)
    # 遮光斗：前面一个方筒 + 顶上一片斜出的檐（摄像机最标志性的那一块）
    root.add_child(G.node(G.mesh_box(Vector3(0.22, 0.20, 0.02)), dark, Vector3(0, 1.28, 0.26)))
    root.add_child(G.node(G.mesh_box(Vector3(0.26, 0.02, 0.20)), dark, Vector3(0, 1.40, 0.34)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.02, 0.22, 0.20)), dark,
            Vector3(sx * 0.12, 1.28, 0.34)))
    root.add_child(G.node(G.mesh_cyl(0.075, 0.05, 14),
        M.surface("solid", {"color": Color(0.05, 0.05, 0.07), "rough": 0.25, "metal": 0.4}),
        Vector3(0, 1.28, 0.28), Vector3(PI * 0.5, 0, 0)))
    # 顶置取景器 + 侧手柄
    root.add_child(G.node(G.mesh_box(Vector3(0.14, 0.09, 0.16)), dark, Vector3(0, 1.47, -0.10)))
    root.add_child(G.node(G.mesh_cyl(0.028, 0.05, 10),
        M.surface("emissive", {"color": Color(0.30, 0.62, 0.90), "energy": 1.4}),
        Vector3(0, 1.47, -0.19), Vector3(PI * 0.5, 0, 0)))
    root.add_child(G.node(G.mesh_cyl(0.016, 0.26, 8), steel, Vector3(0.19, 1.42, -0.04),
        Vector3(0, 0, PI * 0.5)))
    # 电缆：从机尾拖到地上
    root.add_child(G.sweep(PackedVector3Array([Vector3(0, 1.24, -0.28),
        Vector3(-0.06, 0.90, -0.42), Vector3(-0.14, 0.06, -0.50)]),
        0.014, M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.85}),
        Vector3.ZERO, false, 6))
    _blink_light(root, G.mesh_box(Vector3(0.055, 0.020, 0.012)),
        Color(0.95, 0.14, 0.10), 3.0, Vector3(0.0, 1.52, 0.16), 3.4, 0.15, 0.9)
    return root


## 提词器：立杆 + 一台往斜上方亮的屏 + 一块 45° 的分光玻璃 + 遮光罩
static func teleprompter(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2461))
    var steel := M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1})
    var dark := M.surface("solid", {"color": PLASTIC_DARK, "rough": 0.55})
    root.add_child(G.node(G.mesh_box(Vector3(0.34, 0.024, 0.30)), steel, Vector3(0, 0.012, 0)))
    root.add_child(G.node(G.mesh_cyl(0.026, 1.02, 10), steel, Vector3(0, 0.52, -0.04)))
    # 屏朝上，字经 45° 玻璃反射进主播眼睛 —— 这两件的相对角度是这台机器的全部
    var mon := Node3D.new()
    mon.position = Vector3(0, 1.06, -0.02)
    mon.rotation.x = -PI * 0.5 + 0.30
    root.add_child(mon)
    mon.add_child(G.node(G.mesh_box(Vector3(0.36, 0.26, 0.05)), dark))
    mon.add_child(G.node(G.mesh_quad(0.32, 0.22, true), M.surface("screen", {
        "channel": "news", "phase": 0, "size": 128, "energy": 1.3}), Vector3(0, 0, 0.028)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.86, 0.92, 1.0)
    light.light_energy = 0.22
    light.omni_range = 2.0
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    mon.add_child(light)
    light.position = Vector3(0, 0, 0.10)
    var beam := G.node(G.mesh_quad(0.40, 0.30, true), M.glass(Color(0.62, 0.78, 0.86), 0.06),
        Vector3(0, 1.24, 0.14))
    beam.rotation.x = -0.79
    root.add_child(beam)
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.02, 0.24, 0.26)), dark,
            Vector3(sx * 0.20, 1.24, 0.14)))
    root.add_child(G.node(G.mesh_box(Vector3(0.44, 0.02, 0.30)), dark, Vector3(0, 1.38, 0.14)))
    return root


## 监视墙：3×3 九块屏，每块一个不同频道；整面只挂一盏光（灯账）
static func monitor_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.40))
    var h := float(opts.get("h", 1.50))
    var seed := int(opts.get("seed", 2481))
    var bezel := M.surface("solid", {"color": Color(0.09, 0.09, 0.11), "rough": 0.6})
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.08)),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1}), Vector3(0, 0, -0.05)))
    var chans := ["news", "static", "slate", "cartoon", "ad", "news", "static", "slate", "cartoon"]
    var sw := (w - 0.20) / 3.0
    var sh := (h - 0.16) / 3.0
    for r in 3:
        for c in 3:
            var i := r * 3 + c
            var x := -w * 0.5 + 0.10 + (float(c) + 0.5) * sw
            var y := -h * 0.5 + 0.08 + (float(2 - r) + 0.5) * sh
            root.add_child(G.node(G.mesh_box(Vector3(sw - 0.03, sh - 0.03, 0.03)), bezel,
                Vector3(x, y, 0.0)))
            root.add_child(G.node(G.mesh_quad(sw - 0.07, sh - 0.07, true), M.surface("screen", {
                "channel": chans[i], "phase": i % 4, "size": 128,
                "energy": 0.85 + float(i % 3) * 0.12}), Vector3(x, y, 0.02)))
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.76, 0.84, 1.0)
    light.light_energy = 0.55
    light.omni_range = 5.0
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 0, 0.55)
    # 下沿一条设备缝 + 两颗指示LED（会闪）
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.04, 0.10)), bezel, Vector3(0, -h * 0.5 - 0.02, 0)))
    var leds: Array = []
    for i in 5:
        var mi := G.node(G.mesh_sphere(0.010, 8), M.surface("emissive", {
            "color": Color(0.20, 0.86, 0.34) if i % 2 == 0 else Color(0.92, 0.24, 0.16),
            "energy": 2.4}), Vector3(-w * 0.5 + 0.16 + float(i) * 0.10, -h * 0.5 - 0.02, 0.055))
        root.add_child(mi)
        leds.append(mi)
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.BLINK
    fx.targets = leds
    fx.speed = 2.1
    fx.on_energy = 3.0
    fx.off_energy = 0.20
    root.add_child(fx)
    return root


## 导播台：斜面 + 一排推子 + 两只摇杆 + 一堆会闪的按钮 + 侧板
static func control_console(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 2.20))
    var seed := int(opts.get("seed", 2501))
    var shell := M.surface("solid", {"color": Color(0.20, 0.21, 0.24), "rough": 0.6})
    var dark := M.surface("solid", {"color": PLASTIC_DARK, "rough": 0.55})
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.62, 0.80)), shell, Vector3(0, 0.31, 0)))
    var slope := G.node(G.mesh_box(Vector3(w - 0.10, 0.04, 0.62)), dark, Vector3(0, 0.78, 0.02))
    slope.rotation.x = -0.42
    root.add_child(slope)
    root.add_child(G.node(G.mesh_box(Vector3(w + 0.04, 0.05, 0.86)), shell, Vector3(0, 0.645, 0)))
    # 推子：8 轨，每轨一条槽 + 一个帽（帽的位置各不相同 —— 导播台的"指纹"）。
    # 斜面上的东西一律用"斜面自己的坐标系"摆好，再整体乘一次斜面的变换：
    # 直接把世界坐标塞进实例、又指望某个父节点去转，会把位置一起转飞。
    var deck := Transform3D(Basis(Vector3(1, 0, 0), -0.42), Vector3(0, 0.80, 0.05))
    var unit := G.mesh_box(Vector3(1, 1, 1))
    var slots: Array = []
    var caps: Array = []
    for i in 8:
        var x := -w * 0.5 + 0.24 + float(i) * 0.22
        slots.append(deck * Transform3D(Basis(Vector3(0.012, 0, 0), Vector3(0, 0.006, 0),
            Vector3(0, 0, 0.20)), Vector3(x, 0.012, 0.0)))
        var lv := float(absi(hash(seed + i * 31)) % 14) / 100.0
        caps.append(deck * Transform3D(Basis(Vector3(0.030, 0, 0), Vector3(0, 0.016, 0),
            Vector3(0, 0, 0.022)), Vector3(x, 0.026, lv * 0.7)))
    var slot_mi := G.multi(unit, M.surface("solid", {
        "color": Color(0.06, 0.06, 0.07), "rough": 0.9}), slots)
    if slot_mi != null:
        root.add_child(slot_mi)
    var cap_mi := G.multi(unit, M.surface("metal", {"color": ALU, "seed": seed + 1}), caps)
    if cap_mi != null:
        root.add_child(cap_mi)
    # 两只摇杆 + 一排会闪的按钮
    for sx in [-w * 0.5 + 0.14, w * 0.5 - 0.14]:
        root.add_child(G.node(G.mesh_cyl(0.014, 0.10, 8), dark, Vector3(sx, 0.86, -0.22)))
        root.add_child(G.knob(0.026, M.surface("solid", {"color": Color(0.30, 0.32, 0.36),
            "rough": 0.4}), Vector3(sx, 0.92, -0.22)))
    var btns: Array = []
    for i in 10:
        var mi := G.node(G.mesh_box(Vector3(0.028, 0.010, 0.028)), M.surface("emissive", {
            "color": Color(0.92, 0.30, 0.16) if i % 3 == 0 else Color(0.20, 0.78, 0.92),
            "energy": 1.6}), Vector3(-w * 0.5 + 0.30 + float(i) * 0.17, 0.812, -0.10))
        root.add_child(mi)
        btns.append(mi)
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.BLINK
    fx.targets = btns
    fx.speed = 1.6
    fx.on_energy = 2.6
    fx.off_energy = 0.25
    root.add_child(fx)
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(0.70, 0.82, 1.0)
    light.light_energy = 0.28
    light.omni_range = 2.8
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 0.95, -0.05)
    return root


## 绿幕：一整块绷起来的布（curtain_mesh）+ 上下压条 + 两侧钢管与夹子
static func green_screen(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 4.00))
    var h := float(opts.get("h", 2.80))
    var seed := int(opts.get("seed", 2521))
    var cloth := M.surface("fabric", {"color": GREEN_SCREEN, "seed": seed + 1,
        "thread": 40, "wear": 0.10, "uv": Vector3(4, 3, 1)})
    var steel := M.surface("metal", {"color": ALU, "seed": seed + 2})
    var panel := G.node(G.curtain_mesh(w, h, 9, 0.075, 10), cloth, Vector3(0, h * 0.5, 0))
    root.add_child(panel)
    # 上下压条：布是夹在管子上绷紧的，不压就是"贴了张墙纸"
    for dy in [h - 0.02, 0.04]:
        root.add_child(G.node(G.mesh_box(Vector3(w + 0.10, 0.05, 0.10)), steel,
            Vector3(0, dy, 0)))
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_cyl(0.028, h + 0.10, 10), steel,
            Vector3(sx * (w * 0.5 + 0.10), (h + 0.10) * 0.5, 0)))
        root.add_child(G.node(G.mesh_cyl(0.028, 0.60, 10), steel,
            Vector3(sx * (w * 0.5 + 0.40), 0.30, 0), Vector3(0.30, 0, 0)))
        # 一排布夹：沿上压条等距
        for i in 5:
            root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.07, 0.05)),
                M.surface("metal", {"color": STEEL_DARK, "seed": seed + 3}),
                Vector3(sx * (w * 0.5 - float(i) * 0.30), h - 0.02, 0.06)))
    return root


## 地面定位标记：一块深色地垫 + 两条黄胶带成的 T + 一张点位号牌
static func floor_marks(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.60))
    var seed := int(opts.get("seed", 2541))
    root.add_child(G.node(G.mesh_box(Vector3(w, 0.012, w)),
        M.surface("carpet", {"color": Color(0.16, 0.16, 0.18), "seed": seed + 1}),
        Vector3(0, 0.006, 0)))
    var tape := M.surface("solid", {"color": TAPE_YELLOW, "rough": 0.5})
    root.add_child(G.node(G.mesh_box(Vector3(w - 0.30, 0.004, 0.05)), tape, Vector3(0, 0.014, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.05, 0.004, w - 0.50)), tape,
        Vector3(0, 0.014, -0.22)))
    for i in 4:
        var a := float(i) / 4.0 * TAU
        root.add_child(G.node(G.mesh_box(Vector3(0.16, 0.004, 0.04)), tape,
            Vector3(cos(a) * (w * 0.5 - 0.20), 0.014, sin(a) * (w * 0.5 - 0.20)),
            Vector3(0, -a, 0)))
    var tag := G.node(G.mesh_quad(0.34, 0.10, true), M.surface("plate", {
        "text": String(opts.get("text", "CAM 1")), "color": Color(0.10, 0.10, 0.12),
        "accent": Color(0.94, 0.88, 0.30), "size": 128}), Vector3(0, 0.30, w * 0.5 - 0.06))
    tag.rotation.x = -0.30
    root.add_child(tag)
    root.add_child(G.node(G.mesh_cyl(0.010, 0.30, 6),
        M.surface("metal", {"color": ALU, "seed": seed + 2}), Vector3(0, 0.15, w * 0.5 - 0.06)))
    return root


# ============================================================
#  零碎
# ============================================================

## 吊杆话筒：立杆 + 斜伸的吊杆 + 话筒本体 + 毛罩 + 一根垂下来的线
static func boom_mic(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2561))
    var carbon := M.surface("solid", {"color": Color(0.10, 0.10, 0.11), "rough": 0.65})
    root.add_child(G.node(G.mesh_cyl(0.16, 0.022, 12),
        M.surface("metal", {"color": STEEL_DARK, "seed": seed + 1}), Vector3(0, 0.011, 0)))
    root.add_child(G.node(G.mesh_cyl(0.024, 1.70, 10), carbon, Vector3(0, 0.86, 0)))
    var boom := G.node(G.mesh_cyl(0.016, 1.70, 8), carbon, Vector3(0.62, 1.94, 0))
    boom.rotation.z = -1.16
    root.add_child(boom)
    root.add_child(G.node(G.mesh_cyl(0.014, 0.22, 8), carbon, Vector3(1.36, 1.86, 0),
        Vector3(0, 0, PI * 0.5)))
    var mic := G.node(G.mesh_capsule(0.036, 0.24, 10),
        M.surface("metal", {"color": ALU, "seed": seed + 2}), Vector3(1.52, 1.86, 0))
    mic.rotation.z = PI * 0.5
    root.add_child(mic)
    # 毛罩（windsock）：一块兜住的布，比一个大胶囊像得多
    var sock := G.node(G.curved_quad(0.30, 0.16, 0.55, 0.30, 5), M.surface("fabric", {
        "color": Color(0.34, 0.30, 0.26), "seed": seed + 3, "thread": 44}),
        Vector3(1.50, 1.87, 0.01))
    sock.rotation.y = PI * 0.5
    root.add_child(sock)
    root.add_child(G.sweep(PackedVector3Array([Vector3(1.40, 1.82, 0),
        Vector3(1.10, 1.20, -0.10), Vector3(0.30, 0.20, -0.16), Vector3(0.02, 0.05, -0.18)]),
        0.008, M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.9}),
        Vector3.ZERO, false, 6))
    return root


## 电缆盘：两只法兰盘 + 鼓芯 + 缠在上面的线圈 + 一段拖出来的缆
static func cable_spool(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2581))
    var wood := M.surface("crate", {"tone": Color(0.44, 0.32, 0.19), "seed": seed + 1})
    var cable := M.surface("solid", {"color": Color(0.09, 0.09, 0.11), "rough": 0.8})
    for sz in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_cyl(0.32, 0.030, 18), wood,
            Vector3(0, 0.33, sz * 0.16), Vector3(PI * 0.5, 0, 0)))
    root.add_child(G.node(G.mesh_cyl(0.10, 0.34, 14), wood, Vector3(0, 0.33, 0),
        Vector3(PI * 0.5, 0, 0)))
    # 缠好的线：一体的一筒（真实线盘上看不到一圈圈，只看到两端各几圈槽）
    root.add_child(G.node(G.mesh_cyl(0.205, 0.26, 16), cable, Vector3(0, 0.33, 0),
        Vector3(PI * 0.5, 0, 0)))
    # 端头的几圈沟：TorusMesh 默认躺在 XZ，鼓芯轴是 Z，所以每个环要在**自己的实例变换里**立起来。
    # 转 MultiMeshInstance3D 那个节点不行 —— 那会连"环沿 Z 排开"的偏移一起转成沿 Y。
    var rings: Array = []
    var upright := Basis(Vector3(1, 0, 0), PI * 0.5)
    for i in 3:
        rings.append(Transform3D(upright, Vector3(0, 0.33, -0.11 + float(i) * 0.11)))
    var wound := G.multi(G.mesh_torus(0.208, 0.014, 10), cable, rings)
    if wound != null:
        root.add_child(wound)
    root.add_child(G.sweep(PackedVector3Array([Vector3(0.20, 0.30, 0.18),
        Vector3(0.36, 0.06, 0.30), Vector3(0.50, 0.03, 0.40)]),
        0.016, cable, Vector3.ZERO, false, 6))
    return root


## 发言台：斜台 + 立柱 + 底座 + 两支小话筒 + 前面一块号牌
static func podium_broadcast(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2601))
    var veneer := M.surface("veneer", {"tone": Color(0.26, 0.19, 0.14), "seed": seed + 1})
    var dark := M.surface("solid", {"color": PLASTIC_DARK, "rough": 0.6})
    root.add_child(G.node(G.mesh_box(Vector3(0.56, 1.02, 0.40)), veneer, Vector3(0, 0.51, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.66, 0.05, 0.50)), veneer, Vector3(0, 1.05, 0.02)))
    var top := G.node(G.mesh_box(Vector3(0.62, 0.04, 0.44)),
        M.surface("marble", {"color": Color(0.78, 0.77, 0.75),
            "vein": Color(0.44, 0.44, 0.48), "seed": seed + 2}), Vector3(0, 1.09, 0.04))
    top.rotation.x = -0.16
    root.add_child(top)
    for sx in [-0.14, 0.10]:
        root.add_child(G.node(G.mesh_cyl(0.008, 0.26, 6), dark, Vector3(sx, 1.20, 0.10),
            Vector3(0.30, 0, sx * 1.2)))
        root.add_child(G.node(G.mesh_capsule(0.016, 0.07, 8),
            M.surface("metal", {"color": ALU, "seed": seed + 3}),
            Vector3(sx - 0.02, 1.32, 0.14), Vector3(0.5, 0, 0.2)))
    var tag := G.node(G.mesh_quad(0.42, 0.13, true), M.surface("plate", {
        "text": String(opts.get("text", "PRESS")), "color": Color(0.10, 0.16, 0.30),
        "accent": Color(0.92, 0.90, 0.84), "size": 256}), Vector3(0, 0.56, 0.205))
    root.add_child(tag)
    return root


## 演播转椅：五星脚（实例化）+ 轮 + 气压杆 + 坐垫 + 靠背
static func studio_chair(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var seed := int(opts.get("seed", 2621))
    var dark := M.surface("solid", {"color": Color(0.13, 0.13, 0.15), "rough": 0.6})
    var mesh_mat := M.surface("fabric", {"color": Color(0.16, 0.16, 0.18), "seed": seed + 1,
        "thread": 36})
    var unit := G.mesh_box(Vector3(1, 1, 1))
    var arms: Array = []
    var wheels: Array = []
    for i in 5:
        var a := float(i) / 5.0 * TAU
        var b := Basis(Vector3(0.30, 0, 0), Vector3(0, 0.030, 0), Vector3(0, 0, 0.050)) \
            * Basis(Vector3(0, 1, 0), -a)
        arms.append(Transform3D(b, Vector3(cos(a) * 0.15, 0.06, sin(a) * 0.15)))
        wheels.append(Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5),
            Vector3(cos(a) * 0.30, 0.028, sin(a) * 0.30)))
    root.add_child(G.multi(unit, dark, arms))
    # 轮子的朝向也写在实例变换里：转节点会把五个轮的分布位置一起转走
    root.add_child(G.multi(G.mesh_cyl(0.028, 0.020, 8), dark, wheels))
    root.add_child(G.node(G.mesh_cyl(0.028, 0.32, 10),
        M.surface("metal", {"color": ALU, "seed": seed + 2}), Vector3(0, 0.24, 0)))
    root.add_child(G.rounded_box(Vector3(0.46, 0.09, 0.44), 5.0, mesh_mat,
        Vector3(0, 0.45, 0), 8))
    var back := G.rounded_box(Vector3(0.44, 0.52, 0.07), 4.6, mesh_mat, Vector3(0, 0.74, -0.20), 8)
    back.rotation.x = -0.14
    root.add_child(back)
    for sx in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.03, 0.14, 0.03)), dark,
            Vector3(sx * 0.24, 0.56, -0.04)))
    return root


## ON AIR 灯箱：铝壳 + 一块点阵字面 + 里面一盏光（会频闪，像真的镇流器在抖）
static func sign_on_air(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 0.62))
    var h := float(opts.get("h", 0.26))
    var seed := int(opts.get("seed", 2641))
    root.add_child(G.node(G.mesh_box(Vector3(w, h, 0.09)),
        M.surface("metal", {"color": ALU, "seed": seed + 1}), Vector3(0, 0, -0.045)))
    var face_mi := G.node(G.mesh_quad(w - 0.05, h - 0.05, true), M.surface("plate", {
        "text": String(opts.get("text", "ON AIR")), "color": Color(0.42, 0.06, 0.04),
        "accent": Color(1.0, 0.92, 0.78), "size": 256}), Vector3(0, 0, 0.002))
    root.add_child(face_mi)
    var light := OmniLight3D.new()
    light.name = "Light"
    light.light_color = Color(1.0, 0.42, 0.30)
    light.light_energy = 0.45
    light.omni_range = 2.6
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, 0, 0.24)
    # 面本身也闪：BLINK 会 duplicate 材质，所以不会连到别的 plate 上
    var fx := Fx.new()
    fx.name = "BeaconFx"
    fx.mode = Fx.Mode.BLINK
    fx.targets = [face_mi]
    fx.speed = 0.55
    fx.on_energy = 2.4
    fx.off_energy = 1.1
    root.add_child(fx)
    for sy in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_box(Vector3(0.02, 0.03, 0.14)),
            M.surface("metal", {"color": STEEL_DARK, "seed": seed + 2}),
            Vector3(sy * (w * 0.5 - 0.03), 0, -0.11)))
    return root
