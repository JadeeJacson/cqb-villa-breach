extends Node3D
## Uses the real Player -> WeaponManager -> Weapon -> M870 adapter path.
## No separate fake shooting or ammo implementation. No production entry change.
var actor: Player
var status: Label
var capture_dir := ""
var capture_scope := false

func _box(at: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.position = at
    body.collision_layer = 1
    add_child(body)
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.8
    mesh.material_override = material
    body.add_child(mesh)
    var shape := CollisionShape3D.new()
    var collision := BoxShape3D.new()
    collision.size = size
    shape.shape = collision
    body.add_child(shape)

func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--m870-capture="): capture_dir = arg.trim_prefix("--m870-capture=")
        if arg == "--m870-scope": capture_scope = true
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color(0.11, 0.13, 0.16)
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
    environment.environment.ambient_light_energy = 0.45
    add_child(environment)
    _box(Vector3(0, -0.25, -3), Vector3(14, 0.5, 18), Color(0.22, 0.25, 0.29))
    _box(Vector3(0, 2, -8), Vector3(14, 4, 0.2), Color(0.30, 0.33, 0.37))
    for x in [-2.0, 0.0, 2.0]:
        _box(Vector3(x, 1.4, -5.0), Vector3(0.6, 1.0, 0.12), Color(0.52, 0.40, 0.26))
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-40, -25, 0)
    key.light_energy = 1.6
    add_child(key)
    # One actual room light, shared by the real VM bridge; no weapon-only fill.
    var room := OmniLight3D.new()
    room.position = Vector3(-2.5, 3.5, 2)
    room.omni_range = 12
    room.light_energy = 2.5
    add_child(room)
    var previous_optic := GameState.optic
    if capture_scope: GameState.optic = WeaponData.OPTIC_SCOPE
    actor = Player.new()
    actor.position = Vector3(0, 0, 2)
    add_child(actor)
    GameState.optic = previous_optic
    actor.weapon_mgr._commit_switch(1)
    Effects.level_root = self
    var canvas := CanvasLayer.new()
    canvas.layer = 10
    add_child(canvas)
    status = Label.new()
    status.position = Vector2(24, 18)
    status.add_theme_font_size_override("font_size", 20)
    canvas.add_child(status)
    status.text = "M870 / PRODUCER MODEL\nLMB fire | RMB aim | R reload | 1/2/3 switch | WASD move | Esc exit\nLegacy shotgun view / no skinned hands / existing ammo rules"
    if capture_dir.is_empty():
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    else:
        _capture.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        get_tree().quit()

func _save(label: String) -> void:
    status.text = "M870 / " + label.to_upper() + "\nActual Player + Weapon + overlay camera / Godot 4.7.2\nLinux software rendering; not Windows/GPU performance acceptance"
    if actor.weapon_mgr.current()._m870.optic != null:
        actor.weapon_mgr.current()._m870.optic.update_optic()
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var image := get_viewport().get_texture().get_image()
    var path := capture_dir.path_join(label + ".png")
    var result := image.save_png(path)
    if result != OK:
        push_error("M870 capture failed " + path)
        get_tree().quit(1)
        return
    print("M870_CAPTURE ", path)

func _capture() -> void:
    DirAccess.make_dir_recursive_absolute(capture_dir)
    actor.set_process(false)
    actor.set_physics_process(false)
    actor.set_process_unhandled_input(false)
    var wm := actor.weapon_mgr
    wm.set_process(false)
    wm.set_process_unhandled_input(false)
    wm.vm.set_process(false)
    if wm.director != null: wm.director.set_process(false)
    for tween in get_tree().get_processed_tweens(): tween.kill()
    var gun := wm.current()
    for i in 120: gun.update(1.0 / 60.0, 0.0, true)
    wm.vm.transform = Transform3D.IDENTITY
    wm.vm.vm_cam.global_transform = actor.cam.global_transform
    await _save("scope-hip" if capture_scope else "hip")
    for i in 120: gun.update(1.0 / 60.0, 1.0, true)
    actor.cam.fov = gun.data.ads_fov
    await _save("scope-ads" if capture_scope else "ads")
    if not gun.try_fire(0.0):
        push_error("M870 capture production fire failed")
        get_tree().quit(1)
        return
    for i in 20: gun.update(1.0 / 60.0, 1.0, true)
    gun.update(0.006666666666667, 1.0, true)
    await _save("scope-pump-rear" if capture_scope else "pump-rear")
    gun.start_reload()
    for i in 40: gun.update(1.0 / 60.0, 0.0, true)
    actor.cam.fov = GameState.fov
    await _save("scope-reload" if capture_scope else "reload")
    print("M870_CAPTURE_DONE scope=", capture_scope)
    get_tree().quit(0)
