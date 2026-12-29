extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FAIL ",label)
func _initialize()->void:
    call_deferred("run")
func inspect(model:Node3D,expected_triangles:int)->AABB:
    var meshes:=model.find_children("*","MeshInstance3D",true,false)
    check(meshes.size()==4,"four material groups")
    check(model.find_children("*","PhysicsBody3D",true,false).is_empty(),"no collision or actor")
    var total:=0
    var textures:=0
    var bounds:=AABB()
    var first:=true
    for node:MeshInstance3D in meshes:
        var candidate:=node.global_transform*node.get_aabb()
        bounds=candidate if first else bounds.merge(candidate)
        first=false
        for surface in node.mesh.get_surface_count():
            var arrays:=node.mesh.surface_get_arrays(surface)
            total+=arrays[Mesh.ARRAY_INDEX].size()/3
            var material:=node.mesh.surface_get_material(surface) as StandardMaterial3D
            check(material!=null,"actual PBR material")
            if material!=null and material.albedo_texture!=null:
                textures+=1
                check(material.normal_enabled and material.normal_texture!=null,"actual scan normal")
                check(material.roughness_texture!=null and material.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN,"actual scan ORM roughness")
    check(total==expected_triangles,"actual geometry budget")
    check(textures==3,"three actual scan PBR materials")
    return bounds
func run()->void:
    var scene=load("res://scenes/labs/retail_counter_art.tscn").instantiate()
    root.add_child(scene)
    check(scene.art!=null,"actual high GLB")
    if scene.art==null:
        quit(1)
        return
    var high:=inspect(scene.art,5264)
    check(scene.choose_quality("low"),"actual low GLB")
    var low:=inspect(scene.art,1232)
    check(high.position.distance_to(low.position)<.001 and high.size.distance_to(low.size)<.001,"matching outer bounds")
    scene.choose_view(true)
    check(scene.detail and scene.camera.size<1.5,"fixed detail view")
    check(scene.choose_quality("high"),"original restored")
    check(scene.quality=="high" and scene.detail,"detail preserved")
    check(not scene.choose_quality("unknown"),"invalid selection rejected")
    scene.free()
    await process_frame
    print("RETAIL_COUNTER_ART_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
