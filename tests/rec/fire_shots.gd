extends Node3D
## 开火表现出图（沙箱软件渲染，只看构图/形状/位置）：视图侧枪口焰、拉机柄位移。
## 环境变量：TAG  ADS(0..1)  TS="0,0.02,0.04"（距开火秒数）  SIDE=1（附加侧视）  FOV
## 输出 /data/rec/fire/<tag>_<序号>.png（第一人称）与 <tag>_s<序号>.png（侧视）

const MuzzleFx := preload("res://scripts/fps/fx/fps_muzzle_fx.gd")
const Bolt := preload("res://scripts/fps/motion/fps_bolt_cycle.gd")

func _env(k: String, d: String) -> String:
    return OS.get_environment(k) if OS.has_environment(k) else d

func _ready() -> void:
    var env := WorldEnvironment.new(); var e := Environment.new()
    e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.22, 0.24, 0.28)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.5, 0.5, 0.5)
    env.environment = e; add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.light_energy = 0.6; add_child(sun)
    var main := Camera3D.new(); main.fov = 70; add_child(main)
    var v = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
    v.automatic = false; v.camera = main
    add_child(v)
    var cam := Camera3D.new(); cam.near = 0.01; add_child(cam); cam.make_current()
    var muzzle := v.weapon.find_child("WPN_Muzzle", true, false) as Node3D
    var fx := MuzzleFx.new(); muzzle.add_child(fx); fx.setup(1)
    if _env("SUPP", "") == "1":   # 装消音器：模型 + 无火光
        var Dir = load("res://scripts/fps/fps_director.gd")
        muzzle.add_child(Dir.make_suppressor(1))
        fx.suppressed = true
        fx.position = Vector3(0, 0, -Dir.SUPPRESSOR_LEN)
    var bolt := v.weapon.find_child("WPN_ChargeHandle", true, false) as Node3D
    var rest := bolt.position
    var tag := _env("TAG", "f")
    var ads := float(_env("ADS", "0"))
    var ts: PackedStringArray = _env("TS", "0,0.02,0.04").split(",")
    var i := 0
    for s in ts:
        var t := float(s)
        v.sample(ads)
        for k in 3: await get_tree().process_frame
        fx.reset(); fx.fire(Vector2(0.3, 0.2), ads); fx.tick(t)
        bolt.position = rest + Vector3(0, 0, Bolt.offset(t))
        cam.fov = float(_env("FOV", "70")); cam.global_transform = main.global_transform
        for k in 3: await get_tree().process_frame
        get_viewport().get_texture().get_image().save_png("/data/rec/fire/%s_%02d.png" % [tag, i])
        if _env("SIDE", "") != "":
            var tt := Transform3D(Basis.IDENTITY, Vector3(0.85, -0.2, -0.1))
            tt = tt.looking_at(Vector3(0.1, -0.3, -0.3), Vector3.UP)
            cam.fov = 45.0; cam.global_transform = tt
            for k in 3: await get_tree().process_frame
            get_viewport().get_texture().get_image().save_png("/data/rec/fire/%s_s%02d.png" % [tag, i])
        i += 1
    get_tree().quit()
