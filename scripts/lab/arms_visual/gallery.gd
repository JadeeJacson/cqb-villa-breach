extends Node3D
## Isolated neutral arm-art study. No held objects, gameplay input or camera control.
const ASSET := "res://artifacts/character_arms_visual_lab/arms.glb"
const CLIPS := ["Idle","Walk"]
var model: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var camera: Camera3D
var heading: Label
var detail_view := false

func _ready() -> void:
    var environment:=WorldEnvironment.new()
    environment.environment=Environment.new()
    environment.environment.background_mode=Environment.BG_COLOR
    environment.environment.background_color=Color("#283744")
    environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color=Color("#d6e5f1")
    environment.environment.ambient_light_energy=.8
    add_child(environment)
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-50,35,0)
    key.light_color=Color("#ffe6cd")
    key.light_energy=1.7
    add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-10,180,0)
    fill.light_color=Color("#b9d3ff")
    fill.light_energy=.45
    add_child(fill)
    camera=Camera3D.new()
    camera.current=true
    add_child(camera)
    set_detail(false)
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    heading=Label.new()
    heading.position=Vector2(16,14)
    overlay.add_child(heading)
    if not load_asset(ASSET):
        heading.text="Local arm art study | Asset not prepared.\npython tools/character_visual_lab/prepare_arms.py"
        return
    select_clip("Idle")

func load_asset(path: String) -> bool:
    if not FileAccess.file_exists(path) or model!=null:
        return false
    var doc:=GLTFDocument.new()
    var state:=GLTFState.new()
    if doc.append_from_file(path,state)!=OK:
        return false
    var candidate:=doc.generate_scene(state) as Node3D
    if candidate==null:
        return false
    var players:=candidate.find_children("*","AnimationPlayer",true,false)
    var skeletons:=candidate.find_children("*","Skeleton3D",true,false)
    if players.size()!=1 or skeletons.size()!=1:
        candidate.free()
        return false
    var animation_player:=players[0] as AnimationPlayer
    if Array(animation_player.get_animation_list())!=CLIPS:
        candidate.free()
        return false
    model=candidate
    add_child(model)
    player=animation_player
    skeleton=skeletons[0]
    for clip in CLIPS:
        player.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
    return true

func select_clip(clip: String) -> bool:
    if player==null or clip not in CLIPS:
        return false
    player.play(clip,.24)
    player.advance(0)
    heading.text="NEUTRAL ARM ART  /  %s\nF1 idle  F2 walk loop  F3 art detail / fixed view\nGDQuest art / CC BY-NC-SA 4.0 / local study only"%clip
    return true

func set_detail(value: bool) -> void:
    detail_view=value
    camera.fov=42.0 if value else 76.0
    camera.position=Vector3(.87,.52,-.52) if value else Vector3(0,.19,-.12)
    camera.look_at(Vector3(-.05,-.02,.32))

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_F1: select_clip("Idle")
        KEY_F2: select_clip("Walk")
        KEY_F3: set_detail(not detail_view)
