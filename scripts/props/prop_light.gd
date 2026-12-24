extends RefCounted
## 灯具成品：真正会发的光，不是"贴了个亮面的盒子"。
##
## 一盏灯的构成（这是"精细"与白膜的全部差距）：
##   玻璃壳(半透明 + 点灯时自己发辉光) → 灯丝(螺旋扫掠，unshaded 高自发光，色温随预热变化)
##   → 螺口(黄铜车削 + 4 圈螺纹) → 座/罩/线(车削陶瓷、织物透光罩、编织线扫掠)
##   → 真正的 OmniLight3D（能量与灯丝同步呼吸，进 villa_lights 组受灯预算管）
##
## 三个必须记住的坑（都实测过）：
## 1) **驱动中的材质必须 duplicate()**：props_mat 按参数缓存、返回同一个对象。
##    灯丝能量/颜色是每盏灯自己抖的，直接写缓存材质 = 全屋的灯跟着同一盏一起闪。
## 2) 物理灯单位在本工程是关的（use_physical_light_units=false），设 lumens/temperature 不生效，
##    色温要用 props_tex.kelvin_to_rgb 自己换算成 light_color。
## 3) 关灯用 energy=0，不要碰 `visible` —— `visible` 是 light_budget.gd 的开关。

const Tex = preload("res://scripts/props/props_tex.gd")
const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_lamp_fx.gd")

const BRASS := Color(0.62, 0.48, 0.24)
const PORCELAIN := Color(0.80, 0.78, 0.72)


# ============================================================
#  灯泡本体（其它灯具都复用它）
# ============================================================

## 返回 {"node": Node3D, "envelope": MeshInstance3D, "filament": MeshInstance3D,
##        "light": OmniLight3D, "fx": Node}
## r = 灯泡最大半径；bulb 的原点在螺口底面（y=0），装进灯座时按灯座高度抬。
static func bulb_node(r: float, kelvin: float, on: bool, with_light: bool,
        energy: float, light_range: float) -> Dictionary:
    var root := Node3D.new()
    root.name = "Bulb"
    # Switchable glass retains its emissive capability even when constructed cold.
    var env_mat := (M.surface("bulb", {"on": true, "glow": Tex.kelvin_to_rgb(kelvin)}) \
        as StandardMaterial3D).duplicate() as StandardMaterial3D
    if not on:
        env_mat.emission_energy_multiplier = 0.0
    # An unshaded material copy drops its hidden emission properties in Godot 4.7.
    # Give this switchable wire its own lit surface, with separate cold metal and hot emission.
    var fil_mat := StandardMaterial3D.new()
    fil_mat.albedo_color = Color(0.12, 0.085, 0.055)
    fil_mat.metallic = 0.6
    fil_mat.roughness = 0.48
    fil_mat.emission_enabled = true
    fil_mat.emission = Tex.kelvin_to_rgb(kelvin)
    fil_mat.emission_energy_multiplier = 6.0 if on else 0.0

    # 玻璃壳：从螺口颈往上鼓出一个 A 形
    var glass := PackedVector2Array()
    var s := r / 0.033
    glass.append(Vector2(0.0115 * s, 0.020 * s))
    glass.append(Vector2(0.0135 * s, 0.030 * s))
    glass.append(Vector2(0.0240 * s, 0.044 * s))
    glass.append(Vector2(0.0320 * s, 0.062 * s))
    glass.append(Vector2(0.0300 * s, 0.084 * s))
    glass.append(Vector2(0.0170 * s, 0.098 * s))
    glass.append(Vector2(0.0000 * s, 0.102 * s))
    var envelope := G.lathe(glass, 11, env_mat, Vector3.ZERO, 1.0, true, true)

    # 螺口：黄铜车削 + 4 圈螺纹
    var base := PackedVector2Array()
    base.append(Vector2(0.0, 0.0))
    base.append(Vector2(0.0105 * s, 0.0))
    base.append(Vector2(0.0125 * s, 0.004 * s))
    base.append(Vector2(0.0125 * s, 0.020 * s))
    base.append(Vector2(0.0100 * s, 0.022 * s))
    base.append(Vector2(0.0, 0.0235 * s))
    root.add_child(G.lathe(base, 10, M.surface("metal", {"color": BRASS, "seed": 71}), Vector3.ZERO, 1.0, true, true))
    for i in 3:
        var th := G.mesh_torus(0.0123 * s, 0.0013 * s, 7)
        root.add_child(G.node(th, M.surface("metal", {"color": BRASS, "seed": 72}),
            Vector3(0, (0.0055 + 0.0038 * float(i)) * s, 0)))

    # 灯丝：6 圈螺旋丝 + 两根支撑杆（这就是"看见光源本体"的那一层）
    var helix := PackedVector3Array()
    var turns := 6
    var steps := turns * 4
    var fr := 0.0075 * s
    for i in steps + 1:
        var t := float(i) / float(steps)
        var a := t * float(turns) * TAU
        helix.append(Vector3(cos(a) * fr, (0.042 + 0.030 * t) * s, sin(a) * fr))
    var filament := G.sweep(helix, 0.0011 * s, fil_mat, Vector3.ZERO, false, 4)
    root.add_child(filament)
    for side in [-1.0, 1.0]:
        root.add_child(G.node(G.mesh_cyl(0.0013 * s, 0.026 * s, 5),
            M.surface("metal", {"color": Color(0.5, 0.5, 0.52), "seed": 73}),
            Vector3(side * fr * 0.72, 0.032 * s, 0)))

    var light: OmniLight3D = null
    if with_light:
        light = OmniLight3D.new()
        light.name = "Light"
        light.light_color = Tex.kelvin_to_rgb(kelvin)
        light.light_energy = energy if on else 0.0
        light.omni_range = light_range
        light.shadow_enabled = false
        light.light_specular = 0.4
        light.add_to_group("villa_lights")
        root.add_child(light)
        light.position = Vector3(0, 0.058 * s, 0)

    root.add_child(envelope)
    var fx := Fx.new()
    fx.name = "LampFx"
    fx.light = light
    fx.filament = filament
    fx.envelope = envelope
    fx.base_energy = energy
    fx.base_filament = 6.0
    fx.kelvin = kelvin
    fx.on = on
    fx.mode = Fx.Mode.INCANDESCENT
    root.add_child(fx)
    return {"node": root, "envelope": envelope, "filament": filament, "light": light, "fx": fx}


