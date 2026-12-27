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
        if FileAccess.file_exists(scene.MOTION):
            check(scene.select_motion("Idle"),"ordinary motion asset")
            check(scene.player.current_animation=="Idle","idle started")
            var allowed=Array(scene.player.get_animation_list())
            allowed.sort()
            check(allowed==["Idle","Walk","Walk_Formal"],"only three ordinary clips")
            check(scene.skeleton.get_bone_count()==53,"motion preserves full skeleton")
            var moving_meshes=scene.model.find_children("*","MeshInstance3D",true,false)
            check(moving_meshes.size()==9,"motion preserves all nine mesh parts")
            var moving_triangles:=0
            for node:MeshInstance3D in moving_meshes:
                check(node.skin!=null,"motion mesh remains skinned")
                for surface in node.mesh.get_surface_count():
                    var arrays:=node.mesh.surface_get_arrays(surface)
                    moving_triangles+=(arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
            check(moving_triangles==47214,"motion preserves original geometry budget")
            check(is_equal_approx(scene.player.get_animation("Idle").length,2.5),"source idle duration")
            check(is_equal_approx(scene.player.get_animation("Walk").length,4.0/3.0),"source walk duration")
            var before:Quaternion=scene.skeleton.get_bone_pose_rotation(scene.skeleton.find_bone("upperarm_l"))
            scene.player.advance(.5)
            check(scene.player.current_animation_position>0,"actual animation advances")
            check(scene.select_motion("Walk"),"walk clip selected")
            scene.player.advance(.6)
            scene.skeleton.force_update_all_bone_transforms()
            var after:Quaternion=scene.skeleton.get_bone_pose_rotation(scene.skeleton.find_bone("upperarm_l"))
            check(before.angle_to(after)>.01,"real shoulder motion")
            check(is_equal_approx(scene.model.position.y,.0299),"fixed display offset only")
            check(scene.select_motion("Walk_Formal"),"third ordinary clip")
            for bone in scene.skeleton.get_bone_count():
                check(scene.skeleton.get_bone_pose_rotation(bone).is_finite(),"finite target pose")
            check(not scene.select_motion("unknown"),"unapproved clip ignored")
            for mode in ["conservative","conservative_low","conservative_far","compact"]:
                if FileAccess.file_exists(scene.BUDGET_PATHS[mode]):
                    scene.player.seek(.37,true)
                    check(scene.select_budget(mode),"prepared budget variant")
                    check(scene.budget_mode==mode and scene.active_motion=="Walk_Formal","same clip after budget switch")
                    check(is_equal_approx(scene.player.current_animation_position,.37),"same phase after budget switch")
                    check(scene.skeleton.get_bone_count()==53,"budget retains rig")
                    check(scene.model.find_children("*","MeshInstance3D",true,false).size()==9,"budget retains mesh parts")
                    var budget_triangles:=0
                    var oral_parts:=0
                    var normal_size:=Vector2i.ZERO
                    var hair_size:=Vector2i.ZERO
                    for mesh:MeshInstance3D in scene.model.find_children("*","MeshInstance3D",true,false):
                        var mat:=mesh.mesh.surface_get_material(0) as StandardMaterial3D
                        for surface in mesh.mesh.get_surface_count():
                            var arrays:=mesh.mesh.surface_get_arrays(surface)
                            var tri:int=(arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
                            budget_triangles+=tri
                            if mode in ["conservative_low","conservative_far"] and ("teeth_base" in mesh.name or "tongue01" in mesh.name):
                                oral_parts+=1
                                check(tri==(1780 if "teeth_base" in mesh.name else 224),"exact reduced oral mesh triangles")
                                var bone_indices:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
                                var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
                                var width:int=weights.size()/arrays[Mesh.ARRAY_VERTEX].size()
                                var head:int=scene.skeleton.find_bone("head")
                                var all_rigid:=true
                                for i in arrays[Mesh.ARRAY_VERTEX].size():
                                    var sum_head:=0.0
                                    for j in width:
                                        if bone_indices[i*width+j]==head:sum_head+=weights[i*width+j]
                                    if not is_equal_approx(sum_head,1.0):all_rigid=false
                                check(all_rigid,"oral LOD remains fully attached to head")
                        if "casualsuit01" in mesh.name and mat.normal_texture!=null:
                            normal_size=Vector2i(mat.normal_texture.get_width(),mat.normal_texture.get_height())
                        if "short01" in mesh.name and mat.albedo_texture!=null:
                            hair_size=Vector2i(mat.albedo_texture.get_width(),mat.albedo_texture.get_height())
                    var expected_triangles:=38315 if mode=="conservative_far" else (41650 if mode=="conservative_low" else 47214)
                    check(budget_triangles==expected_triangles,"expected geometry budget")
                    if mode in ["conservative_low","conservative_far"]:check(oral_parts==2,"exactly two regenerated mouth parts")
                    if mode=="conservative_far":
                        var garment_count:=0
                        for node:MeshInstance3D in scene.model.find_children("*","MeshInstance3D",true,false):
                            if "casualsuit01" not in node.name:continue
                            garment_count+=1
                            var arrays:=node.mesh.surface_get_arrays(0)
                            check(arrays[Mesh.ARRAY_INDEX].size()/3==13337,"garment selected reduced geometry")
                            var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
                            var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
                            var width:int=weights.size()/arrays[Mesh.ARRAY_VERTEX].size()
                            var valid:=true
                            for vertex in arrays[Mesh.ARRAY_VERTEX].size():
                                var total:=0.0
                                for slot in width:
                                    var index:int=vertex*width+slot
                                    total+=weights[index]
                                    if weights[index]<0 or (weights[index]>0 and (bones[index]<0 or bones[index]>=53)):valid=false
                                if absf(total-1.0)>.001:valid=false
                            check(valid,"all actual garment skin weights normalized and valid")
                        check(garment_count==1,"one selected garment mesh")
                    check(normal_size==Vector2i(2048,2048),"normal map resolution unchanged")
                    var expected_hair:=1024 if mode=="compact" else 2048
                    check(hair_size==Vector2i(expected_hair,expected_hair),"expected hair texture dimensions")
                    check(scene.select_budget("original"),"explicit return to original budget")
                    check(is_equal_approx(scene.player.current_animation_position,.37),"original phase restored")
            check(not scene.select_budget("unknown"),"unapproved budget rejected")
            check(scene.use_fitted(true) and scene.active_motion.is_empty(),"return static fitted")
            check(scene.find_children("*","Skeleton3D",true,false).size()==1,"one rig after motion")
    check(scene.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics/gameplay")
    var empty=load("res://scripts/lab/dressed_character/gallery.gd").new()
    check(not empty.load_asset("res://not-present.glb"),"missing asset graceful")
    empty.free()
    scene.free()
    await process_frame
    print("DRESSED_CHARACTER_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
