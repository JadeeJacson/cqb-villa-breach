extends SceneTree
const GALLERY=preload("res://scripts/lab/cloth_hand/gallery.gd")
var count:=0
var failures:=0
func check(condition:bool,detail:String) -> void:
    count+=1
    if not condition:
        failures+=1
        printerr("CLOTH HAND FAIL: ", detail)
func _initialize() -> void:
    call_deferred("verify")
func snapshot(root_node:Node3D) -> Dictionary:
    var result:Dictionary={}
    for mesh:MeshInstance3D in root_node.find_children("*","MeshInstance3D",true,false):
        for i in mesh.mesh.get_surface_count():
            var material:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
            result[material.resource_name]={"arrays":mesh.mesh.surface_get_arrays(i),"color":material.albedo_texture.get_image().get_data() if material.albedo_texture!=null else PackedByteArray(),"roughness":material.roughness,"normals":material.normal_enabled}
    return result
func verify() -> void:
    var gallery=GALLERY.new()
    root.add_child(gallery)
    await process_frame
    check(gallery.profile=="fine","fine default")
    check(gallery.player!=null,"player loaded")
    check(gallery.select_clip("OpenHandsLift"),"lift")
    gallery.player.pause()
    gallery.player.seek(.62,true)
    var initial:=snapshot(gallery.model)
    var skeleton_count:int=gallery.skeleton.get_bone_count()
    for palette_switch in [true,false,true]:
        check(gallery.toggle_costume(),"sleeve toggle")
        check(gallery.graphite==palette_switch,"sleeve flag")
        check(gallery.costume_override.albedo_color.is_equal_approx(Color(.78,.65,.49,1).linear_to_srgb() if palette_switch else Color.WHITE),"sleeve factor")
        var before_ref:WeakRef=weakref(gallery.model)
        check(gallery.select_profile("cloth"),"cloth imported")
        check(before_ref.get_ref()==null,"old model released")
        check(gallery.profile=="cloth","cloth profile")
        check(gallery.player.assigned_animation=="OpenHandsLift" and absf(gallery.player.current_animation_position-.62)<.001 and not gallery.player.is_playing(),"clip and phase unchanged")
        check(gallery.skeleton.get_bone_count()==skeleton_count,"rig unchanged")
        var candidate:=snapshot(gallery.model)
        check(initial.keys()==candidate.keys(),"same material groups")
        for key in initial:
            check(initial[key].arrays==candidate[key].arrays,"same actual geometry/skin arrays "+str(key))
        check(initial["Human.male_casualsuit01"].color==candidate["Human.male_casualsuit01"].color,"same actual sleeve texels")
        check(initial["Human.body"].color!=candidate["Human.body"].color and candidate["Human.body"].normals,"cloth actual texture differs")
        check(gallery.costume_override.albedo_color.is_equal_approx(Color(.78,.65,.49,1).linear_to_srgb() if palette_switch else Color.WHITE),"palette preserved")
        var old:WeakRef=weakref(gallery.model)
        check(gallery.select_profile("fine"),"rollback")
        check(old.get_ref()==null,"cloth model released")
        check(snapshot(gallery.model)==initial,"exact fine material and arrays rollback")
    check(not gallery.select_profile("unknown"),"invalid profile")
    check(gallery.profile=="fine","unchanged invalid selection")
    gallery.player.play("OpenHandsIdle")
    gallery.player.seek(.3,true)
    check(gallery.select_profile("cloth"),"playing profile switch")
    check(gallery.player.is_playing() and gallery.player.assigned_animation=="OpenHandsIdle" and absf(gallery.player.current_animation_position-.3)<.001,"playing clip, phase and playing flag")
    gallery.free()
    print("CLOTH_HAND_CONTRACT ",count-failures,"/",count)
    quit(1 if failures else 0)
