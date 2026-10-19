extends Node3D
## Real Godot same-light capture; use an external working-tree snapshot for before.
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
func _ready() -> void:
    call_deferred("capture")
func capture() -> void:
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.065, 0.075, 0.09)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.66, 0.73, 0.85)
    env.environment.ambient_light_energy = 0.35
    add_child(env)
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-32, -32, 0)
    key.light_color = Color(1.0, 0.93, 0.82)
    key.light_energy = 2.0
    key.shadow_enabled = true
    add_child(key)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-18, 145, 0)
    fill.light_color = Color(0.65, 0.76, 1.0)
    fill.light_energy = 0.6
    add_child(fill)
    var floor_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(12, 12)
    floor_mesh.mesh = plane
    var floor_mat := StandardMaterial3D.new()
    floor_mat.albedo_color = Color(0.16, 0.18, 0.21)
    floor_mat.roughness = 1.0
    floor_mesh.material_override = floor_mat
    add_child(floor_mesh)
    var actor := Actor.new()
    add_child(actor)
    if not actor.load_failure.is_empty():
        get_tree().quit(1)
        return
    actor.play_study_clip("ready_idle", 0.0)
    actor.animation_player.seek(0.25, true)
    actor.animation_player.pause()
    var camera := Camera3D.new()
    add_child(camera)
    camera.current = true
    camera.fov = 38
    var closeup := OS.get_environment("M3_CLOSEUP") == "1"
    camera.position = Vector3(1.45, 1.38, -3.3) if not closeup else Vector3(0.68, 1.35, -1.25)
    camera.look_at(Vector3(0, 0.95, 0) if not closeup else Vector3(0, 1.2, 0))
    if OS.get_environment("M3_NIGHT") == "1":
        env.environment.ambient_light_energy = 0.08
        key.light_energy = 0.12
        fill.light_energy = 0.08
        var torch := SpotLight3D.new()
        camera.add_child(torch)
        torch.light_energy = 3.0
        torch.spot_range = 8.0
        torch.spot_angle = 38.0
        torch.light_color = Color(1.0, 0.95, 0.84)
        torch.shadow_enabled = true
    # Unchanged runtime rig, presented beside the isolated skinned study.
    if not closeup:
        var buddy := load("res://scripts/ai/buddy.gd").new() as Node3D
        add_child(buddy)
        buddy.position = Vector3(-1.25, 0, 0.2)
        buddy.set_process(false)
        buddy.set_physics_process(false)
        camera.position = Vector3(1.3, 1.5, -5.0)
        camera.look_at(Vector3(-0.6, 0.95, 0))
    for frame in 12:
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var output := OS.get_environment("M3_CAPTURE")
    if output.is_empty():
        get_tree().quit(2)
        return
    var result := get_viewport().get_texture().get_image().save_png(output)
    print("M3_CAPTURE_DONE path=%s result=%d" % [output, result])
    get_tree().quit(0 if result == OK else 1)
