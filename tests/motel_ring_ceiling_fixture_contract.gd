extends Node3D
const Fixtures=preload("res://scripts/motel_ring/ceiling_fixtures.gd")
const LEVEL="res://data/levels/motel_ring/motel.level.json"
const GEO="res://data/levels/motel_ring/motel.geometry.json"
var checks:=0
var failures:=0

func check(ok: bool,label: String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("MOTEL_FIXTURE_FAIL ",label)

func _ready()->void:
    var saved:=OS.get_environment("CQB_MOTEL_MOUNTED_FIXTURES")
    var level: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(LEVEL))
    var geo: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(GEO))
    var original:=Fixtures.new()
    var candidate:=Fixtures.new()
    var old_meshes:={}
    var old_materials:={}
    var new_meshes:={}
    var new_materials:={}
    var old_count:=0
    var new_count:=0
    var refused:=0
    var min_gap:=INF
    var max_gap:=0.0
    for room in level.rooms:
        # Same room selection and original visual center as preview.decorate.
        if room.get("outdoor",false) or room.purpose not in ["guest_room","guest_alcove","bathroom","service","lobby","office","dining","lounge","hall","stairwell","corridor"]:
            continue
        var floor_y: float=0 if room.floor=="f1" else 3.3
        var center:=Vector3((room.bounds[0]+room.bounds[1])*.5,floor_y+2.65,(room.bounds[2]+room.bounds[3])*.5)
        OS.set_environment("CQB_MOTEL_MOUNTED_FIXTURES","0")
        var old:=original.make(geo.slabs,center)
        add_child(old)
        old_count+=1
        old_meshes[old.mesh.get_instance_id()]=true
        old_materials[old.material_override.get_instance_id()]=true
        check(old.position.is_equal_approx(center),"rollback original location")
        OS.set_environment("CQB_MOTEL_MOUNTED_FIXTURES","1")
        var new:=candidate.make(geo.slabs,center)
        if new==null:
            refused+=1
            check(Fixtures.underside(geo.slabs,center)==null,"unmounted fixture safely refused")
            continue
        add_child(new)
        new_count+=1
        new_meshes[new.mesh.get_instance_id()]=true
        new_materials[new.material_override.get_instance_id()]=true
        check(is_equal_approx(new.position.x,center.x) and is_equal_approx(new.position.z,center.z),"unchanged horizontal placement")
        check(new.mesh.size==old.mesh.size,"same authored diffuser dimensions")
        check(new.material_override.albedo_color==old.material_override.albedo_color and new.material_override.emission==old.material_override.emission and new.material_override.roughness==old.material_override.roughness,"existing visual palette")
        var y: float=new.position.y+Fixtures.SIZE.y*.5-Fixtures.CONTACT
        var footprint: Vector3=new.mesh.size*.5
        var attached:=false
        for slab in geo.slabs:
            if is_equal_approx(float(slab.min[1]),y) and new.position.x-footprint.x>=slab.min[0] and new.position.x+footprint.x<=slab.max[0] and new.position.z-footprint.z>=slab.min[2] and new.position.z+footprint.z<=slab.max[2]:
                attached=true
                break
        check(attached,"actual authored underside contact")
        min_gap=minf(min_gap,y-center.y)
        max_gap=maxf(max_gap,y-center.y)
    check(old_count==72,"actual original diffuser count")
    check(new_count==71 and refused==1,"only supported diffusers retained")
    check(old_meshes.size()==72 and old_materials.size()==72,"old per-instance resource allocation")
    check(new_meshes.size()==1 and new_materials.size()==1,"one shared live mesh and material")
    check(is_equal_approx(min_gap,.45) and is_equal_approx(max_gap,.45),"actual source ceiling gaps")
    # Synthetic support controls: reject a too-narrow slab, missing slab,
    # or a distant upper floor; choose nearest complete support.
    var center:=Vector3(0,2.65,0)
    check(Fixtures.underside([],center)==null,"no slab")
    check(Fixtures.underside([{"min":[-.1,3.1,-2],"max":[.1,3.3,2]}],center)==null,"partial footprint")
    check(Fixtures.underside([{"min":[-2,6.4,-2],"max":[2,6.6,2]}],center)==null,"distant slab")
    check(is_equal_approx(float(Fixtures.underside([{"min":[-2,3.5,-2],"max":[2,3.7,2]},{"min":[-2,3.1,-2],"max":[2,3.3,2]}],center)),3.1),"nearest valid underside")
    OS.unset_environment("CQB_MOTEL_MOUNTED_FIXTURES")
    var default_fixture:=candidate.make([{"min":[-2,3.1,-2],"max":[2,3.3,2]}],center)
    check(default_fixture!=null and default_fixture.mesh.get_instance_id() in new_meshes,"default candidate")
    if default_fixture!=null: default_fixture.free()
    if saved.is_empty(): OS.unset_environment("CQB_MOTEL_MOUNTED_FIXTURES")
    else: OS.set_environment("CQB_MOTEL_MOUNTED_FIXTURES",saved)
    print("MOTEL_FIXTURE_EVIDENCE ",JSON.stringify({"old":old_count,"new":new_count,"unsupported":refused,"old_meshes":old_meshes.size(),"new_meshes":new_meshes.size(),"old_materials":old_materials.size(),"new_materials":new_materials.size(),"source_gap_m":[min_gap,max_gap]}))
    print("MOTEL_FIXTURE_CONTRACT checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
