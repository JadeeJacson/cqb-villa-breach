extends Node3D
## 独立血迹观察场，不替换F5或人物V2；生产Player/Enemy/Weapon。
var player: Player
var enemies: Array[Enemy] = []
var door: Door
var capture_path := ""
var camera: Camera3D
var info: Label
func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--blood-capture="):
            capture_path = arg.trim_prefix("--blood-capture=")
    process_mode = Node.PROCESS_MODE_ALWAYS
    build()
    if not capture_path.is_empty():
        capture.call_deferred()
func body(pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
    var b := StaticBody3D.new()
    b.position = pos
    var shape := CollisionShape3D.new()
    var form := BoxShape3D.new()
    form.size = size
    shape.shape = form
    b.add_child(shape)
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    mesh.material_override = Effects.mat(color, Color.BLACK, 0.85)
    b.add_child(mesh)
    add_child(b)
    return b
func build() -> void:
    Effects.level_root = self
    body(Vector3(0, -0.12, 0), Vector3(12, 0.24, 12), Color(0.33, 0.30, 0.26))
    body(Vector3(-1.3, 1.5, -1.8), Vector3(9.4, 3, 0.12), Color(0.69, 0.65, 0.56))
    body(Vector3(5.25, 1.5, -1.8), Vector3(1.5, 3, 0.12), Color(0.69, 0.65, 0.56))
    door = Door.create(self, Vector3(3.45, 0, -1.8), 1.0, 0.0)
    for i in 4:
        body(Vector3(-4.5, 0.08 + i * 0.16, 1.5 - i * 0.5), Vector3(1, 0.16, 0.5), Color(0.45, 0.44, 0.42))
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color(0.09, 0.1, 0.12)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.72, 0.77, 0.87)
    e.ambient_light_energy = 0.45
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.environment = e
    add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55, -25, 0)
    light.light_energy = 1.3
    light.shadow_enabled = true
    add_child(light)
    var fill := OmniLight3D.new()
    fill.position = Vector3(0, 2.7, 1)
    fill.omni_range = 8
    fill.light_energy = 1.0
    add_child(fill)
    for x in [-2.0, 0.0, 2.0]:
        var enemy := Enemy.new()
        enemy.position = Vector3(x, 0, -0.55)
        add_child(enemy)
        enemy.set_physics_process(false)
        enemies.append(enemy)
    player = Player.new()
    player.position = Vector3(0, 0, 3.5)
    add_child(player)
    var canvas := CanvasLayer.new()
    add_child(canvas)
    info = Label.new()
    info.text = "血迹观察场 | WASD / 鼠标 / 左键 / T手电 / F门 | B血量 / R重置 / Esc鼠标"
    info.position = Vector2(20, 18)
    info.add_theme_font_size_override("font_size", 18)
    canvas.add_child(info)
    if capture_path.is_empty():
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    else:
        player.set_process(false)
        player.set_physics_process(false)
        for node in player.weapon_mgr.vm.get_children():
            if node is CanvasLayer:
                node.visible = false
        camera = Camera3D.new()
        add_child(camera)
        camera.current = true
func _unhandled_input(event: InputEvent) -> void:
    if not capture_path.is_empty():
        return
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_B:
            GameState.cycle_blood()
            info.text = "血迹：" + GameState.BLOOD_NAMES[GameState.blood_level] + " | B切换 / R重置 / Esc鼠标"
        elif event.keycode == KEY_R:
            get_tree().reload_current_scene()
        elif event.keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
func shot(enemy: Enemy, damage: float) -> void:
    var weapon: Weapon = player.weapon_mgr.weapons[0]
    var old := weapon.data
    weapon.data = WeaponData.make_rifle()
    weapon.data.damage = damage
    weapon._blood_shot_id = Effects.next_blood_shot()
    var start := enemy.global_position + Vector3(0, 1.29, 2.5)
    weapon._fire_bullet(start, Vector3.FORWARD, start)
    weapon.data = old
func view(pos: Vector3, target: Vector3) -> void:
    camera.global_position = pos
    camera.look_at(target)
func snap(label: String) -> void:
    await RenderingServer.frame_post_draw
    var error := get_viewport().get_texture().get_image().save_png(capture_path.path_join(label + ".png"))
    print("[BLOOD-CAPTURE] %s error=%d" % [label, error])
func capture() -> void:
    GameState.blood_level = 2
    DirAccess.make_dir_recursive_absolute(capture_path)
    await get_tree().physics_frame
    await get_tree().physics_frame
    view(Vector3(0, 2.2, 3.8), Vector3(0, 0.9, -0.8))
    shot(enemies[0], 1000)
    shot(enemies[1], 1000)
    await get_tree().create_timer(0.65).timeout
    await snap("01-pool-start")
    await get_tree().create_timer(8.0).timeout
    await snap("02-pool-grown")
    view(Vector3(-2.1, 1.5, 1.5), Vector3(-2, 0, 0.65))
    enemies[0]._visual.visible = false
    await snap("10-pool-position-diagnostic")
    enemies[0]._visual.visible = true
    view(Vector3(-1.7, 1.35, -0.5), Vector3(-2, 1.29, -1.74))
    await snap("03-wall-close")
    Effects.blood(Vector3(3.94, 1.2, -0.5), Vector3.FORWARD)
    view(Vector3(3.95, 1.35, -0.4), Vector3(3.95, 1.2, -1.8))
    await get_tree().create_timer(0.3).timeout
    await snap("04-door-front")
    door.restore_to(door.global_position, PI * 0.4, 1.0)
    view(Vector3(5.2, 1.4, -0.5), door.to_global(Vector3(0.5, 1.2, 0)))
    await snap("05-door-open")
    view(door.to_global(Vector3(0.5, 1.3, -1.2)), door.to_global(Vector3(0.5, 1.2, 0)))
    await snap("06-door-back")
    var system := Effects.blood_system()
    system.death_pool(Vector3(-4.5, 0.72, 0.02))
    system._process(9.0)
    view(Vector3(-3.0, 1.8, 1.7), Vector3(-4.5, 0.35, 0.6))
    await snap("07-stair-edge")
    view(Vector3(1, 1.3, 0.6), Vector3(2, 1.2, -0.5))
    shot(enemies[2], 1.0)
    # 冻结特效在45ms诊断时刻；软件渲染无法保证实时帧率，不冒称实时录像。
    system.set_process(false)
    system._process(0.045)
    await snap("08-hit-spray")
    system.set_process(true)
    var menu := PauseMenu.new()
    add_child(menu)
    menu.visible = true
    get_tree().paused = true
    await get_tree().process_frame
    await snap("09-pause-settings")
    get_tree().paused = false
    Effects.set_blood_level(0)
    print("[BLOOD-LAB] complete")
    get_tree().quit(0)
