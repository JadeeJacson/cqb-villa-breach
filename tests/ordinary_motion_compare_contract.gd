extends SceneTree
var checks := 0
var failures := 0

func check(condition: bool, name: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        printerr("FAIL " + name)

func _initialize() -> void:
    call_deferred("run")

func snapshot(skeleton: Skeleton3D) -> Array[Quaternion]:
    var values: Array[Quaternion] = []
    skeleton.force_update_all_bone_transforms()
    for bone in skeleton.get_bone_count():
        values.append(skeleton.get_bone_pose_rotation(bone))
    return values

func max_delta(before: Array[Quaternion], after: Array[Quaternion]) -> float:
    var largest := 0.0
    for index in before.size():
        largest = maxf(largest, rad_to_deg(before[index].angle_to(after[index])))
    return largest

func capture(gallery, blend: bool) -> Array:
    check(gallery.restart(blend), "restart display")
    var snapshots: Array = [snapshot(gallery.skeleton)]
    for frame in range(1, 109):
        gallery.advance_demo(1.0 / 18.0)
        snapshots.append(snapshot(gallery.skeleton))
    check(not gallery.running and is_equal_approx(gallery.time_seconds,6.0), "exact stop at six seconds")
    return snapshots

func run() -> void:
    var gallery = load("res://scenes/labs/ordinary_motion_compare.tscn").instantiate()
    root.add_child(gallery)
    gallery.automatic = false
    check(gallery.model != null, "actual GLB loaded")
    if gallery.model == null:
        quit(1)
        return
    check(gallery.skeleton.get_bone_count() == 53, "original skeleton")
    check(gallery.model.find_children("*","MeshInstance3D",true,false).size() == 9,"original meshes")
    check(gallery.model.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics actor")
    var direct := capture(gallery, false)
    var blend := capture(gallery, true)
    for boundary in [27,81]:
        var cut_step := max_delta(direct[boundary-1], direct[boundary])
        var smooth_step := max_delta(blend[boundary-1], blend[boundary])
        var cut_peak := 0.0
        var smooth_peak := 0.0
        for frame in range(boundary, boundary+8):
            cut_peak = maxf(cut_peak,max_delta(direct[frame-1],direct[frame]))
            smooth_peak = maxf(smooth_peak,max_delta(blend[frame-1],blend[frame]))
        print("MOTION_BOUNDARY ",boundary/18.0," cut=",cut_step," blend=",smooth_step," cut_peak=",cut_peak," blend_peak=",smooth_peak)
        check(cut_step > 5.0, "source discontinuity measurable")
        check(smooth_step < cut_step, "blend reduces boundary angular jump")
        check(smooth_peak < cut_peak, "blend reduces local peak")
        check(max_delta(direct[boundary+8],blend[boundary+8]) < 0.1,"same source phase after blend")
    gallery.free()
    await process_frame
    print("ORDINARY_MOTION_COMPARE_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
