extends "res://scripts/lab/dressed_arms_visual/gallery.gd"
## Optional generic decorative knit hand surface. No player or functionality.
const CLOTH_PATH:="res://artifacts/cloth_hand_lab/hands-cloth-selected.glb"
var profile:="fine"
var graphite:=false
var costume_override:StandardMaterial3D

func _ready() -> void:
    super._ready()
    if player!=null:
        if not select_surface(true):
            profile="original"
        apply_costume()
        update_caption(player.assigned_animation)

func apply_costume() -> bool:
    var matches:Array=[]
    for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for i in mesh.mesh.get_surface_count():
            var base:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
            if base!=null and base.resource_name=="Human.male_casualsuit01":matches.append([mesh,i,base])
    if matches.size()!=1:return false
    var mesh:MeshInstance3D=matches[0][0]
    var i:int=matches[0][1]
    costume_override=mesh.get_surface_override_material(i) as StandardMaterial3D
    if costume_override==null:
        costume_override=matches[0][2].duplicate(false)
        mesh.set_surface_override_material(i,costume_override)
    costume_override.albedo_color=Color(.78,.65,.49,1).linear_to_srgb() if graphite else Color.WHITE
    return true

func select_profile(value:String) -> bool:
    if value not in ["original","fine","cloth"] or player==null:return false
    if profile==value:return true
    var path:=MODEL_PATH if value=="original" else (FINE_PATH if value=="fine" else CLOTH_PATH)
    var clip:=player.assigned_animation
    if clip not in CLIPS:return false
    var phase:=player.current_animation_position
    var playing:=player.is_playing()
    if not _replace_art(path):return false
    profile=value
    fine_surface=(value=="fine")
    apply_costume()
    player.play(clip,0)
    player.seek(phase,true)
    if not playing:player.pause()
    update_caption(clip)
    return true

func toggle_costume() -> bool:
    if model==null:return false
    graphite=not graphite
    if not apply_costume():
        graphite=not graphite
        return false
    update_caption(player.assigned_animation)
    return true

func update_caption(clip:String) -> void:
    caption.text="CLOTH HAND ART | %s | %s | %s | F1 idle F2 lift F3 profile F4 sleeve"%[clip,profile,"graphite" if graphite else "original sleeve"]

func _unhandled_key_input(event:InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1:select_clip(CLIPS[0])
            KEY_F2:select_clip(CLIPS[1])
            KEY_F3:
                var choices:=["original","fine","cloth"]
                select_profile(choices[(choices.find(profile)+1)%choices.size()])
            KEY_F4:toggle_costume()
