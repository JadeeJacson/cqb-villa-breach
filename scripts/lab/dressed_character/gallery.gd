extends Node3D
## Independent ordinary clothed character art review. No gameplay actor.
const ASSET := "res://artifacts/character_dressed_lab/human-opaque.glb"
const FITTED := "res://artifacts/character_dressed_lab/human-fitted.glb"
const MOTION := "res://artifacts/character_dressed_lab/human-motion.glb"
const MOTION_CLIPS := ["Idle","Walk","Walk_Formal"]
const BUDGET_PATHS := {
    "original":MOTION,
    "conservative":"res://artifacts/character_dressed_lab/human-motion-conservative.glb",
    "compact":"res://artifacts/character_dressed_lab/human-motion-compact.glb",
    "conservative_low":"res://artifacts/character_dressed_lab/human-motion-conservative-low.glb",
    "conservative_far":"res://artifacts/character_dressed_lab/human-motion-conservative-far.glb",
    "near_art":"res://artifacts/character_dressed_lab/human-motion-near-art.glb"
}
const BUDGET_MODES := ["original","conservative","near_art","conservative_low","conservative_far","compact"]
# Mesh sole height minima from the 12-phase actual CPU skeleton samples.
# These are fixed offsets for an independent in-place art display only.
const DISPLAY_OFFSET := {"Idle":.0366,"Walk":.0299,"Walk_Formal":.0298}
var model: Node3D
var skeleton: Skeleton3D
var camera: Camera3D
var caption: Label
var view := "full"
var fitted:=false
var active_motion:=""
var budget_mode:="original"
var player:AnimationPlayer

func _ready()->void:
    var world:=WorldEnvironment.new()
    world.environment=Environment.new()
    world.environment.background_mode=Environment.BG_COLOR
    world.environment.background_color=Color("#263642")
    world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color=Color("#d7e4f0")
    world.environment.ambient_light_energy=.65
    add_child(world)
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-47,-29,0)
    key.light_color=Color("#ffead8")
    key.light_energy=2.0
    key.shadow_enabled=true
    add_child(key)
    var rim:=DirectionalLight3D.new()
    rim.rotation_degrees=Vector3(-31,145,0)
    rim.light_color=Color("#b4d8fc")
    rim.light_energy=.65
    add_child(rim)
    var plinth:=MeshInstance3D.new()
    var floor_mesh:=BoxMesh.new()
    floor_mesh.size=Vector3(8,.1,8)
    plinth.mesh=floor_mesh
    var floor_material:=StandardMaterial3D.new()
    floor_material.albedo_color=Color("#485663")
    floor_material.roughness=.9
    plinth.material_override=floor_material
    plinth.position.y=-.05
    add_child(plinth)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.current=true
    add_child(camera)
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    caption=Label.new()
    caption.position=Vector2(16,12)
    overlay.add_child(caption)
    select_view("full")
    if not load_asset(ASSET):
        caption.text="DRESSED CHARACTER STUDY | asset not prepared\npython tools/character_visual_lab/dressed/prepare.py --blender <executable>"
    elif FileAccess.file_exists(FITTED):
        use_fitted(true)

func load_asset(path:String)->bool:
    if not FileAccess.file_exists(path) or model!=null:
        return false
    return _replace_model(path)

func _replace_model(path:String,expect_motion:bool=false)->bool:
    if not FileAccess.file_exists(path): return false
    var doc:=GLTFDocument.new()
    var state:=GLTFState.new()
    if doc.append_from_file(path,state)!=OK:
        return false
    var candidate:=doc.generate_scene(state) as Node3D
    if candidate==null:
        return false
    var rigs:=candidate.find_children("*","Skeleton3D",true,false)
    if rigs.size()!=1:
        candidate.free()
        return false
    var players:=candidate.find_children("*","AnimationPlayer",true,false)
    if expect_motion:
        if players.size()!=1:
            candidate.free()
            return false
        var names:=Array((players[0] as AnimationPlayer).get_animation_list())
        names.sort()
        if names!=MOTION_CLIPS:
            candidate.free()
            return false
    var old:=model
    model=candidate
    add_child(model)
    if is_instance_valid(old):
        remove_child(old)
        old.free()
    skeleton=rigs[0]
    player=(players[0] as AnimationPlayer) if expect_motion else null
    return true

