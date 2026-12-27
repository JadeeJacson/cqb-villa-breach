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
    var scene=load("res://scenes/labs/cosmetic_prop.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    check(scene.models.size()==2,"two original geometry levels")
    if scene.models.size()==2:
        check(scene.models[0].visible and not scene.models[1].visible,"only high visible")
        var high:int=scene.triangles(0)
        var low:int=scene.triangles(1)
        print("COSMETIC_PROP_TRIANGLES high=%d low=%d"%[high,low])
        check(high>low and low>0,"mesh reduction")
        var meshes:Array[MeshInstance3D]=[]
        for model in scene.models:
            var nodes=model.find_children("*","MeshInstance3D",true,false)
            check(nodes.size()==1,"one joined art model")
            meshes.append(nodes[0])
        check(meshes[0].mesh.get_surface_count()==5 and meshes[1].mesh.get_surface_count()==5,"stable material slots")
        check(meshes[0].mesh.get_aabb().size.distance_to(meshes[1].mesh.get_aabb().size)<.001,"equivalent outer dimensions")
        scene.select_lod(1)
        check(not scene.models[0].visible and scene.models[1].visible,"only low visible")
        check(not scene.select_lod(2) and scene.selected==1,"invalid LOD ignored")
        scene.set_spin(true)
        scene.animation.advance(2.0)
        check(absf(scene.pivot.rotation.y)>1.0,"actual display animation")
        scene.set_spin(false)
        var angle:float=scene.pivot.rotation.y
        for frame in 12:
            await process_frame
        check(not scene.animation.is_playing() and is_equal_approx(scene.pivot.rotation.y,angle),"paused display")
        scene.select_lod(0)
        check(scene.selected==0,"original detail restored")
    check(scene.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics or function")
    scene.free()
    await process_frame
    print("COSMETIC_PROP_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
