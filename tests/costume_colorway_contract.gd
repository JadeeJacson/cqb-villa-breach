extends SceneTree
const GALLERY=preload("res://scripts/lab/costume_colorway/gallery.gd")
var checks:=0
var failures:=0
func check(condition:bool, detail:String) -> void:
    checks+=1
    if not condition:
        failures+=1
        printerr("COSTUME FAIL: ",detail)

func _initialize() -> void:
    call_deferred("verify")

func imported_color(kind:String,palette:String) -> Color:
    var path:="res://artifacts/costume_colorway/%s-%s.glb"%[kind,palette]
    var doc:=GLTFDocument.new()
    var state:=GLTFState.new()
    if doc.append_from_file(path,state)!=OK:
        check(false,"candidate could not load")
        return Color.MAGENTA
    var model:=doc.generate_scene(state)
    var value:=Color.MAGENTA
    for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for index in mesh.mesh.get_surface_count():
            var material:=mesh.mesh.surface_get_material(index) as StandardMaterial3D
            if material!=null and material.resource_name=="Human.male_casualsuit01":
                value=material.albedo_color
    model.free()
    return value

func verify() -> void:
    var gallery=GALLERY.new()
    root.add_child(gallery)
    await process_frame
    check(gallery.model!=null,"body loaded")
    for kind in ["body","arms","body"]:
        var previous=weakref(gallery.model)
        var was_same:bool=gallery.mode==kind
        check(gallery.select_view(kind),"view load "+kind)
        if not was_same:check(previous.get_ref()==null,"previous model released")
        check(gallery.mode==kind,"view mode")
        var model=gallery.model
        var player=gallery.player
        player.pause()
        player.seek(.4,true)
        var phase:float=player.current_animation_position
        var clip:String=player.current_animation
        var surface:int=gallery.cloth_surface
        var base:StandardMaterial3D=gallery.cloth_mesh.mesh.surface_get_material(surface)
        var override:StandardMaterial3D=gallery.cloth_override
        check(override!=base,"shallow local material duplicate")
        check(base.albedo_color==Color.WHITE,"source factor untouched")
        check(override.albedo_texture==base.albedo_texture,"shared unchanged source albedo")
        check(override.normal_texture==base.normal_texture,"shared unchanged source normal")
        check(override.roughness==base.roughness,"roughness unchanged")
        check(gallery.cloth_mesh.get_surface_override_material(surface)==override,"effective material")
        for palette in ["warm-slate","graphite","original","warm-slate","original"]:
            check(gallery.select_palette(palette),"palette changed")
            check(gallery.model==model and gallery.player==player,"same rig/player identity")
            check(gallery.cloth_override==override,"same override identity")
            check(absf(player.current_animation_position-phase)<.0001 and player.current_animation==clip and not player.is_playing(),"unchanged playback")
            check(base.albedo_color==Color.WHITE,"source remains unchanged")
            check(override.albedo_texture==base.albedo_texture and override.normal_texture==base.normal_texture,"texture identities unchanged")
            var expected:=Color.WHITE if palette=="original" else imported_color(kind,palette)
            check(override.albedo_color.is_equal_approx(expected),"matches actual imported candidate factor")
        check(not gallery.select_palette("unknown"),"bad palette rejected")
        check(gallery.palette=="original","invalid palette unchanged")
        check(gallery.select_clip(1),"ordinary second clip")
        check(player.current_animation==gallery.CLIPS[kind][1],"ordinary animation identity")
        check(not gallery.select_clip(3),"invalid clip rejected")
    check(not gallery.select_view("unknown"),"invalid view rejected")
    var model_ref:WeakRef=weakref(gallery.model)
    gallery.free()
    check(model_ref.get_ref()==null,"gallery teardown")
    print("COSTUME_COLORWAY_CONTRACT ",checks-failures,"/",checks)
    quit(1 if failures else 0)
