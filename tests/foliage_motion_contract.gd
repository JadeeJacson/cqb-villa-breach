extends SceneTree
const Gallery := preload("res://scripts/lab/foliage_motion/gallery.gd")
const Scene := preload("res://scenes/labs/foliage_motion.tscn")
const Rosette := preload("res://scripts/world/materials/rooted_rosette.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, message: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FOLIAGE_MOTION_FAIL ",message)

func run() -> void:
    var lab := Scene.instantiate()
    root.add_child(lab)
    var mesh: ArrayMesh=lab.specimen.mesh
    var arrays := mesh.surface_get_arrays(0)
    var positions: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var uvs: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    var original := Rosette.create(Gallery.SIZE,Gallery.SOIL,Color("#385746"),Color("#668060"),27)
    check(arrays==original.mesh.surface_get_arrays(0),"actual source geometry and attributes unchanged")
    check(original.material_override==Rosette.foliage_material(),"original standard material remains")
    original.free()
    check(positions.size()==450 and mesh.surface_get_array_index_len(0)==1620,"unchanged 540 source triangles")
    var envelope := mesh.get_aabb().grow(Gallery.CULL_MARGIN)
    var max_sway:=0.0
    var root_count:=0
    var max_tip:=0.0
    # This exercises the CPU reference, not pixels or GPU shader execution.
    for index in positions.size():
        var point:=positions[index]
        var uv:=uvs[index]
        if is_zero_approx(uv.y): root_count+=1
        check(Gallery.offset_at(point,uv,0.0,PI)==Vector3.ZERO,"zero arm reproduces exact position")
        for sample in 16:
            var phase:=TAU*sample/16.0
            var offset:=Gallery.offset_at(point,uv,Gallery.MAX_SWAY,phase)
            max_sway=maxf(max_sway,offset.length())
            if is_equal_approx(uv.y,1.0): max_tip=maxf(max_tip,offset.length())
            check(offset.length()<=Gallery.MAX_SWAY+.000001 and offset.y==0.0,"bounded local displacement")
            check(envelope.has_point(point+offset),"inside conservatively expanded decorative bounds")
            if is_zero_approx(uv.y):
                check(offset==Vector3.ZERO,"every actual root fixed")
        var a:=Gallery.offset_at(point,uv,Gallery.MAX_SWAY,0.0)
        var b:=Gallery.offset_at(point,uv,Gallery.MAX_SWAY,PI)
        check((a+b).length()<.000001,"opposite fixed phases")
    check(root_count>0 and is_equal_approx(max_tip,.025),"actual rooted tips reach 25mm")
    check(Gallery.offset_at(Vector3.ZERO,Vector2(0,1),1.0,0).length()<=.0250001,"amplitude guard")
    check(Gallery.offset_at(Vector3.ZERO,Vector2(0,1),-1.0,0)==Vector3.ZERO,"negative amplitude guard")
    var still_camera: Transform3D=lab.camera.transform
    var initial_material: ShaderMaterial=lab.material
    check(lab.mode=="still" and lab.material.shader==Gallery.Sway,"baseline shader")
    for name in Gallery.MODES:
        var config: Dictionary=lab.select_mode(name)
        for key in ["amplitude_m","animate","fixed_phase"]:
            check(lab.material.get_shader_parameter(key)==config[key],"shader parameter assignment")
        check(lab.specimen.mesh==mesh and lab.specimen.material_override==initial_material,"unchanged mesh and shader")
        check(lab.camera.transform==still_camera and is_equal_approx(lab.camera.fov,35),"unchanged camera")
    check(lab.select_mode("invalid").mode=="still","invalid mode rollback")
    check(is_equal_approx(lab.specimen.extra_cull_margin,Gallery.CULL_MARGIN),"bounded local cull margin")
    check(lab.find_children("*","CollisionObject3D",true,false).is_empty(),"no physics")
    check(lab.find_children("*","MeshInstance3D",true,false).size()==2 and not lab.is_processing(),"only plant and pot; no frame script")
    check(mesh.surface_get_arrays(0)==arrays,"no CPU mutation")
    print("FOLIAGE_MOTION_EVIDENCE ",JSON.stringify({"vertices":positions.size(),"triangles":540,"root_vertices":root_count,"phase_samples":16,"max_cpu_displacement_m":max_sway,"max_cpu_tip_m":max_tip,"cull_margin_m":Gallery.CULL_MARGIN}))
    lab.free()
    print("FOLIAGE_MOTION_CONTRACT checks=%d failures=%d"%[checks,failures])
    quit(0 if failures==0 else 1)