# ============================================================
#  六个成品灯具
# ============================================================

## 裸挂灯泡：地下室／车库／储藏间那种，一根线吊着。
static func bulb_bare(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var kelvin := float(opts.get("kelvin", 2600.0))
    var on := bool(opts.get("on", true))
    var drop := float(opts.get("drop", 0.45))
    # 电线：从天花板原点往下，带一点点垂
    var path := PackedVector3Array([Vector3(0, 0, 0), Vector3(0.008, -drop * 0.5, 0.004),
        Vector3(0, -drop, 0)])
    root.add_child(G.sweep(path, 0.0035,
        M.surface("solid", {"color": Color(0.12, 0.11, 0.10), "rough": 0.75}), Vector3.ZERO, false, 6))
    # 瓷灯座
    var socket := PackedVector2Array()
    socket.append(Vector2(0.0, 0.0))
    socket.append(Vector2(0.020, 0.0))
    socket.append(Vector2(0.023, 0.006))
    socket.append(Vector2(0.023, 0.034))
    socket.append(Vector2(0.017, 0.040))
    socket.append(Vector2(0.0, 0.042))
    root.add_child(G.lathe(socket, 12, M.surface("ceramic", {"color": PORCELAIN, "seed": 81}),
        Vector3(0, -drop - 0.042, 0), 1.0, true, true))
    var b := bulb_node(0.033, kelvin, on, true, float(opts.get("energy", 1.35)),
        float(opts.get("range", 5.4)))
    b["node"].rotation.x = PI
    b["node"].position = Vector3(0, -drop - 0.042 + 0.016, 0)
    root.add_child(b["node"])
    return root


## 台灯：车削陶瓷座 + 织物透光罩 + 罩里一颗小灯泡。
static func lamp_table(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var kelvin := float(opts.get("kelvin", 2700.0))
    var on := bool(opts.get("on", true))
    var tone: Color = opts.get("tone", Color(0.42, 0.34, 0.28))
    # 陶瓷座：三段鼓肚的车削件
    var prof := PackedVector2Array()
    prof.append(Vector2(0.0, 0.0))
    prof.append(Vector2(0.070, 0.0))
    prof.append(Vector2(0.075, 0.008))
    prof.append(Vector2(0.052, 0.030))
    prof.append(Vector2(0.068, 0.062))
    prof.append(Vector2(0.075, 0.090))
    prof.append(Vector2(0.058, 0.130))
    prof.append(Vector2(0.026, 0.168))
    prof.append(Vector2(0.022, 0.200))
    prof.append(Vector2(0.0, 0.205))
    root.add_child(G.lathe(prof, 18, M.surface("ceramic", {"color": tone, "seed": int(opts.get("seed", 91))})))
    # 布罩：上小下大的锥筒，双面 + 从里面透光
    var shade_mat := (M.surface("shade", {"color": Color(0.78, 0.66, 0.44), "seed": 92,
        "glow": Tex.kelvin_to_rgb(kelvin), "glow_energy": 0.8}) \
        as StandardMaterial3D).duplicate() as StandardMaterial3D
    var shade := CylinderMesh.new()
    shade.top_radius = 0.105
    shade.bottom_radius = 0.150
    shade.height = 0.150
    shade.radial_segments = 20
    shade.rings = 1
    shade.cap_top = false
    shade.cap_bottom = false
    var shade_mi := G.node(shade, shade_mat, Vector3(0, 0.278, 0))
    root.add_child(shade_mi)
    # 罩口上下沿的金属圈
    for yy in [0.203, 0.353]:
        root.add_child(G.node(G.mesh_torus(0.107 if yy < 0.28 else 0.151, 0.004, 14),
            M.surface("metal", {"color": Color(0.55, 0.5, 0.42), "seed": 93}),
            Vector3(0, yy, 0)))
    var b := bulb_node(0.024, kelvin, on, true, float(opts.get("energy", 0.95)),
        float(opts.get("range", 4.2)))
    b["node"].position = Vector3(0, 0.212, 0)
    root.add_child(b["node"])
    var fx: Node = b["fx"]
    fx.shade = shade_mi
    fx.base_energy = float(opts.get("energy", 0.95))
    # 开关：座子底部一个小黄铜钮
    root.add_child(G.knob(0.009, M.surface("metal", {"color": BRASS, "seed": 94}),
        Vector3(0.062, 0.030, 0.020)))
    return root


## 吊灯：天花板吸盘 + 编织线（带一点垂）+ 黄铜灯座 + 玻璃球罩。
static func lamp_pendant(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var kelvin := float(opts.get("kelvin", 2700.0))
    var on := bool(opts.get("on", true))
    var drop := float(opts.get("drop", 0.62))
    var canopy := PackedVector2Array()
    canopy.append(Vector2(0.0, -0.030))
    canopy.append(Vector2(0.055, -0.028))
    canopy.append(Vector2(0.062, -0.006))
    canopy.append(Vector2(0.0, 0.0))
    root.add_child(G.lathe(canopy, 14,
        M.surface("metal", {"color": BRASS, "seed": 101}), Vector3.ZERO, 1.0, true, true))
    root.add_child(G.sweep(PackedVector3Array([Vector3(0, -0.02, 0),
        Vector3(0.006, -drop * 0.55, 0.003), Vector3(0, -drop, 0)]), 0.0042,
        M.surface("fabric", {"color": Color(0.30, 0.26, 0.20), "seed": 102, "thread": 22}),
        Vector3.ZERO, false, 6))
    var socket := PackedVector2Array()
    socket.append(Vector2(0.0, 0.0))
    socket.append(Vector2(0.026, 0.0))
    socket.append(Vector2(0.030, 0.008))
    socket.append(Vector2(0.030, 0.046))
    socket.append(Vector2(0.020, 0.052))
    socket.append(Vector2(0.0, 0.054))
    root.add_child(G.lathe(socket, 14, M.surface("metal", {"color": BRASS, "seed": 103}),
        Vector3(0, -drop - 0.054, 0), 1.0, true, true))
    var b := bulb_node(0.030, kelvin, on, true, float(opts.get("energy", 1.15)),
        float(opts.get("range", 5.0)))
    b["node"].rotation.x = PI
    b["node"].position = Vector3(0, -drop - 0.054 + 0.015, 0)
    root.add_child(b["node"])
    # 玻璃球罩（开口的，能看见里面的灯丝）
    var globe_mat := (M.surface("glass", {"tint": Color(0.88, 0.90, 0.86), "clarity": 0.14}) \
        as StandardMaterial3D).duplicate() as StandardMaterial3D
    globe_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    var globe := SphereMesh.new()
    globe.radius = 0.115
    globe.height = 0.150
    globe.radial_segments = 12
    globe.rings = 7
    globe.is_hemisphere = false
    root.add_child(G.node(globe, globe_mat, Vector3(0, -drop - 0.105, 0), Vector3.ZERO,
        Vector3(1, 1.18, 1)))
    return root


## 壁灯：瓷底托 + 半开罩 + 洗墙光（光心往前挪一点，才不会把墙面照成一片死白）
static func lamp_sconce(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var kelvin := float(opts.get("kelvin", 2800.0))
    var on := bool(opts.get("on", true))
    var wood_mat := M.surface("veneer", {"tone": Color(0.30, 0.20, 0.13), "seed": 111})
    root.add_child(G.node(G.mesh_box(Vector3(0.15, 0.22, 0.022)), wood_mat, Vector3(0, 0, -0.011)))
    # 瓷灯座朝外
    var socket := PackedVector2Array()
    socket.append(Vector2(0.0, 0.0))
    socket.append(Vector2(0.028, 0.0))
    socket.append(Vector2(0.030, 0.020))
    socket.append(Vector2(0.020, 0.040))
    socket.append(Vector2(0.0, 0.044))
    var sc := G.lathe(socket, 12, M.surface("ceramic", {"color": PORCELAIN, "seed": 112}))
    sc.rotation.x = PI * 0.5
    sc.position = Vector3(0, 0.0, 0.010)
    root.add_child(sc)
    var b := bulb_node(0.024, kelvin, on, true, float(opts.get("energy", 0.72)),
        float(opts.get("range", 3.4)))
    var bn: Node3D = b["node"]
    bn.rotation.x = -PI * 0.5
    bn.position = Vector3(0, 0.0, 0.052)
    root.add_child(bn)
    if bn.get_node_or_null("Light") != null:
        (bn.get_node("Light") as OmniLight3D).position = Vector3(0, 0.0, 0.05)
    # 半罩：三段弯板
    var shade_mat := (M.surface("shade", {"color": Color(0.82, 0.76, 0.62), "seed": 113,
        "glow": Tex.kelvin_to_rgb(kelvin)}) as StandardMaterial3D).duplicate() as StandardMaterial3D
    for i in 3:
        var a := -0.5 + float(i)
        root.add_child(G.node(G.mesh_box(Vector3(0.13, 0.012, 0.055)), shade_mat,
            Vector3(0, sin(a * 0.9) * 0.09 + 0.02, cos(a * 0.9) * 0.075 + 0.03),
            Vector3(-a * 0.9, 0, 0)))
    return root


## 落地灯：重底盘 + 细杆 + 斜罩。阅读角那盏。
static func lamp_floor(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var kelvin := float(opts.get("kelvin", 2800.0))
    var on := bool(opts.get("on", true))
    var base := PackedVector2Array()
    base.append(Vector2(0.0, 0.0))
    base.append(Vector2(0.140, 0.0))
    base.append(Vector2(0.145, 0.010))
    base.append(Vector2(0.100, 0.022))
    base.append(Vector2(0.026, 0.030))
    base.append(Vector2(0.016, 0.05))
    base.append(Vector2(0.0, 0.055))
    root.add_child(G.lathe(base, 18, M.surface("metal", {"color": Color(0.34, 0.33, 0.32), "seed": 121})))
    root.add_child(G.node(G.mesh_cyl(0.0115, 1.20, 10),
        M.surface("metal", {"color": Color(0.42, 0.41, 0.40), "seed": 122}), Vector3(0, 0.65, 0)))
    # 杆上的调节旋钮
    root.add_child(G.node(G.mesh_cyl(0.022, 0.03, 10),
        M.surface("metal", {"color": BRASS, "seed": 123}), Vector3(0.018, 1.06, 0),
        Vector3(0, 0, PI * 0.5)))
    var head := Node3D.new()
    head.position = Vector3(0.06, 1.32, 0)
    head.rotation.z = -0.32
    root.add_child(head)
    var shade_mat := (M.surface("shade", {"color": Color(0.30, 0.34, 0.30), "seed": 124,
        "glow": Tex.kelvin_to_rgb(kelvin)}) as StandardMaterial3D).duplicate() as StandardMaterial3D
    var shade := CylinderMesh.new()
    shade.top_radius = 0.085
    shade.bottom_radius = 0.150
    shade.height = 0.175
    shade.radial_segments = 20
    shade.cap_top = false
    shade.cap_bottom = false
    head.add_child(G.node(shade, shade_mat, Vector3(0, -0.02, 0)))
    var b := bulb_node(0.024, kelvin, on, true, float(opts.get("energy", 0.90)),
        float(opts.get("range", 3.8)))
    b["node"].position = Vector3(0, -0.06, 0)
    head.add_child(b["node"])
    var fx: Node = b["fx"]
    fx.shade = head.get_children()[0]
    # 朝下的柔光：这盏要真的把光打到地板上（第二盏灯，只在落地灯上给）
    var spot := SpotLight3D.new()
    spot.name = "DownSpot"
    spot.light_color = Tex.kelvin_to_rgb(kelvin)
    spot.light_energy = 1.05 if on else 0.0
    spot.spot_range = 4.2
    spot.spot_angle = degrees_to_rad_safe(38.0)
    spot.shadow_enabled = false
    spot.add_to_group("villa_lights")
    head.add_child(spot)
    return root


## 荧光灯管：地下室／车库／库房。启动那两下闪是这盏灯的签名。
static func tube_fluorescent(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var on := bool(opts.get("on", true))
    var steel := M.surface("metal", {"color": Color(0.52, 0.53, 0.55), "seed": 131})
    root.add_child(G.node(G.mesh_box(Vector3(1.22, 0.075, 0.14)), steel, Vector3(0, -0.038, 0)))
    # 反光罩：三片斜板
    var refl := M.surface("solid", {"color": Color(0.78, 0.79, 0.80), "rough": 0.45})
    root.add_child(G.node(G.mesh_box(Vector3(1.18, 0.014, 0.20)), refl, Vector3(0, -0.085, 0.01),
        Vector3(-0.30, 0, 0)))
    var tube_mat := (M.surface("emissive", {"color": Color(0.86, 0.95, 0.92), "energy": 3.0}) \
        as StandardMaterial3D).duplicate() as StandardMaterial3D
    var tubes: Array[MeshInstance3D] = []
    for zz in [-0.045, 0.045]:
        var t := G.node(G.mesh_cyl(0.026, 1.10, 12), tube_mat, Vector3(0, -0.115, zz),
            Vector3(0, 0, PI * 0.5))
        root.add_child(t)
        tubes.append(t)
        # 两端的塑料灯头
        for xx in [-0.565, 0.565]:
            root.add_child(G.node(G.mesh_cyl(0.030, 0.05, 10),
                M.surface("solid", {"color": Color(0.20, 0.20, 0.21), "rough": 0.7}),
                Vector3(xx, -0.115, zz), Vector3(0, 0, PI * 0.5)))
    # 吊链
    for xx in [-0.42, 0.42]:
        root.add_child(G.sweep(PackedVector3Array([Vector3(xx, 0, 0), Vector3(xx, -0.038, 0)]),
            0.006, steel, Vector3.ZERO, false, 5))
    var light := OmniLight3D.new()
    light.name = "Light"
    # 荧光灯偏绿一点（2700K 白炽 vs 4100K 冷白，色温换算后再压一丝绿）
    var c := Tex.kelvin_to_rgb(4100.0)
    light.light_color = Color(c.r, minf(1.0, c.g * 1.06), c.b * 0.94)
    light.light_energy = float(opts.get("energy", 1.55)) if on else 0.0
    light.omni_range = float(opts.get("range", 6.2))
    light.shadow_enabled = false
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, -0.15, 0)
    var fx := Fx.new()
    fx.name = "LampFx"
    fx.light = light
    fx.filament = tubes[0]
    fx.base_energy = float(opts.get("energy", 1.55))
    fx.base_filament = 3.0
    fx.mode = Fx.Mode.FLUORESCENT
    fx.on = on
    root.add_child(fx)
    return root


## 角度制转弧度：这台 4.7 没有 degrees_to_rad()（实测 parse error），别写错。
static func degrees_to_rad_safe(deg: float) -> float:
    return deg * 0.0174532925199433
