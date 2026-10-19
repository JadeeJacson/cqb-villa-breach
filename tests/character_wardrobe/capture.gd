extends Node3D
## Same-scene A/B of actual original vs derived skinned garment assets.
const BaseActor = preload("res://scripts/characters/v2/character_v2.gd")
const GarmentActor = preload("res://scripts/characters/wardrobe/character_wardrobe_study.gd")
var lab_actor: Node3D
var interactive := false
func _ready() -> void:
    call_deferred("capture")
func capture() -> void:
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.075, 0.085, 0.105)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
    env.environment.ambient_light_energy = 0.45
    add_child(env)
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-35, 145, 0)
    key.light_color = Color(1.0, 0.94, 0.85)
    key.light_energy = 1.6
    key.shadow_enabled = true
    add_child(key)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-20, -45, 0)
    fill.light_color = Color(0.72, 0.82, 1.0)
    fill.light_energy = 0.65
    add_child(fill)
    var floor_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(12, 12)
    floor_mesh.mesh = plane
    var floor_mat := StandardMaterial3D.new()
    floor_mat.albedo_color = Color(0.13, 0.15, 0.18)
    floor_mat.roughness = 1.0
    floor_mesh.material_override = floor_mat
    add_child(floor_mesh)
    var original := OS.get_environment("M3_GARMENT_BASELINE") == "1"
    var actor: Node3D = BaseActor.new() if original else GarmentActor.new()
    add_child(actor)
    if not actor.load_failure.is_empty():
        get_tree().quit(1)
        return
    var mode := OS.get_environment("M3_GARMENT_VIEW")
    var clip := "ready_idle"
    if mode == "crouch": clip = "crouch_ready"
    elif mode == "crouch_walk": clip = "crouch_walk"
    elif mode == "kneel": clip = "kneel_hands_up"
    elif mode == "cuffed": clip = "cuffed_idle"
    actor.play_study_clip(clip, 0.0)
    actor.animation_player.seek(actor.animation_player.get_animation(clip).length * 0.33 if mode == "crouch_walk" else 0.25, true)
    actor.animation_player.pause()
    if mode == "fit":
        actor.animation_player.stop()
        actor.skeleton.reset_bone_poses()
        actor.skeleton.force_update_all_bone_transforms()
        for mesh: MeshInstance3D in actor.meshes:
            if String(mesh.name).begins_with("TrainingRifle") or String(mesh.name).begins_with("Cuffs") or String(mesh.name).contains("Carrier_Charcoal") or String(mesh.name).contains("Uniform_Slate"):
                # Equipment webbing/labels are hidden only in this explicit garment inspection view.
                mesh.visible = false
        clip = "rest_fit_inspection_no_carrier_or_weapon"
    var camera := Camera3D.new()
    add_child(camera)
    camera.current = true
    camera.fov = 32
    camera.position = Vector3(1.65, 1.4, -4.2)
    var target := Vector3(0, 0.95, 0)
    if mode == "upper":
        camera.position = Vector3(0.9, 1.5, -1.7)
        target = Vector3(0, 1.3, 0)
        camera.fov = 38
    elif mode == "back":
        camera.position = Vector3(1.7, 1.4, 4.2)
    elif mode in ["crouch", "crouch_walk"]:
        camera.position = Vector3(1.7, 1.15, -3.5)
        target = Vector3(0, 0.7, 0)
    elif mode == "kneel":
        camera.position = Vector3(1.8, 1.25, -3.5)
        target = Vector3(0, 0.8, 0)
    elif mode == "cuffed":
        camera.position = Vector3(1.7, 1.1, 3.3)
        target = Vector3(0, 0.65, 0)
    camera.look_at(target)
    for frame in 12:
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var output := OS.get_environment("M3_GARMENT_CAPTURE")
    if output.is_empty():
        lab_actor = actor
        interactive = true
        actor.play_study_clip("ready_idle", 0.0)
        var layer := CanvasLayer.new()
        add_child(layer)
        var label := Label.new()
        label.position = Vector2(20, 20)
        label.text = "服装几何样板（隔离研究场景，未替换正式 AI）\n1 低姿 / 2 瞄准 / 3 蹲姿 / 4 蹲走 / 5 举手跪地 / 6 上铐\nA、D 旋转；空格暂停；Esc 退出"
        label.add_theme_font_size_override("font_size", 18)
        layer.add_child(label)
        print("GARMENT_LAB_READY")
        if OS.get_environment("M3_GARMENT_LAB_SMOKE") == "1":
            for code in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_A, KEY_D, KEY_SPACE, KEY_SPACE]:
                var event := InputEventKey.new()
                event.pressed = true
                event.keycode = code
                _unhandled_input(event)
            await get_tree().process_frame
            var lab_capture := OS.get_environment("M3_GARMENT_LAB_SMOKE_CAPTURE")
            if not lab_capture.is_empty():
                await RenderingServer.frame_post_draw
                var saved := get_viewport().get_texture().get_image().save_png(lab_capture)
                if saved != OK:
                    get_tree().quit(3)
                    return
            print("GARMENT_LAB_SMOKE_DONE")
            get_tree().quit(0)
        return
    var result := get_viewport().get_texture().get_image().save_png(output)
    print("GARMENT_CAPTURE_DONE baseline=%s view=%s clip=%s result=%d" % [original, mode, clip, result])
    get_tree().quit(0 if result == OK else 1)

func _unhandled_input(event: InputEvent) -> void:
    if not interactive or not event is InputEventKey or not event.pressed or event.echo:
        return
    var clips := {KEY_1:"ready_idle",KEY_2:"aim_idle",KEY_3:"crouch_ready",KEY_4:"crouch_walk",KEY_5:"kneel_hands_up",KEY_6:"cuffed_idle"}
    if clips.has(event.keycode):
        lab_actor.play_study_clip(clips[event.keycode])
    elif event.keycode == KEY_A:
        lab_actor.rotate_y(deg_to_rad(15))
    elif event.keycode == KEY_D:
        lab_actor.rotate_y(deg_to_rad(-15))
    elif event.keycode == KEY_SPACE:
        if lab_actor.animation_player.is_playing(): lab_actor.animation_player.pause()
        else: lab_actor.animation_player.play()
    elif event.keycode == KEY_ESCAPE:
        get_tree().quit()
