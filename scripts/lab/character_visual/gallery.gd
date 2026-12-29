extends Node3D
## Independent neutral mannequin animation comparison. No game character, input
## controller, physical interaction, weapons, or global settings.
const ASSET := "res://artifacts/character_visual_lab/mannequin.glb"
const CLIPS := ["Idle_Loop", "Idle_Talking_Loop", "Walk_Loop", "Walk_Formal_Loop"]
const BLEND_SECONDS := 0.28
var models: Array[Node3D] = []
var players: Array[AnimationPlayer] = []
var skeletons: Array[Skeleton3D] = []
var camera: Camera3D
var heading: Label
var active_clip := ""
var close_view := false

func _ready() -> void:
    _build_studio()
    if not load_models(ASSET):
        heading.text = "Character study | Asset not prepared.\npython tools/character_visual_lab/prepare.py"
        return
    select_clip("Idle_Loop")

func load_models(path: String) -> bool:
    if not FileAccess.file_exists(path) or not models.is_empty():
        return false
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_file(path, state) != OK:
        return false
    var candidate := doc.generate_scene(state) as Node3D
    if candidate == null:
        return false
    var first_player := candidate.find_children("*", "AnimationPlayer", true, false)
    var first_skeleton := candidate.find_children("*", "Skeleton3D", true, false)
    if first_player.size()!=1 or first_skeleton.size()!=1:
        candidate.free()
        return false
    var player := first_player[0] as AnimationPlayer
    var names := Array(player.get_animation_list())
    names.sort()
    var expected := CLIPS.duplicate()
    expected.sort()
    if names != expected:
        candidate.free()
        return false
    for clip in CLIPS:
        player.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
    var second := candidate.duplicate() as Node3D
    for index in 2:
        var model := candidate if index==0 else second
        model.name="Direct" if index==0 else "Crossfade"
        model.position=Vector3(-1.1 if index==0 else 1.1, .085, 0)
        add_child(model)
        models.append(model)
        players.append(model.find_children("*","AnimationPlayer",true,false)[0])
        skeletons.append(model.find_children("*","Skeleton3D",true,false)[0])
    return true

func select_clip(clip: String) -> bool:
    if clip not in CLIPS or players.size()!=2:
        return false
    if clip==active_clip:
        return true
    for index in 2:
        players[index].play(clip, 0.0 if index==0 or active_clip.is_empty() else BLEND_SECONDS)
        players[index].advance(0)
    active_clip=clip
    heading.text="CHARACTER MOTION STUDY  /  %s\nF1 idle  F2 talking  F3 walk  F4 formal walk  F5 close / wide\nLeft: immediate cut     Right: %.2fs crossfade" % [clip.replace("_Loop",""), BLEND_SECONDS]
    return true

func set_close_view(value: bool) -> void:
    close_view=value
    camera.size=2.5 if value else 4.4
    camera.position=Vector3(0,1.58,4.5) if value else Vector3(0,1.65,5.5)
    camera.look_at(Vector3(0,1.35 if value else 1.0,0))

func _material(color: Color, roughness: float) -> StandardMaterial3D:
    var material:=StandardMaterial3D.new()
    material.albedo_color=color
    material.roughness=roughness
    return material

func _box(size: Vector3, where: Vector3, material: Material) -> void:
    var box:=BoxMesh.new()
    box.size=size
    var mesh:=MeshInstance3D.new()
    mesh.mesh=box
    mesh.material_override=material
    mesh.position=where
    add_child(mesh)

func _build_studio() -> void:
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#18232d")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color("#cbd9ea")
    env.environment.ambient_light_energy=.65
    add_child(env)
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-44,-32,0)
    key.light_energy=2.1
    key.light_color=Color("#ffead7")
    key.shadow_enabled=true
    add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-22,145,0)
    fill.light_energy=.65
    fill.light_color=Color("#bddcff")
    add_child(fill)
    _box(Vector3(12,.18,10),Vector3(0,-.1,0),_material(Color("#303d46"),.82))
    var platform:=_material(Color("#576574"),.46)
    for side in [-1.1,1.1]:
        _box(Vector3(1.95,.085,1.8),Vector3(side,.0425,0),platform)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.current=true
    add_child(camera)
    set_close_view(false)
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    heading=Label.new()
    heading.position=Vector2(20,16)
    overlay.add_child(heading)

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_F1: select_clip(CLIPS[0])
        KEY_F2: select_clip(CLIPS[1])
        KEY_F3: select_clip(CLIPS[2])
        KEY_F4: select_clip(CLIPS[3])
        KEY_F5: set_close_view(not close_view)
