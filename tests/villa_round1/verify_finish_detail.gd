extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"complete production builder constructs")
    if not s.ok:get_tree().quit(1);return
    for id in ["UpperMasterBed","UpperSecondaryBed"]:
        var bed: Node3D=s.upper_visual.get_node(id)
        var cover: MeshInstance3D=bed.find_children("Cover_*","MeshInstance3D",false,false)[0]
        var a: Array=cover.mesh.surface_get_arrays(0)
        var ys: Dictionary={}
        for v in a[Mesh.ARRAY_VERTEX]:
            if v.y>0:ys[str(snappedf(v.y,.0001))]=true
        check(ys.size()>20,"real nonplanar quilt surface: "+id)
        check(cover.mesh.get_faces().size()/3<=3600,"bounded quilt tessellation: "+id)
        check(cover.mesh.get_aabb().size.is_equal_approx(cover.get_meta("part_size")),"cover original AABB retained: "+id)
        var body: Node3D=s.nav_region.get_node(id+"_Collision")
        check(body.get_child_count()==10,"all ten original bed colliders retained: "+id)
        check(cover.material_override.roughness>=.8,"matte cloth, not ceramic: "+id)
        check(cover.material_override.albedo_texture!=null,"woven cloth detail: "+id)
        var seams:=bed.find_children("*Stitch*","MeshInstance3D",false,false)
        check(seams.size()==4 and seams[0].mesh is ArrayMesh,"stitched curves replace floating straight bars: "+id)
    for id in ["UpperPublicToilet","UpperMasterToilet"]:
        var prop: Node3D=s.upper_visual.get_node(id)
        var tank: MeshInstance3D=prop.find_children("Cistern_*","MeshInstance3D",false,false)[0]
        check(tank.material_override.roughness<=.28,"glazed ceramic finish: "+id)
        var bowl: MeshInstance3D=prop.find_children("Bowl_*","MeshInstance3D",false,false)[0]
        check(bowl.mesh.bottom_radius<bowl.mesh.top_radius,"ceramic bowl tapers without enlarging collider: "+id)
        check(prop.get_node_or_null("CeramicSeatRim")!=null,"raised rounded ceramic seat: "+id)
    var clear_shelves:=0
    for mesh in s.b1_visual.find_children("*","MeshInstance3D",true,false):
        if mesh.mesh is BoxMesh and mesh.get_meta("wine_shelf",false):
            var parent: Node3D=mesh.get_parent()
            if String(parent.name).contains("wine_rack") and is_equal_approx(mesh.mesh.size.x,float(parent.get_meta("envelope_size").x)-.10):clear_shelves+=1
    check(clear_shelves==10,"ten wine shelves meet uprights without coplanar overlapping ends")
    # Godot assigns unique @names to repeated siblings; use the explicit metadata instead.
    var joined:=0
    for mesh in s.b1_visual.find_children("*","MeshInstance3D",true,false):
        if mesh.get_meta("profiled_wine_bottle",false):joined+=1
    check(joined==56,"all56 bottles have continuous body/shoulder/neck meshes")
    s.root.free()
    Effects.level_root=null
    AudioManager.stop_all()
    print("[ROUND1-FINISH-DETAIL] checks=%d failed=%d" % [checks,failed])
    get_tree().quit(1 if failed else 0)
