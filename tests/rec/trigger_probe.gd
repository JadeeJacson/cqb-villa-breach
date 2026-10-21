extends Node3D
## 【实验】扳机手指特写：trigger_pull 0 / 1 各一张（右手，右侧与上方两个机位）。OUT 默认 /data/rec/trig
var view
var cam: Camera3D
func _ready() -> void:
    var env := WorldEnvironment.new(); var e := Environment.new()
    e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.46, 0.52, 0.6)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.7, 0.7, 0.7)
    env.environment = e; add_child(env)
    var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.light_energy = 0.9; add_child(sun)
    cam = Camera3D.new(); cam.fov = 40; cam.near = 0.01; add_child(cam); cam.make_current()
    view = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
    view.automatic = false; view.camera = cam
    add_child(view)
    var out := "/data/rec/trig"
    DirAccess.make_dir_recursive_absolute(out)
    await get_tree().process_frame
    var w: Node3D = view.weapon
    var grip: Vector3 = w.global_transform * Vector3.ZERO
    for tp in [0.0, 1.0]:
        view.trigger_pull = tp
        view.sample(0.0)
        var g: Vector3 = view.Asset.find_named(w, "WPN_Grip_R").global_position
        for name in ["right", "top"]:
            var off := Vector3(0.28, 0.02, 0.05) if name == "right" else Vector3(0.05, 0.30, 0.05)
            cam.global_position = g + w.global_basis * off
            cam.look_at(g + w.global_basis * Vector3(0, 0.02, -0.03), Vector3.UP)
            for k in 3: await get_tree().process_frame
            get_viewport().get_texture().get_image().save_png("%s/t%d_%s.png" % [out, int(tp), name])
    get_tree().quit()
