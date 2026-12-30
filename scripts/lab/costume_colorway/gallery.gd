extends Node3D
## Independent fixed-camera costume continuity, not a player or gameplay actor.
const ASSETS:={
    "body":"res://artifacts/character_dressed_lab/human-motion-near-art.glb",
    "arms":"res://artifacts/character_dressed_lab/human-arms-skin-fine.glb"
}
const CLIPS:={"body":["Idle","Walk"],"arms":["OpenHandsIdle","OpenHandsLift"]}
const PALETTES:={"original":Color(1,1,1,1),"warm-slate":Color(1,.94,.66,1),"graphite":Color(.78,.65,.49,1)}
var model:Node3D
var player:AnimationPlayer
var cloth_mesh:MeshInstance3D
var cloth_surface:int
var cloth_override:StandardMaterial3D
var mode:="body"
var palette:="original"
var clip_index:=0
var camera:Camera3D
var caption:Label

func _ready() -> void:
    var world:=WorldEnvironment.new()
    world.environment=Environment.new()
    world.environment.background_mode=Environment.BG_COLOR
    world.environment.background_color=Color("#334454")
    world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color=Color("#dce7f2")
    world.environment.ambient_light_energy=.65
    add_child(world)
    for setup in [[Vector3(-45,-32,0),Color("#ffe8d8"),1.45],[Vector3(-35,140,0),Color("#c4ddff"),.8]]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=setup[0]
        light.light_color=setup[1]
        light.light_energy=setup[2]
        add_child(light)
    camera=Camera3D.new()
    camera.current=true
    add_child(camera)
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    caption=Label.new()
    caption.position=Vector2(16,12)
    overlay.add_child(caption)
    if not select_view("body"):
        caption.text="COSTUME COLORWAY | unpack E5 art assets first"

func select_view(next:String) -> bool:
    if next not in ASSETS: return false
    if is_instance_valid(model) and next==mode:return true
    var document:=GLTFDocument.new()
    var state:=GLTFState.new()
    if not FileAccess.file_exists(ASSETS[next]) or document.append_from_file(ASSETS[next],state)!=OK:return false
    var candidate:=document.generate_scene(state) as Node3D
    if candidate==null:return false
    var players:=candidate.find_children("*","AnimationPlayer",true,false)
    if players.size()!=1:
        candidate.free()
        return false
    var new_player:=players[0] as AnimationPlayer
    for clip in CLIPS[next]:
        if not new_player.has_animation(clip):
            candidate.free()
            return false
    var matches:Array=[]
    for mesh:MeshInstance3D in candidate.find_children("*","MeshInstance3D",true,false):
        for index in mesh.mesh.get_surface_count():
            var material:=mesh.mesh.surface_get_material(index) as StandardMaterial3D
            if material!=null and material.resource_name=="Human.male_casualsuit01":
                matches.append([mesh,index,material])
    if matches.size()!=1:
        candidate.free()
        return false
    var next_mesh:MeshInstance3D=matches[0][0]
    var next_surface:int=matches[0][1]
    var next_material:StandardMaterial3D=matches[0][2].duplicate(false)
    # Imported glTF linear color factor is encoded as an sRGB Godot Color.
    next_material.albedo_color=(PALETTES[palette] as Color).linear_to_srgb()
    next_mesh.set_surface_override_material(next_surface,next_material)
    for clip in CLIPS[next]:
        new_player.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
    var previous:=model
    model=candidate
    player=new_player
    cloth_mesh=next_mesh
    cloth_surface=next_surface
    cloth_override=next_material
    mode=next
    clip_index=0
    add_child(candidate)
    if is_instance_valid(previous):
        remove_child(previous)
        previous.free()
    if mode=="body":
        model.position.y=.0366
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=2.12
        camera.position=Vector3(.85,1.30,4)
        camera.look_at(Vector3(0,.85,0))
    else:
        camera.projection=Camera3D.PROJECTION_PERSPECTIVE
        camera.fov=48
        camera.position=Vector3(0,1.63,.04)
        camera.look_at(Vector3(0,1.19,.45))
    player.play(CLIPS[mode][0])
    player.advance(0)
    update_caption()
    return true

func select_palette(value:String) -> bool:
    if cloth_override==null or value not in PALETTES:return false
    # Only one local shallow material duplicate, reused through every switch.
    cloth_override.albedo_color=(PALETTES[value] as Color).linear_to_srgb()
    palette=value
    update_caption()
    return true

func select_clip(index:int) -> bool:
    if player==null or index<0 or index>=CLIPS[mode].size():return false
    if index!=clip_index:
        player.play(CLIPS[mode][index],.28)
        player.advance(0)
        clip_index=index
        if mode=="body":model.position.y=.0366 if index==0 else .0299
    update_caption()
    return true

func update_caption() -> void:
    caption.text="COSTUME CONTINUITY | %s / %s / %s\nF1 Full  F2 First-person art  F3 Palette  F4 Clip"%[mode,palette,CLIPS[mode][clip_index]]

func _unhandled_key_input(event:InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1:select_view("body")
            KEY_F2:select_view("arms")
            KEY_F3:
                var choices:=PALETTES.keys()
                select_palette(choices[(choices.find(palette)+1)%choices.size()])
            KEY_F4:select_clip(1-clip_index)
