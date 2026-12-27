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
func run()->void:
    var scene=load("res://scenes/labs/dressed_character.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    check(scene.model!=null,"actual clothed GLB loaded")
    if scene.model!=null:
        check(scene.skeleton.get_bone_count()==53,"actual game engine rig")
        var meshes=scene.model.find_children("*","MeshInstance3D",true,false)
        check(meshes.size()==9,"all character parts present")
        var triangles:=0
        var opaque:=0
        var textured:=0
        for node:MeshInstance3D in meshes:
            check(node.mesh!=null,"mesh resource")
            check(node.skin!=null,"bound to skin")
            for surface in node.mesh.get_surface_count():
                var arrays:=node.mesh.surface_get_arrays(surface)
                triangles+=(arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
                var material:=node.mesh.surface_get_material(surface) as StandardMaterial3D
                check(material!=null,"PBR material")
                if material!=null:
                    if material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED: opaque+=1
                    if material.albedo_texture!=null:textured+=1
        print("DRESSED_MODEL triangles=%d opaque=%d textured=%d"%[triangles,opaque,textured])
        check(triangles==47214,"source triangle budget")
        check(opaque==4,"only verified opaque diffuse parts")
        check(textured==9,"nine textured materials")
        check(scene.select_view("portrait") and scene.camera.size<1.0,"portrait view")
        check(scene.select_view("back") and scene.camera.position.z<0,"back view")
        check(not scene.select_view("unknown") and scene.view=="back","unknown mode rejected")
        check(scene.select_view("full") and scene.camera.position.z>0,"full view restores")
        if FileAccess.file_exists(scene.FITTED):
            check(scene.fitted,"fitted candidate chosen")
            check(scene.select_view("ankles") and scene.camera.size<1.0,"fixed ankle view")
            var fitted_material:StandardMaterial3D
            for node:MeshInstance3D in scene.model.find_children("*","MeshInstance3D",true,false):
                if "shoes02" in node.name:
                    fitted_material=node.mesh.surface_get_material(0)
            check(fitted_material!=null and is_equal_approx(fitted_material.roughness,.58),"calibrated shoe roughness")
            check(scene.use_fitted(false) and not scene.fitted,"restore original")
            var baseline_material:StandardMaterial3D
            for node:MeshInstance3D in scene.model.find_children("*","MeshInstance3D",true,false):
                if "shoes02" in node.name:
                    baseline_material=node.mesh.surface_get_material(0)
            check(baseline_material!=null and is_equal_approx(baseline_material.roughness,.2),"original shoe material preserved")
            check(scene.use_fitted(true) and scene.fitted,"restore fitted")
            check(scene.model.find_children("*","MeshInstance3D",true,false).size()==9,"single fitted asset")
            check(scene.find_children("*","Skeleton3D",true,false).size()==1,"no duplicate rig")
    check(scene.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics/gameplay")
    var empty=load("res://scripts/lab/dressed_character/gallery.gd").new()
    check(not empty.load_asset("res://not-present.glb"),"missing asset graceful")
    empty.free()
    scene.free()
    await process_frame
    print("DRESSED_CHARACTER_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
