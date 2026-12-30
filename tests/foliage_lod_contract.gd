extends SceneTree
const Gallery := preload("res://scripts/lab/foliage_lod/gallery.gd")
const Scene := preload("res://scenes/labs/foliage_lod.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, message: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FOLIAGE_LOD_FAIL ",message)

func run() -> void:
    var lab := Scene.instantiate()
    root.add_child(lab)
    var source: Array=lab.full_mesh.surface_get_arrays(0)
    var low: Array=lab.reduced_mesh.surface_get_arrays(0)
    var full_indices: PackedInt32Array=source[Mesh.ARRAY_INDEX]
    var low_indices: PackedInt32Array=low[Mesh.ARRAY_INDEX]
    var retained := Gallery.reduced_indices(source)
    check(full_indices.size()==1620 and low_indices.size()==540,"540 to 180 triangles")
    check(low_indices.size()==retained.size(),"each retained corner present")
    var max_normal_error := 0.0
    for corner in retained.size():
        var high_i: int=retained[corner]
        var low_i: int=low_indices[corner]
        check(source[Mesh.ARRAY_VERTEX][high_i].is_equal_approx(low[Mesh.ARRAY_VERTEX][low_i]),"retained position")
        check(source[Mesh.ARRAY_TEX_UV][high_i].is_equal_approx(low[Mesh.ARRAY_TEX_UV][low_i]),"retained UV")
        check(source[Mesh.ARRAY_COLOR][high_i].is_equal_approx(low[Mesh.ARRAY_COLOR][low_i]),"retained color")
        max_normal_error=maxf(max_normal_error,source[Mesh.ARRAY_NORMAL][high_i].distance_to(low[Mesh.ARRAY_NORMAL][low_i]))
    check(max_normal_error<.001,"retained normals within packing tolerance")
    var max_curve_error := 0.0
    # Chord error at skipped longitudinal rows, both strip sides and ridge.
    for leaf in 15:
        for row in range(0,9,3):
            for side in 2:
                var first := (leaf*9+row)*12+side*6
                var last := (leaf*9+row+2)*12+side*6
                for offset in [0,5]:
                    var start: Vector3=source[Mesh.ARRAY_VERTEX][full_indices[first+offset]]
                    var end_offset: int=1 if offset==0 else 2
                    var end: Vector3=source[Mesh.ARRAY_VERTEX][full_indices[last+end_offset]]
                    for skipped in [1,2]:
                        var original: Vector3=source[Mesh.ARRAY_VERTEX][full_indices[first+skipped*12+offset]]
                        max_curve_error=maxf(max_curve_error,original.distance_to(start.lerp(end,float(skipped)/3)))
    check(max_curve_error<.05,"skipped row chord error below 50 mm")
    var original_material: Material=lab.sample.material_override
    var fixed_camera: Transform3D=lab.camera.transform
    lab.select_mode("reduced")
    check(lab.sample.mesh==lab.reduced_mesh and lab.camera.transform==fixed_camera,"fixed view reduced arm")
    lab.select_mode("full")
    check(lab.sample.mesh==lab.full_mesh,"baseline restored")
    lab.select_mode("auto")
    for entry in [[3.0,false],[5.0,false],[5.5,false],[5.75,true],[5.0,true],[4.5,true],[4.25,false],[5.0,false]]:
        lab.select_distance(entry[0])
        check(lab.reduced==entry[1] and lab.sample.mesh==(lab.reduced_mesh if entry[1] else lab.full_mesh),"out-and-back hysteresis")
        check(lab.sample.material_override==original_material and is_equal_approx(lab.camera.fov,35),"same material and lens")
    check(lab.find_children("*","CollisionObject3D",true,false).is_empty(),"isolated decorative scene only")
    check(lab.find_children("*","MeshInstance3D",true,false).size()==2,"one plant and one vessel, no duplicate visible arms")
    check(not lab.is_processing(),"no per-frame script")
    lab.select_mode("invalid")
    check(lab.mode=="full" and lab.sample.mesh==lab.full_mesh,"safe default")
    print("FOLIAGE_LOD_EVIDENCE ",JSON.stringify({"full_triangles":full_indices.size()/3,"reduced_triangles":low_indices.size()/3,"max_sampled_chord_error_m":max_curve_error,"max_retained_normal_error":max_normal_error,"full_vertices":source[Mesh.ARRAY_VERTEX].size(),"reduced_vertices":low[Mesh.ARRAY_VERTEX].size()}))
    lab.free()
    print("FOLIAGE_LOD_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
