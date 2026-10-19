extends Node3D
## Renderer evidence frames for M1 (grey-box structure). Not FPS / final-lighting certification.
const Builder = preload("res://scripts/world/villa_full_builder.gd")
var cam: Camera3D
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var output := OS.get_environment("M1_SHOT_DIR")
    if output.is_empty():
        output = "user://villa-m1-shots"
    DirAccess.make_dir_recursive_absolute(output)
    print("[M1-SHOT] building")
    var sample: Dictionary = Builder.create(self)
    print("[M1-SHOT] built ", sample.ok)
    if not sample.ok:
        push_error(sample.error)
        get_tree().quit(1)
        return
    for door in sample.doors.values():
        door.restore_to(door.global_position, Door.FULL_ANGLE, 1)
    if OS.get_environment("M1_SHOT_OMNI") != "1":
        for l in sample.lights:
            l.visible = false
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.62, 0.74, 0.88)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.78, 0.8, 0.84)
    env.ambient_light_energy = 0.45
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
    sun.light_energy = 0.85
    sun.shadow_enabled = OS.get_environment("M1_SHOT_SUN_SHADOW") == "1"
    add_child(sun)
    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(120.0, 120.0)
    ground.mesh = plane
    var gmat := StandardMaterial3D.new()
    gmat.albedo_color = Color(0.36, 0.42, 0.3)
    ground.material_override = gmat
    ground.position = Vector3(0.0, -0.03, 0.0)
    add_child(ground)  # presentation-only ground, not part of the level spec
    var only := OS.get_environment("M1_SHOT_ONLY")
    cam = Camera3D.new()
    cam.fov = 75.0
    cam.far = 200.0
    cam.environment = env
    add_child(cam)
    cam.make_current()
    var shots := [
        ["01_front_exterior", Vector3(-6.5, 1.7, 14.5), Vector3(-1.0, 2.5, 6.0)],
        ["02_entry_to_living", Vector3(-2.0, 1.62, 9.6), Vector3(-2.3, 1.4, 3.0)],
        ["03_living_north_door", Vector3(-4.5, 1.62, 3.5), Vector3(-1.1, 1.2, -3.0)],
        ["04_west_hall_1f", Vector3(-1.1, 1.62, -3.6), Vector3(-1.1, 1.3, -10.5)],
        ["05_study", Vector3(-2.9, 1.62, -8.5), Vector3(-7.5, 1.2, -9.5)],
        ["06_courtyard", Vector3(-7.4, 1.62, -3.4), Vector3(-2.6, 1.2, -5.0)],
        ["07_west_yard", Vector3(-9.5, 1.62, -3.6), Vector3(-9.5, 1.2, -15.5)],
        ["08_stair_up", Vector3(7.5, 1.7, 7.4), Vector3(7.5, 3.6, -2.5)],
        ["09_upper_gallery_west", Vector3(5.6, 5.02, -3.9), Vector3(-1.5, 4.5, -3.9)],
        ["10_upper_west_hall", Vector3(-1.1, 5.02, -3.4), Vector3(-1.1, 4.6, -10.2)],
        ["11_master", Vector3(-0.6, 5.02, -2.2), Vector3(-7.0, 4.3, 1.5)],
        ["12_lounge_terrace", Vector3(1.0, 5.02, -2.2), Vector3(3.5, 4.4, 7.5)],
        ["13_north_bedroom", Vector3(5.3, 5.02, -5.6), Vector3(2.5, 4.2, -10.2)],
        ["14_terrace_view", Vector3(5.2, 5.0, 7.4), Vector3(-1.0, 4.0, 4.5)],
        ["15_aerial_sw", Vector3(-15.0, 13.0, 13.0), Vector3(-1.0, 2.0, -4.0)],
        ["16_aerial_ne", Vector3(13.0, 13.0, -19.0), Vector3(-1.0, 2.0, -4.0)],
    ]
    for _warm in 2:
        await get_tree().process_frame
        print("[M1-SHOT] warm frame ", Time.get_ticks_msec())
    for s in shots:
        if not only.is_empty() and not (s[0] in only.split(",")):
            continue
        cam.global_position = s[1]
        cam.look_at(s[2], Vector3.UP)
        for _f in 1:
            await get_tree().process_frame
        await RenderingServer.frame_post_draw
        get_viewport().get_texture().get_image().save_png(output + "/" + s[0] + ".png")
        print("[M1-SHOT] ", s[0], " ", Time.get_ticks_msec())
    get_tree().quit(0)
