extends SceneTree
var checks:=0
var failures:=0
func check(condition: bool, message: String) -> void:
    checks+=1
    if not condition:
        failures+=1
        printerr("FAIL ", message)
func _initialize() -> void:
    call_deferred("run")
func run() -> void:
    var scene=load("res://scenes/labs/character_visual.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    check(scene.models.size()==2,"two neutral models")
    check(scene.players.size()==2,"two animation players")
    check(scene.skeletons.size()==2,"two skeletons")
    if scene.models.size()==2:
        for index in 2:
            check(scene.skeletons[index].get_bone_count()==53,"actual source rig")
            check(scene.models[index].find_children("*","MeshInstance3D",true,false).size()==1,"actual skinned mesh")
            check(scene.players[index].get_animation_list().size()==4,"neutral allowlist")
            check(scene.players[index].current_animation=="Idle_Loop","starts idle")
            check(scene.players[index].get_animation("Walk_Loop").loop_mode==Animation.LOOP_LINEAR,"walk loops")
        scene.select_clip("Walk_Loop")
        for player in scene.players:
            player.advance(.15)
        check(scene.players[0].current_animation=="Walk_Loop","direct switches")
        check(scene.players[1].current_animation=="Walk_Loop","blend switches")
        var maximum_difference:=0.0
        for bone in 53:
            var direct_pose: Quaternion=scene.skeletons[0].get_bone_pose_rotation(bone)
            var blended_pose: Quaternion=scene.skeletons[1].get_bone_pose_rotation(bone)
            check(direct_pose.is_finite() and blended_pose.is_finite(),"finite bone pose")
            maximum_difference=maxf(maximum_difference,direct_pose.angle_to(blended_pose))
        print("CROSSFADE_NONZERO_DELTA_RAD=%.6f"%maximum_difference)
        check(maximum_difference>.01,"crossfade changes actual bone pose during transition")
        for player in scene.players:
            player.advance(.6)
        check(scene.players[1].current_animation_position>0,"animation advances")
        var settled_difference:=0.0
        for bone in 53:
            settled_difference=maxf(settled_difference,scene.skeletons[0].get_bone_pose_rotation(bone).angle_to(scene.skeletons[1].get_bone_pose_rotation(bone)))
        print("CROSSFADE_SETTLED_DELTA_RAD=%.6f"%settled_difference)
        check(settled_difference<.01,"crossfade converges to direct pose")
        check(scene.players[0].get_animation("Idle_Loop")==scene.players[1].get_animation("Idle_Loop"),"shared animation resource")
        check(not scene.select_clip("unapproved"),"reject unlisted clip")
        check(scene.active_clip=="Walk_Loop","invalid selection preserves state")
        scene.set_close_view(true)
        check(scene.close_view and is_equal_approx(scene.camera.size,2.5),"close view")
        scene.set_close_view(false)
        check(is_equal_approx(scene.camera.size,4.4),"wide view")
        scene.select_clip("Idle_Loop")
        for player in scene.players:
            player.advance(.8)
        check(scene.active_clip=="Idle_Loop","returns idle")
    check(scene.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics bodies")
    var empty_gallery=load("res://scripts/lab/character_visual/gallery.gd").new()
    check(not empty_gallery.load_models("res://missing-character.glb"),"missing asset gracefully rejected")
    empty_gallery.free()
    root.remove_child(scene)
    scene.free()
    await process_frame
    print("CHARACTER_VISUAL_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