func use_fitted(value:bool)->bool:
    if model==null: return false
    if value==fitted and active_motion.is_empty(): return true
    if not _replace_model(FITTED if value else ASSET): return false
    fitted=value
    active_motion=""
    select_view(view)
    return true

func select_motion(clip:String)->bool:
    if model==null or clip not in MOTION_CLIPS: return false
    if active_motion.is_empty():
        var path:String=BUDGET_PATHS[budget_mode]
        if not FileAccess.file_exists(path):
            budget_mode="original"
            path=MOTION
        if not _replace_model(path,true): return false
        for name in MOTION_CLIPS:
            player.get_animation(name).loop_mode=Animation.LOOP_LINEAR
    if active_motion==clip: return true
    var blend:=0.0 if active_motion.is_empty() else .28
    player.play(clip,blend)
    player.advance(0)
    active_motion=clip
    fitted=true
    model.position.y=DISPLAY_OFFSET[clip]
    select_view(view)
    return true

func select_budget(value:String)->bool:
    if value not in BUDGET_MODES or not FileAccess.file_exists(BUDGET_PATHS[value]):
        return false
    if value==budget_mode: return true
    if active_motion.is_empty():
        budget_mode=value
        return select_motion("Idle")
    var clip:=active_motion
    var time:=player.current_animation_position
    if not _replace_model(BUDGET_PATHS[value],true): return false
    for name in MOTION_CLIPS:
        player.get_animation(name).loop_mode=Animation.LOOP_LINEAR
    budget_mode=value
    player.play(clip,0)
    player.seek(time,true)
    model.position.y=DISPLAY_OFFSET[clip]
    select_view(view)
    return true

func cycle_budget()->void:
    var current:=BUDGET_MODES.find(budget_mode)
    for step in range(1,BUDGET_MODES.size()):
        var next:String=BUDGET_MODES[(current+step)%BUDGET_MODES.size()]
        if select_budget(next): return

func select_view(next:String)->bool:
    if next not in ["full","portrait","back","ankles"]:
        return false
    view=next
    match view:
        "full":
            camera.size=2.08
            camera.position=Vector3(.85,1.3,4)
            camera.look_at(Vector3(0,.85,0))
        "portrait":
            camera.size=.62
            camera.position=Vector3(.35,1.6,2.5)
            camera.look_at(Vector3(0,1.48,0))
        "back":
            camera.size=2.08
            camera.position=Vector3(.7,1.3,-4)
            camera.look_at(Vector3(0,.85,0))
        "ankles":
            camera.size=.62
            camera.position=Vector3(.12,.55,2)
            camera.look_at(Vector3(0,.23,0))
    caption.text="DRESSED CHARACTER / %s / %s\nF1 Full  F2 Portrait  F3 Back  F4 Original/Fitted  F5 Ankles\nF6 Idle  F7 Walk  F8 Formal walk  F9 Static  F10 Asset budget A/B"%[view,active_motion+" / "+budget_mode if not active_motion.is_empty() else ("fitted" if fitted else "original")]
    return true

func _unhandled_key_input(event:InputEvent)->void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: select_view("full")
            KEY_F2: select_view("portrait")
            KEY_F3: select_view("back")
            KEY_F4: use_fitted(not fitted)
            KEY_F5: select_view("ankles")
            KEY_F6: select_motion("Idle")
            KEY_F7: select_motion("Walk")
            KEY_F8: select_motion("Walk_Formal")
            KEY_F9: use_fitted(FileAccess.file_exists(FITTED))
            KEY_F10: cycle_budget()
