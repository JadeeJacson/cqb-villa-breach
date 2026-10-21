extends Node3D
## 手部动作逐帧出图（沙箱软件渲染，只看构图/穿模/运动）。环境变量：
##   ACT=7|8|9（投掷/互动/检视）  PS="0,0.1,..."（进度列表）  TAG  ADS(0..1)  FOV  SIDE=1（附加侧视）
## 输出 /data/rec/act/<tag>_<序号>.png（fp）和 <tag>_s<序号>.png（侧视）

func _env(k: String, d: String) -> String:
    return OS.get_environment(k) if OS.has_environment(k) else d

func _ready() -> void:
    var env := WorldEnvironment.new(); var e := Environment.new()
    e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.5, 0.55, 0.62)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.6, 0.6, 0.6)
    env.environment = e; add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); add_child(sun)
    var sun2 := DirectionalLight3D.new(); sun2.rotation_degrees = Vector3(-30, 200, 0); sun2.light_energy = 0.5; add_child(sun2)
    var main := Camera3D.new(); main.fov = 70; add_child(main)
    var v = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
    v.automatic = false; v.camera = main
    add_child(v)
    var cam := Camera3D.new(); cam.near = 0.01; add_child(cam); cam.make_current()
    var tag := _env("TAG", "a")
    var act := int(_env("ACT", "7"))
    var ads := float(_env("ADS", "0"))
    var ps: PackedStringArray = _env("PS", "0,0.1,0.18,0.28,0.353,0.5,0.72,1").split(",")
    v.prop_kind = _env("KIND", "frag")
    var i := 0
    for s in ps:
        v.hand_action = {"a": act, "p": float(s)}
        v.sample(ads)
        for k in 4: await get_tree().process_frame
        cam.fov = float(_env("FOV", "70")); cam.global_transform = main.global_transform
        for k in 2: await get_tree().process_frame
        get_viewport().get_texture().get_image().save_png("/data/rec/act/%s_%02d.png" % [tag, i])
        if _env("SIDE", "") != "":
            var t := Transform3D(Basis.IDENTITY, Vector3(0.85, -0.2, -0.1))
            t = t.looking_at(Vector3(0.1, -0.3, -0.3), Vector3.UP)
            cam.fov = 45.0; cam.global_transform = t
            for k in 3: await get_tree().process_frame
            get_viewport().get_texture().get_image().save_png("/data/rec/act/%s_s%02d.png" % [tag, i])
        i += 1
    get_tree().quit()
