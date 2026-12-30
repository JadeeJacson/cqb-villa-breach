extends Node3D
## Independent open-hand cosmetic art display. Fixed camera, no player control.
const MODEL_PATH := "res://artifacts/character_dressed_lab/human-arms-motion.glb"
const FINE_PATH := "res://artifacts/character_dressed_lab/human-arms-skin-fine.glb"
const CLIPS := ["OpenHandsIdle", "OpenHandsLift"]
var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var caption: Label
var fine_surface := false

func _ready() -> void:
    var world := WorldEnvironment.new()
    world.environment = Environment.new()
    world.environment.background_mode = Environment.BG_COLOR
    world.environment.background_color = Color("#7e8991")
    world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color = Color("#c1d0db")
    world.environment.ambient_light_energy = 0.7
    add_child(world)
    for setup in [[Vector3(-40, -30, 0), Color("#ffe4d0"), 1.4], [Vector3(-28, 140, 0), Color("#cadfff"), 0.55]]:
        var light := DirectionalLight3D.new()
        light.rotation_degrees = setup[0]
        light.light_color = setup[1]
        light.light_energy = setup[2]
        add_child(light)
    var camera := Camera3D.new()
    add_child(camera)
    camera.position = Vector3(0, 1.63, 0.04)
    camera.look_at(Vector3(0, 1.19, 0.45))
    camera.fov = 48.0 # Blender's horizontal 76 degrees at 16:9.
    camera.current = true
    var overlay := CanvasLayer.new()
    add_child(overlay)
    caption = Label.new()
    caption.position = Vector2(16, 12)
    overlay.add_child(caption)
    if load_art(MODEL_PATH):
        select_clip(CLIPS[0])
    else:
        caption.text = "OPEN HANDS ART STUDY | prepare local art asset first"

func load_art(path: String) -> bool:
    if model != null:
        return false
    return _replace_art(path)

func _replace_art(path: String) -> bool:
    if not FileAccess.file_exists(path):
        return false
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    if document.append_from_file(path, state) != OK:
        return false
    var candidate := document.generate_scene(state) as Node3D
    if candidate == null:
        return false
    var rigs := candidate.find_children("*", "Skeleton3D", true, false)
    var players := candidate.find_children("*", "AnimationPlayer", true, false)
    var meshes := candidate.find_children("*", "MeshInstance3D", true, false)
    if rigs.size() != 1 or players.size() != 1 or meshes.size() != 2:
        candidate.free()
        return false
    var names := Array((players[0] as AnimationPlayer).get_animation_list())
    names.sort()
    if names != CLIPS:
        candidate.free()
        return false
    var old := model
    model = candidate
    add_child(model)
    if is_instance_valid(old):
        remove_child(old)
        old.free()
    skeleton = rigs[0]
    player = players[0]
    for clip in CLIPS:
        player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
    return true

func select_clip(clip: String) -> bool:
    if player == null or clip not in CLIPS:
        return false
    player.play(clip)
    player.advance(0)
    update_caption(clip)
    return true

func select_surface(value: bool) -> bool:
    if player == null:
        return false
    if value == fine_surface:
        return true
    var clip := player.current_animation
    if clip not in CLIPS:
        return false
    var phase := player.current_animation_position
    var playing := player.is_playing()
    if not _replace_art(FINE_PATH if value else MODEL_PATH):
        return false
    fine_surface = value
    player.play(clip, 0.0)
    player.seek(phase, true)
    if not playing:
        player.pause()
    update_caption(clip)
    return true

func update_caption(clip: String) -> void:
    caption.text = "OPEN HANDS ART STUDY | %s | %s | F1 idle / F2 lift / F3 surface" % [clip, "fine" if fine_surface else "original"]

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: select_clip(CLIPS[0])
            KEY_F2: select_clip(CLIPS[1])
            KEY_F3: select_surface(not fine_surface)
