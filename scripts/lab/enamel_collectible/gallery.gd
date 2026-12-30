extends Node3D
## Noninteractive decorative collectible studio. Item remains on the plinth.
const ART:={"high":"res://artifacts/enamel_collectible_lab/enamel-seagull-high.glb","low":"res://artifacts/enamel_collectible_lab/enamel-seagull-low.glb"}
const HANDS:="res://artifacts/cloth_hand_lab/hands-cloth-selected.glb"
const KEYS:Array[Vector2]=[Vector2(0,-28),Vector2(.9,-28),Vector2(2,22),Vector2(3.1,22),Vector2(4,0)]
const CLIPS:=["OpenHandsIdle","OpenHandsLift"]
var profile:="high"
var view:="product"
var playhead:=0.0
var playing:=false
var mount:Node3D
var model:Node3D
var hands:Node3D
var hand_player:AnimationPlayer
var pedestal:Node3D
var floor_mesh:MeshInstance3D
var camera:Camera3D
var caption:Label

func _ready() -> void:
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#324150")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color("#d6e0ea")
    env.environment.ambient_light_energy=.58
    add_child(env)
    for setup in [[Vector3(-45,-38,0),Color("#ffe9d0"),1.4],[Vector3(-30,135,0),Color("#c4dfff"),.9]]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=setup[0]
        light.light_color=setup[1]
        light.light_energy=setup[2]
        add_child(light)
    mount=Node3D.new()
    add_child(mount)
    floor_mesh=MeshInstance3D.new()
    var plane:=PlaneMesh.new()
    plane.size=Vector2(5,5)
    floor_mesh.mesh=plane
    var ground:=StandardMaterial3D.new()
    ground.albedo_color=Color("#3b4857")
    ground.roughness=.75
    floor_mesh.material_override=ground
    floor_mesh.position.y=-.001
    add_child(floor_mesh)
    camera=Camera3D.new()
    add_child(camera)
    camera.current=true
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    caption=Label.new()
    caption.position=Vector2(12,12)
    overlay.add_child(caption)
    if not select_profile("high"):
        caption.text="ENAMEL COLLECTIBLE | unpack F4 art assets"
        return
    select_view("product")

func load_art(path:String) -> Node3D:
    if not FileAccess.file_exists(path):return null
    var doc:=GLTFDocument.new()
    var state:=GLTFState.new()
    if doc.append_from_file(path,state)!=OK:return null
    return doc.generate_scene(state) as Node3D

func select_profile(value:String) -> bool:
    if value not in ART:return false
    if is_instance_valid(model) and value==profile:return true
    var next:=load_art(ART[value])
    if next==null:return false
    var previous:=model
    model=next
    profile=value
    mount.add_child(model)
    if is_instance_valid(previous):
        mount.remove_child(previous)
        previous.free()
    update_caption()
    return true

func pedestal_piece(parent:Node3D, center:Vector3, dimensions:Vector3, material:StandardMaterial3D) -> void:
    var piece:=MeshInstance3D.new()
    var box:=BoxMesh.new()
    box.size=dimensions
    piece.mesh=box
    piece.material_override=material
    piece.position=center
    parent.add_child(piece)

func select_view(value:String) -> bool:
    if value not in ["product","hands"] or not is_instance_valid(model):return false
    if view==value and value=="hands" and is_instance_valid(hands):return true
    if value=="hands":
        var candidate:=load_art(HANDS)
        if candidate==null:return false
        var players:=candidate.find_children("*","AnimationPlayer",true,false)
        if players.size()!=1:
            candidate.free()
            return false
        var next_player:=players[0] as AnimationPlayer
        for clip in CLIPS:
            if not next_player.has_animation(clip):
                candidate.free()
                return false
        # Exact F2 graphite sleeve factor, a local cosmetic material only.
        for mesh:MeshInstance3D in candidate.find_children("*","MeshInstance3D",true,false):
            for i in mesh.mesh.get_surface_count():
                var mat:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
                if mat!=null and mat.resource_name=="Human.male_casualsuit01":
                    var local:=mat.duplicate(false) as StandardMaterial3D
                    local.albedo_color=Color(.78,.65,.49,1).linear_to_srgb()
                    mesh.set_surface_override_material(i,local)
        hands=candidate
        hand_player=next_player
        add_child(hands)
        pedestal=Node3D.new()
        add_child(pedestal)
        var stone:=StandardMaterial3D.new()
        stone.albedo_color=Color("#26313a")
        stone.roughness=.75
        pedestal_piece(pedestal,Vector3(0,1.085,.56),Vector3(.25,.03,.20),stone)
        pedestal_piece(pedestal,Vector3(0,.535,.56),Vector3(.14,1.07,.14),stone)
        mount.position=Vector3(0,1.10,.56)
        camera.projection=Camera3D.PROJECTION_PERSPECTIVE
        camera.fov=48
        camera.position=Vector3(0,1.63,.04)
        camera.look_at(Vector3(0,1.19,.45))
        floor_mesh.show()
    else:
        hand_player=null
        if is_instance_valid(hands):
            remove_child(hands)
            hands.free()
            hands=null
        if is_instance_valid(pedestal):
            remove_child(pedestal)
            pedestal.free()
            pedestal=null
        mount.position=Vector3.ZERO
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=.28
        camera.position=Vector3(.21,.29,-.54)
        camera.look_at(Vector3(0,.103,0))
        floor_mesh.show()
    view=value
    set_time(playhead)
    return true

func angle_at(time:float) -> float:
    for index in range(KEYS.size()-1):
        var a:=KEYS[index]
        var b:=KEYS[index+1]
        if time<=b.x:
            var u:=clampf((time-a.x)/(b.x-a.x),0,1)
            u=u*u*(3-2*u)
            return lerpf(a.y,b.y,u)
    return KEYS[-1].y

func set_time(time:float) -> void:
    playhead=clampf(time,0,4)
    mount.rotation_degrees.y=angle_at(playhead)
    if is_instance_valid(hand_player):
        var clip:String=CLIPS[0] if playhead<2 else CLIPS[1]
        var phase:=playhead if playhead<2 else playhead-2
        if hand_player.assigned_animation!=clip:
            hand_player.play(clip)
        hand_player.seek(phase,true)
        hand_player.pause()
    update_caption()

func _process(delta:float) -> void:
    if playing:
        set_time(playhead+delta)
        if playhead>=4:
            playing=false
            update_caption()

func update_caption() -> void:
    if caption!=null:
        caption.text="ENAMEL SEAGULL | %s | %s | %.2fs\nF1 high  F2 low  F3 view  F4 play/pause  F5 restart"%[profile,view,playhead]

func _unhandled_key_input(event:InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1:select_profile("high")
            KEY_F2:select_profile("low")
            KEY_F3:select_view("hands" if view=="product" else "product")
            KEY_F4:
                if playhead>=4 and not playing:set_time(0)
                playing=not playing
            KEY_F5:
                playing=false
                set_time(0)
