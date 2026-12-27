extends Node3D
## Independent fixed art demonstration of actual source ordinary animations.
const ASSET := "res://artifacts/character_dressed_lab/human-motion-conservative.glb"
const CLIPS := ["Idle", "Walk", "Idle"]
const BOUNDARIES := [1.5, 4.5, 6.0]
const BLEND_SECONDS := 0.35
var player: AnimationPlayer
var skeleton: Skeleton3D
var model: Node3D
var caption: Label
var time_seconds := 0.0
var stage := 0
var smooth := false
var running := false
var automatic := true

func _ready() -> void:
    var world := WorldEnvironment.new()
    world.environment = Environment.new()
    world.environment.background_mode = Environment.BG_COLOR
    world.environment.background_color = Color("#62717e")
    world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color = Color("#cad8e3")
    world.environment.ambient_light_energy = 0.65
    add_child(world)
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-43, -30, 0)
    key.light_color = Color("#ffe9d4")
    key.light_energy = 1.8
    add_child(key)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-25, 40, 0)
    fill.light_color = Color("#caddff")
    fill.light_energy = 0.6
    add_child(fill)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.15
    add_child(camera)
    camera.position = Vector3(0.7, 1.15, 3.3)
    camera.look_at(Vector3(0, 0.92, 0))
    camera.current = true
    var base := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(6, 6)
    base.mesh = plane
    var floor_material := StandardMaterial3D.new()
    floor_material.albedo_color = Color("#4d5b66")
    floor_material.roughness = 0.9
    base.material_override = floor_material
    add_child(base)
    var overlay := CanvasLayer.new()
    add_child(overlay)
    caption = Label.new()
    caption.position = Vector2(16, 12)
    overlay.add_child(caption)
    if load_art(ASSET):
        restart(false)
    else:
        caption.text = "ORDINARY MOTION ART | Prepare local conservative GLB"

func load_art(path: String) -> bool:
    if model != null or not FileAccess.file_exists(path):
        return false
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    if document.append_from_file(path, state) != OK:
        return false
    var candidate := document.generate_scene(state) as Node3D
    if candidate == null:
        return false
    var players := candidate.find_children("*", "AnimationPlayer", true, false)
    var rigs := candidate.find_children("*", "Skeleton3D", true, false)
    var meshes := candidate.find_children("*", "MeshInstance3D", true, false)
    if players.size() != 1 or rigs.size() != 1 or meshes.size() != 9:
        candidate.free()
        return false
    var new_player := players[0] as AnimationPlayer
    if not new_player.has_animation("Idle") or not new_player.has_animation("Walk"):
        candidate.free()
        return false
    model = candidate
    add_child(model)
    model.position.y = 0.0366
    player = new_player
    skeleton = rigs[0]
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for clip in ["Idle","Walk"]:
        player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
    return true

func restart(use_blend: bool) -> bool:
    if player == null:
        return false
    smooth = use_blend
    time_seconds = 0.0
    stage = 0
    running = true
    player.stop()
    skeleton.reset_bone_poses()
    player.play(CLIPS[stage], 0.0)
    player.advance(0.0)
    update_caption()
    return true

func advance_demo(delta: float) -> void:
    if not running or delta <= 0.0:
        return
    var remaining := delta
    while remaining > 0.0000001 and running:
        var boundary: float = BOUNDARIES[stage]
        var step := minf(remaining, maxf(0.0, boundary - time_seconds))
        if step > 0.0:
            player.advance(step)
            time_seconds += step
            remaining -= step
        if time_seconds + 0.0000001 >= boundary:
            time_seconds = boundary
            if stage == CLIPS.size() - 1:
                running = false
                player.pause()
            else:
                stage += 1
                player.play(CLIPS[stage], BLEND_SECONDS if smooth else 0.0)
                player.advance(0.0)
        elif step <= 0.0:
            break
    update_caption()

func update_caption() -> void:
    caption.text = "ORDINARY MOTION ART | %s | %s | %.2fs\nF1 cut  F2 blend  Space pause/resume" % ["blend" if smooth else "cut", CLIPS[stage], time_seconds]

func _process(delta: float) -> void:
    if automatic:
        advance_demo(delta)

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1:
                automatic = true
                restart(false)
            KEY_F2:
                automatic = true
                restart(true)
            KEY_SPACE:
                automatic = not automatic
