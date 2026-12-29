extends Node3D
const Builder=preload("res://scripts/motel_ring/site_builder.gd")
const Finish=preload("res://scripts/motel_ring/art_finish.gd")
const OldShader=preload("res://assets/motel_ring/finish.gdshader")
const ScanShader=preload("res://assets/motel_ring/finish_scan.gdshader")
const GEO="res://data/levels/motel_ring/motel.geometry.json"
const LEVEL="res://data/levels/motel_ring/motel.level.json"
var checks:=0
var failures:=0
class Host extends Node3D:
    var structure: Node3D
    var geo: Dictionary
    var level: Dictionary

func check(ok: bool, label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        printerr("MOTEL_SCAN_FAIL ",label)

func snapshot(world: Host) -> Dictionary:
    var visuals:={}
    var colliders:={}
    var body: Node=world.structure.get_node("Structure")
    for child in body.get_children():
        if child is MeshInstance3D:
            visuals[String(child.name)]=[child.transform,child.mesh.get_aabb(),child.mesh.get_faces().size(),child.material_override]
        elif child is MultiMeshInstance3D:
            visuals[String(child.name)]=[child.transform,child.multimesh.mesh.get_aabb(),child.multimesh.instance_count,child.material_override]
        elif child is CollisionShape3D:
            var value: Variant = child.shape.get_class()
            if child.shape is BoxShape3D: value=child.shape.size
            colliders[String(child.name)]=[child.transform,value]
    return {"visuals":visuals,"colliders":colliders}

func visit(candidate: bool, base: Dictionary) -> Dictionary:
    OS.set_environment("CQB_MOTEL_SCAN_FINISH","1" if candidate else "0")
    var world:=Host.new()
    add_child(world)
    world.geo=JSON.parse_string(FileAccess.get_file_as_string(GEO))
    world.level=JSON.parse_string(FileAccess.get_file_as_string(LEVEL))
    world.structure=Builder.new()
    world.structure.geometry_path=GEO
    world.structure.build_on_ready=false
    world.structure.create_preview_doors=false
    world.structure.materials=base
    world.add_child(world.structure)
    var counts: Dictionary=world.structure.build()
    check(counts.walls==world.geo.walls.size() and counts.slabs==world.geo.slabs.size(),"actual authored structure")
    var original:=snapshot(world)
    check(Finish.apply_structure(world)==12,"original finish group count")
    var result:=snapshot(world)
    check(original.colliders==result.colliders,"finish doesn't change shapes")
    check(original.visuals.keys()==result.visuals.keys(),"finish doesn't add/remove geometry")
    world.free()
    return result

func _ready() -> void:
    var saved:=OS.get_environment("CQB_MOTEL_SCAN_FINISH")
    var base:={}
    for key in ["wall_ext","wall_int","slab","roof","rail","stair","door","glass","frame"]: base[key]=StandardMaterial3D.new()
    var old:=visit(false,base)
    var candidate:=visit(true,base)
    check(old.colliders==candidate.colliders,"all original collision data identical")
    check(old.visuals.keys()==candidate.visuals.keys(),"exact same visual set")
    var counts:={0:0,2:0,3:0}
    var tile_count:=0
    var unchanged:=0
    for key in old.visuals:
        var before: Array=old.visuals[key]
        var after: Array=candidate.visuals[key]
        check(before.slice(0,3)==after.slice(0,3),"original geometry: "+key)
        var legacy: Material=before[3]
        var current: Material=after[3]
        if legacy is ShaderMaterial and legacy.shader==OldShader:
            var kind: int=legacy.get_shader_parameter("finish_kind")
            var expected:=ScanShader if counts.has(kind) else OldShader
            check(current is ShaderMaterial and current.shader==expected,"selected shader role: "+key)
            for param in ["base_color","lower_color","finish_kind","module","wall_band"]:
                check(current.get_shader_parameter(param)==legacy.get_shader_parameter(param),"authored parameter: "+key+" "+param)
            if counts.has(kind):
                counts[kind]+=1
                for slot in ["scan_albedo","scan_normal","scan_orm","plaster_albedo","plaster_normal","plaster_orm"]:
                    check(current.get_shader_parameter(slot) is Texture2D,"mapped texture "+slot)
                var expected_kind: String=Finish.SCAN_ROLES[kind][0]
                check(current.get_shader_parameter("scan_albedo").resource_path.ends_with(expected_kind+"_albedo.webp"),"correct role texture")
                check(current.get_shader_parameter("plaster_albedo").resource_path.ends_with("plaster_albedo.webp"),"ceiling plaster input")
            else:
                tile_count+=1
        else:
            check(legacy==current,"original untouched surface: "+key)
            unchanged+=1
    check(counts[0]==335,"wall/lintel/sill matches actual source; rails excluded")
    check(counts[2]==33,"guest/alcove/office carpet")
    check(counts[3]==9,"outside corridor/street concrete")
    check(tile_count>0 and unchanged>0,"tiles and roof/rails/windows preserved")
    OS.set_environment("CQB_MOTEL_SCAN_FINISH","0")
    check(Finish.surface("d6ceba",0,.6,true).shader==OldShader,"explicit rollback")
    OS.unset_environment("CQB_MOTEL_SCAN_FINISH")
    check(Finish.surface("d6ceba",0,.6,true).shader==ScanShader,"default candidate")
    if saved.is_empty(): OS.unset_environment("CQB_MOTEL_SCAN_FINISH")
    else: OS.set_environment("CQB_MOTEL_SCAN_FINISH",saved)
    print("MOTEL_SCAN_EVIDENCE ",JSON.stringify({"changed":counts,"tiles_unchanged":tile_count,"other_unchanged":unchanged,"visuals":candidate.visuals.size(),"colliders":candidate.colliders.size()}))
    print("MOTEL_SCAN_CONTRACT checks=%s failures=%s" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
