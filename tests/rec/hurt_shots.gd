extends Node3D
## 受击画面出图（沙箱软件渲染，只看构图/形态）：AK 视图帧当背景，叠 fps_hurt_fx 的各种状态。
## 环境变量：TAG  只跑某几个状态 ONLY="a,b"
## 输出 /data/rec/hurt/<tag>_<名字>.png

const HurtFx := preload("res://scripts/fps/fx/fps_hurt_fx.gd")

func _env(k: String, d: String) -> String:
    return OS.get_environment(k) if OS.has_environment(k) else d

func _ready() -> void:
    var env := WorldEnvironment.new(); var e := Environment.new()
    e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.34, 0.38, 0.44)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.6, 0.6, 0.6)
    env.environment = e; add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.light_energy = 0.8; add_child(sun)
    # 背景里放几块“墙/地”让去色、暗角有东西可看
    var floor_mesh := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(30, 30); floor_mesh.mesh = pm
    var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.45, 0.4, 0.3); floor_mesh.material_override = fm
    floor_mesh.position = Vector3(0, -1.6, 0); add_child(floor_mesh)
    for i in 3:
        var wall := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(2.4, 3.0, 0.2); wall.mesh = bm
        var wm := StandardMaterial3D.new(); wm.albedo_color = [Color(0.7, 0.62, 0.5), Color(0.45, 0.55, 0.65), Color(0.6, 0.6, 0.6)][i]
        wall.material_override = wm; wall.position = Vector3(-3.0 + i * 3.0, 0, -7); add_child(wall)
    var main := Camera3D.new(); main.fov = 70; main.near = 0.02; add_child(main)
    var v = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
    v.automatic = false; v.camera = main
    add_child(v)
    var fx := HurtFx.new(); fx.audio_enabled = false; add_child(fx)
    await get_tree().process_frame
    # [名字, ads, hp比例, 伤害, 方向(右,前), 推进秒数, 是否死亡]
    var states := [
        ["a_none", 0.0, 1.0, 0.0, Vector2.ZERO, 0.0, false],
        ["b_hit_right20", 0.0, 0.8, 20.0, Vector2(1, 0), 0.05, false],
        ["c_hit_front40", 0.0, 0.6, 40.0, Vector2(0, 1), 0.05, false],
        ["d_hit_back40_late", 0.0, 0.6, 40.0, Vector2(0, -1), 0.5, false],
        ["e_low33", 0.0, 0.33, 0.0, Vector2.ZERO, 1.5, false],
        ["f_low15", 0.0, 0.15, 0.0, Vector2.ZERO, 1.5, false],
        ["g_dead", 0.0, 0.0, 0.0, Vector2.ZERO, 0.5, true],
        ["h_ads_low20", 1.0, 0.20, 0.0, Vector2.ZERO, 1.5, false],
    ]
    var only := _env("ONLY", "")
    var tag := _env("TAG", "h")
    for st in states:
        if only != "" and not (st[0] in only.split(",")):
            continue
        var m = fx.model
        m.set_dead(false)
        fx.tick(5.0, 1.0)  # 复位
        fx.model = preload("res://scripts/fps/fx/fps_hurt_model.gd").new()
        v.sample(float(st[1]))
        fx.max_hp = 100.0
        if st[6]:
            fx.set_dead(true)
        if float(st[3]) > 0.0:
            fx.on_damage(float(st[3]), st[4])
        var t := float(st[5])
        var hp := float(st[2]) * 100.0
        var steps := int(ceil(t / 0.016))
        if steps == 0:
            fx.tick(0.016, hp)
        for k in steps:
            fx.tick(t / steps, hp)
        for k in 3: await get_tree().process_frame
        get_viewport().get_texture().get_image().save_png("/data/rec/hurt/%s_%s.png" % [tag, st[0]])
    get_tree().quit()
