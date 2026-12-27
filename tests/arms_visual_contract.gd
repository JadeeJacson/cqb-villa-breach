extends SceneTree
var checks:=0
var failures:=0
func check(condition: bool,message: String) -> void:
    checks+=1
    if not condition:
        failures+=1
        printerr("FAIL ",message)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var scene=load("res://scenes/labs/arms_visual.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    check(scene.model!=null,"real asset loaded")
    if scene.model!=null:
        check(scene.skeleton.get_bone_count()==50,"source skeleton")
        check(scene.model.find_children("*","MeshInstance3D",true,false).size()==1,"one arm mesh")
        check(Array(scene.player.get_animation_list())==["Idle","Walk"],"ordinary clips only")
        check(scene.player.current_animation=="Idle","starts idle")
        scene.select_clip("Walk")
        scene.player.advance(.5)
        check(scene.player.current_animation=="Walk" and scene.player.current_animation_position>0,"ordinary walk animation")
        for bone in 50:
            check(scene.skeleton.get_bone_pose_rotation(bone).is_finite(),"finite pose")
        check(not scene.select_clip("unapproved"),"unknown clip rejected")
        scene.select_clip("Idle")
        scene.player.advance(.4)
        check(scene.player.current_animation=="Idle","returns idle")
        scene.set_detail(true)
        check(scene.detail_view and is_equal_approx(scene.camera.fov,42),"external art view")
        scene.set_detail(false)
        check(not scene.detail_view and is_equal_approx(scene.camera.fov,76),"fixed near view")
    check(scene.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics or held objects")
    var empty=load("res://scripts/lab/arms_visual/gallery.gd").new()
    check(not empty.load_asset("res://missing-arms.glb"),"missing gracefully rejected")
    empty.free()
    scene.free()
    await process_frame
    print("ARMS_VISUAL_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
