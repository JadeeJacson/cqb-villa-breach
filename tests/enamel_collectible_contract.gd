extends SceneTree
const GALLERY=preload("res://scripts/lab/enamel_collectible/gallery.gd")
var checks:=0
var failures:=0
func check(condition:bool,detail:String) -> void:
    checks+=1
    if not condition:
        failures+=1
        printerr("ENAMEL ART FAIL: ",detail)
func _initialize() -> void:
    call_deferred("verify")

func inspect_model(model:Node3D) -> Dictionary:
    var count:=0
    var tris:=0
    var box:=AABB()
    var first:=true
    var textured:=0
    var materials:Dictionary={}
    for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        count+=1
        var relative:=model.global_transform.affine_inverse()*mesh.global_transform
        var bounds:=relative*mesh.get_aabb()
        if first:
            box=bounds
            first=false
        else:box=box.merge(bounds)
        for i in mesh.mesh.get_surface_count():
            var arrays:=mesh.mesh.surface_get_arrays(i)
            var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
            var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            tris+=int((indices.size() if not indices.is_empty() else vertices.size())/3.0)
            var material:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
            if material!=null and material.albedo_texture!=null:
                textured+=1
                check(material.normal_enabled and material.normal_texture!=null,"PBR normal source present")
                check(material.albedo_texture.get_width()==512 and material.albedo_texture.get_height()==512,"albedo texture size")
                check(material.normal_texture.get_width()==512 and material.normal_texture.get_height()==512,"normal texture size")
                materials[material.resource_name]=[material.albedo_texture.get_image().get_data().hex_encode().sha256_text(),material.normal_texture.get_image().get_data().hex_encode().sha256_text(),material.metallic,material.roughness,material.normal_scale]
    return {"triangles":tris,"mesh_groups":count,"bounds":box,"textured":textured,"materials":materials}

func verify() -> void:
    var gallery=GALLERY.new()
    root.add_child(gallery)
    await process_frame
    check(gallery.model!=null,"high loaded")
    var high:=inspect_model(gallery.model)
    print("ENAMEL actual high: ",high)
    check(high.triangles==7520 and high.mesh_groups==6 and high.textured==3,"high budget")
    check(absf(high.bounds.position.y)<.00001,"base sits at local zero")
    gallery.set_time(1.45)
    check(absf(gallery.mount.rotation_degrees.y-gallery.angle_at(1.45))<.0001,"new art rotation")
    var old:WeakRef=weakref(gallery.model)
    check(gallery.select_profile("low"),"low loaded")
    check(old.get_ref()==null,"old released")
    var low:=inspect_model(gallery.model)
    print("ENAMEL actual low: ",low)
    check(low.triangles==1160 and low.mesh_groups==6 and low.textured==3,"low budget")
    check(high.bounds.is_equal_approx(low.bounds),"same bounds")
    check(high.materials==low.materials,"same actual albedo+normal texels and PBR settings")
    check(absf(gallery.playhead-1.45)<.0001 and absf(gallery.mount.rotation_degrees.y-gallery.angle_at(1.45))<.0001,"quality switch phase stable")
    for key in gallery.KEYS:
        check(absf(gallery.angle_at(key.x)-key.y)<.00001,"new prop rotation keys")
    check(absf(gallery.angle_at(-1)+28)<.00001 and absf(gallery.angle_at(9))<.00001,"timeline clamped")
    check(gallery.select_view("hands"),"actual hand view loaded")
    check(gallery.hand_player!=null and gallery.pedestal!=null,"support and existing hand player")
    check(gallery.mount.position.is_equal_approx(Vector3(0,1.10,.56)),"object is supported fixed position")
    check(gallery.hand_player.assigned_animation=="OpenHandsIdle" and absf(gallery.hand_player.current_animation_position-1.45)<.001 and not gallery.hand_player.is_playing(),"existing hand clip evaluated at preview phase")
    gallery.set_time(3.0)
    check(gallery.hand_player.assigned_animation=="OpenHandsLift" and absf(gallery.hand_player.current_animation_position-1)<.001,"existing lift paired with new art track")
    check(gallery.mount.position.is_equal_approx(Vector3(0,1.10,.56)),"position held over supported art rotation")
    check(gallery.select_profile("high"),"quality switch in view")
    check(absf(gallery.playhead-3)<.001 and gallery.hand_player.assigned_animation=="OpenHandsLift","phase survives quality swap")
    check(gallery.find_children("*","CollisionObject3D",true,false).is_empty(),"no physics or player bodies")
    var hand_ref:WeakRef=weakref(gallery.hands)
    var support_ref:WeakRef=weakref(gallery.pedestal)
    check(gallery.select_view("product"),"product rollback")
    check(hand_ref.get_ref()==null and support_ref.get_ref()==null,"hand and support released")
    check(gallery.mount.position.is_equal_approx(Vector3.ZERO),"product support local zero")
    check(not gallery.select_view("unknown") and not gallery.select_profile("unknown"),"reject invalid gallery selections")
    gallery.free()
    print("ENAMEL_COLLECTIBLE_CONTRACT ",checks-failures,"/",checks)
    quit(1 if failures else 0)
