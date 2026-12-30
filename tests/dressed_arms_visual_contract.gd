extends SceneTree
var checks := 0
var failures := 0
func check(condition: bool, message: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        printerr("FAIL: " + message)

func _initialize() -> void:
    call_deferred("run")

func run() -> void:
    var gallery = load("res://scenes/labs/dressed_arms_visual.tscn").instantiate()
    root.add_child(gallery)
    check(gallery.model != null, "real GLB imported")
    if gallery.model == null:
        quit(1)
        return
    check(gallery.skeleton.get_bone_count() == 53, "original joints")
    check(gallery.model.find_children("*", "PhysicsBody3D", true, false).is_empty(), "no physics actors")
    var meshes: Array[Node] = gallery.model.find_children("*", "MeshInstance3D", true, false)
    check(meshes.size() == 2, "two art meshes")
    var triangles := 0
    var morph_meshes := 0
    for item in meshes:
        var mesh_instance := item as MeshInstance3D
        check(mesh_instance.skin != null, "skin present")
        if mesh_instance.mesh.get_blend_shape_count() == 13:
            morph_meshes += 1
        for surface in mesh_instance.mesh.get_surface_count():
            var arrays := mesh_instance.mesh.surface_get_arrays(surface)
            triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
            var material := mesh_instance.mesh.surface_get_material(surface) as StandardMaterial3D
            check(material != null and material.albedo_texture != null, "source texture present")
    check(triangles == 10620, "source triangle subset")
    check(morph_meshes == 1, "hand morphs retained")
    for clip in gallery.CLIPS:
        check(gallery.select_clip(clip), "clip selection")
        var animation: Animation = gallery.player.get_animation(clip)
        check(absf(animation.length - 2.0) < 0.01, "two-second duration")
        check(animation.get_track_count() == 28, "28 rotation tracks after engine constant-track pruning")
        for track in animation.get_track_count():
            check(animation.track_get_type(track) == Animation.TYPE_ROTATION_3D, "rotation only")
        var bone_index: int = gallery.skeleton.find_bone("lowerarm_l")
        gallery.player.seek(0.0, true)
        var first: Quaternion = gallery.skeleton.get_bone_pose_rotation(bone_index)
        gallery.player.seek(0.5 if clip == "OpenHandsIdle" else 1.0, true)
        var second: Quaternion = gallery.skeleton.get_bone_pose_rotation(bone_index)
        check(not first.is_equal_approx(second), "actual arm motion")
    check(not gallery.select_clip("unknown"), "invalid clip rejected")
    check(not gallery.load_art("res://missing.glb"), "missing file rejected")
    gallery.free()
    await process_frame
    print("DRESSED_ARMS_VISUAL_CONTRACT ", checks - failures, "/", checks)
    quit(0 if failures == 0 else 1)
