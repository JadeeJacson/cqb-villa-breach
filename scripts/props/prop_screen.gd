extends RefCounted
## 屏幕类成品：平板电视（带底座 / 壁挂）。
##
## 一台"在放"的电视由四层构成：
##   机身（圆角塑料壳，背面有散热栅）→  bezel 内凹（屏幕比边框低 3mm，斜看得到台阶阴影）
##   → 屏幕（unshaded 的换帧材质，画面内容由 props_tex.tv_frame 生成）
##   → 屏幕前方一盏冷色 OmniLight，能量按**这一帧的平均亮度**走（prop_tv_fx.gd）。
## 待机制：电视是这游戏里最便宜的"有人在"信号 —— 光会在房间里跳，声音留给音效层。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Fx = preload("res://scripts/props/prop_tv_fx.gd")

const PLASTIC := Color(0.11, 0.11, 0.12)
const BEZEL := Color(0.16, 0.16, 0.17)


static func tv_flat(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.12))
    var h := float(opts.get("h", 0.66))
    var t := 0.045
    var plastic := M.surface("solid", {"color": PLASTIC, "rough": 0.55})
    var bezel_mat := M.surface("solid", {"color": BEZEL, "rough": 0.42})

    # 底座：一块扁椭圆 + 一段脖子
    root.add_child(G.node(G.mesh_box(Vector3(0.42, 0.016, 0.22)), plastic, Vector3(0, 0.008, 0)))
    root.add_child(G.node(G.mesh_box(Vector3(0.16, 0.085, 0.05)), plastic, Vector3(0, 0.05, 0)))
    var cy := 0.093 + h * 0.5

    var body := G.rounded_box(Vector3(w, h, t), 5.0, plastic, Vector3(0, cy, 0), 10)
    root.add_child(body)
    # 背面的散热栅：5 条浅槽
    var grill := M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.8})
    for i in 5:
        root.add_child(G.node(G.mesh_box(Vector3(w * 0.55, 0.012, 0.006)), grill,
            Vector3(0, cy - h * 0.30 + float(i) * h * 0.15, -t * 0.5 - 0.001)))

    _screen(root, w, h, t, cy, bezel_mat, opts)
    return root


static func tv_wall(opts: Dictionary) -> Node3D:
    var root := Node3D.new()
    var w := float(opts.get("w", 1.22))
    var h := float(opts.get("h", 0.70))
    var t := 0.035
    var plastic := M.surface("solid", {"color": PLASTIC, "rough": 0.55})
    # 壁挂支架 + 一段露出来的线材（贴墙那侧）
    root.add_child(G.node(G.mesh_box(Vector3(0.26, 0.16, 0.02)),
        M.surface("solid", {"color": Color(0.2, 0.2, 0.21), "rough": 0.6}), Vector3(0, 0, -t * 0.5 - 0.01)))
    var wire := G.sweep(PackedVector3Array([Vector3(0.10, -0.05, -t * 0.5 - 0.02),
        Vector3(0.16, -0.22, -t * 0.5 - 0.05), Vector3(0.05, -0.42, -t * 0.5 - 0.02)]),
        0.006, M.surface("solid", {"color": Color(0.08, 0.08, 0.09), "rough": 0.7}),
        Vector3.ZERO, false, 5)
    root.add_child(wire)
    root.add_child(G.rounded_box(Vector3(w, h, t), 6.0, plastic, Vector3.ZERO, 10))
    _screen(root, w, h, t, 0.0,
        M.surface("solid", {"color": BEZEL, "rough": 0.42}), opts)
    return root


## 屏幕本体：内凹的边框 + 换帧的屏 + standby 红点 + 屏幕光 + 行为件
static func _screen(root: Node3D, w: float, h: float, t: float, cy: float,
        bezel_mat: Material, opts: Dictionary) -> void:
    var sw := w - 0.045
    var sh := h - 0.045
    # 边框：一圈比屏幕大一圈的深色框，屏幕压在它前面 1mm
    root.add_child(G.node(G.mesh_box(Vector3(sw + 0.02, sh + 0.02, 0.008)), bezel_mat,
        Vector3(0, cy, t * 0.5 - 0.002)))
    var display_emission:=float(opts.get("screen_energy",1.15))
    var screen_mat := M.surface("screen", {"channel": String(opts.get("channel", "news")),
        "phase": 0, "size": 128, "energy": display_emission})
    var screen_mi := G.node(G.mesh_quad(sw, sh, true), screen_mat,
        Vector3(0, cy, t * 0.5 + 0.006))
    root.add_child(screen_mi)

    # standby 红点：关机时才看得见
    var standby := G.node(G.mesh_sphere(0.006, 6),
        M.surface("emissive", {"color": Color(0.9, 0.12, 0.08), "energy": 2.2}),
        Vector3(w * 0.5 - 0.05, cy - h * 0.5 + 0.035, t * 0.5 + 0.004))
    standby.visible = String(opts.get("channel", "news")) == "off"
    root.add_child(standby)

    var light := OmniLight3D.new()
    light.name = "ScreenLight"
    light.light_color = Color(0.78, 0.86, 1.0)      # 屏幕光偏冷，跟白炽灯拉开
    light.omni_range = float(opts.get("range", 4.6))
    light.shadow_enabled = false
    light.light_specular = 0.5
    light.light_energy = float(opts.get("screen_light", 0.62))
    light.add_to_group("villa_lights")
    root.add_child(light)
    light.position = Vector3(0, cy, t * 0.5 + 0.30)

    var fx := Fx.new()
    fx.name = "TvFx"
    fx.screen_mi = screen_mi
    fx.light = light
    fx.standby = standby
    fx.channel = String(opts.get("channel", "news"))
    fx.display_emission = display_emission
    fx.base_energy = float(opts.get("screen_light", 0.62))
    fx.size = 128
    root.add_child(fx)


## 换台入口（实验场按键、回归断言都走这里，不去翻节点树）
static func tv_fx(n: Node) -> Node:
    return _find_fx(n, "TvFx")


static func lamp_fx(n: Node) -> Node:
    return _find_fx(n, "LampFx")


static func _find_fx(n: Node, target: String) -> Node:
    if n.name == target:
        return n
    for c in n.get_children():
        var r := _find_fx(c, target)
        if r != null:
            return r
    return null
