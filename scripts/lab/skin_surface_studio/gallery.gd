extends Node3D
## Fixed independent ordinary character art comparison. No player, collisions or gameplay.
const ROOT := "res://artifacts/character_dressed_lab/"
const FILES := {
    "body": ["human-motion-conservative.glb", "human-motion-skin-fine.glb"],
    "arms": ["human-arms-motion.glb", "human-arms-skin-fine.glb"],
    "portrait": ["human-motion-conservative.glb", "human-motion-facial-art.glb"],
}
const CLIP := {"body": "Idle", "arms": "OpenHandsLift", "portrait": "Idle"}
const PHASE := {"body": 0.875, "arms": 1.0}
var kind := "body"
var candidate_enabled := false
var grazing := false
var model: Node3D
var player: AnimationPlayer
var camera: Camera3D
var key: DirectionalLight3D
var fill: DirectionalLight3D
var label: Label

func _ready() -> void:
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color("#535e67")
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color("#c7d3dc")
    environment.environment.ambient_light_energy = 0.5
    add_child(environment)
    key = DirectionalLight3D.new()
    key.light_color = Color("#ffe8d2")
    add_child(key)
    fill = DirectionalLight3D.new()
    fill.light_color = Color("#d8e9ff")
    add_child(fill)
    camera = Camera3D.new()
    add_child(camera)
    camera.current = true
    var overlay := CanvasLayer.new()
    add_child(overlay)
    label = Label.new()
    label.position = Vector2(16, 12)
    overlay.add_child(label)
    set_lighting(false)
    if not choose_art("body", false):
        label.text = "SKIN SURFACE STUDY | Prepare local art GLBs first"

func choose_art(new_kind: String, new_candidate: bool) -> bool:
    if new_kind not in FILES: return false
    var path: String = ROOT + FILES[new_kind][int(new_candidate)]
    if not FileAccess.file_exists(path): return false
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    if document.append_from_file(path, state) != OK: return false
    var new_model := document.generate_scene(state) as Node3D
    if new_model == null: return false
    var players := new_model.find_children("*", "AnimationPlayer", true, false)
    if players.size() != 1:
        new_model.free()
        return false
    var new_player := players[0] as AnimationPlayer
    var clip: String = CLIP[new_kind]
    if not new_player.has_animation(clip):
        new_model.free()
        return false
    var old := model
    model = new_model
    add_child(model)
    if is_instance_valid(old):
        remove_child(old)
        old.free()
    player = new_player
    kind = new_kind
    candidate_enabled = new_candidate
    if kind == "portrait":
        player.stop()
        var rigs := model.find_children("*", "Skeleton3D", true, false)
        for rig in rigs:
            (rig as Skeleton3D).reset_bone_poses()
    else:
        player.play(clip)
        player.seek(PHASE[kind], true)
        player.pause()
    set_camera()
    update_label()
    return true

func set_camera() -> void:
    if kind == "body":
        camera.projection = Camera3D.PROJECTION_ORTHOGONAL
        camera.size = 0.48
        camera.position = Vector3(0.28, 1.59, 2.6)
        camera.look_at(Vector3(0, 1.52, 0))
    elif kind == "portrait":
        camera.projection = Camera3D.PROJECTION_ORTHOGONAL
        camera.size = 0.39
        camera.position = Vector3(0, 1.62248, 2.2)
        camera.look_at(Vector3(0, 1.60748, 0))
    else:
        camera.projection = Camera3D.PROJECTION_PERSPECTIVE
        camera.fov = 48.0
        camera.position = Vector3(0, 1.63, 0.04)
        camera.look_at(Vector3(0, 1.28, 0.45))

func set_lighting(value: bool) -> void:
    grazing = value
    key.rotation_degrees = Vector3(-20, -75, 0) if grazing else Vector3(-42, -32, 0)
    key.light_energy = 1.7 if grazing else 1.2
    fill.rotation_degrees = Vector3(-28, 38, 0)
    fill.light_energy = 0.22 if grazing else 0.7
    update_label()

func update_label() -> void:
    label.text = "SKIN SURFACE STUDY | %s | %s | %s\nF1 original  F2 candidate  F3 body/arms  F4 light  F5 portrait" % [kind, "candidate" if candidate_enabled else "original", "grazing" if grazing else "soft"]

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: choose_art(kind, false)
            KEY_F2: choose_art(kind, true)
            KEY_F3: choose_art("arms" if kind == "body" else "body", candidate_enabled)
            KEY_F4: set_lighting(not grazing)
            KEY_F5: choose_art("portrait", false)
