extends Node3D
const Finish=preload("res://scripts/motel_ring/art_finish.gd")
const Planter=preload("res://scripts/motel_ring/planter_visual.gd")
const Factory=preload("res://scripts/motel_ring/prop_factory.gd")
const SPEC="res://data/levels/motel_ring/motel.props.json"
var checks:=0
var failures:=0
class Props extends RefCounted:
    var by_id: Dictionary={}
class Host extends Node3D:
    var props:=Props.new()
    func mat(hex: String)->StandardMaterial3D:
        var m:=StandardMaterial3D.new()
        m.albedo_color=Color(hex)
        m.roughness=.85
        return m
func check(ok: bool,label: String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("MOTEL_PLANTER_FAIL ",label)

func visit(candidate: bool)->Dictionary:
    OS.set_environment("CQB_MOTEL_ROOTED_PLANTERS","1" if candidate else "0")
    var host:=Host.new()
    add_child(host)
    var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    var originals:={}
    for rec in spec.props:
        if rec.kind!="motel_planter": continue
        var node:=Factory.create(rec.kind,rec.params)
        node.position=Vector3(rec.position[0],rec.position[1],rec.position[2])
        node.rotation.y=deg_to_rad(float(rec.yaw_deg))
        host.add_child(node)
        host.props.by_id[rec.id]=node
        originals[rec.id]=node.get_node("Visual").mesh
    check(Finish.apply_planters(host)==4,"actual four authored planter records")
    var defaults:=MotelRingMaterials.default()
    var shapes:=[]
    var count:=0
    var triangles:=0
    var surfaces:=0
    var roots:=0
    var ordinary:=[]
    for id in host.props.by_id:
        var node: Node3D=host.props.by_id[id]
        var source: ArrayMesh=originals[id]
        check(source.get_surface_count()==3 and source.surface_get_material(2)==defaults.fabric_dark,"shared catalog mesh untouched")
        var visual: MeshInstance3D=node.get_node("Visual")
        check(visual.mesh.get_surface_count()==(2 if candidate else 3),"only original shrub surface removed")
        for i in 2:
            check(visual.mesh.surface_get_arrays(i)==source.surface_get_arrays(i),"actual vessel/rim original vertex arrays")
            check(visual.mesh.surface_get_material(i)==source.surface_get_material(i),"actual vessel/rim original material")
        ordinary.append([id,node.global_transform,visual.mesh.surface_get_arrays(0),visual.mesh.surface_get_arrays(1)])
        if candidate:
            var soil: MeshInstance3D=node.get_node_or_null("InsetSoil")
            check(soil!=null and is_equal_approx(soil.position.y+soil.mesh.size.y*.5,Planter.SoilTop),"real mounted soil insert")
            check(soil!=null and soil.mesh.size.x<1.8 and soil.mesh.size.z<1.2,"insert inside original rim")
        for child in node.get_children():
            if child is MeshInstance3D:
                count+=1
                surfaces+=child.mesh.get_surface_count()
                triangles+=child.mesh.get_faces().size()/3
                if child.has_meta("rooted_leaf_count"):
                    roots+=child.get_meta("rooted_leaf_count")
                    var a: Array=child.mesh.surface_get_arrays(0)
                    var rooted:=0
                    var within:=true
                    for pt: Vector3 in a[Mesh.ARRAY_VERTEX]:
                        var position: Vector3=child.transform*pt
                        if position.y<=Planter.SoilTop:
                            rooted+=1
                            within=within and absf(position.x)<Planter.SoilSize.x*.5 and absf(position.z)<Planter.SoilSize.z*.5
                        within=within and absf(position.x)<1.0 and absf(position.z)<.7 and position.y<=1.875 and position.y>=Planter.SoilTop-.004
                    check(rooted>=30 and within,"all compact leaves rooted and stay inside actual envelope")
                    check(child.mesh.get_surface_count()==1,"one opaque mesh per cluster")
            elif child is CollisionShape3D:
                shapes.append([id,child.global_transform,child.shape.size])
    host.free()
    return {"shapes":shapes,"ordinary":ordinary,"meshes":count,"triangles":triangles,"surfaces":surfaces,"leaves":roots}

func _ready()->void:
    var old_env:=OS.get_environment("CQB_MOTEL_ROOTED_PLANTERS")
    var old:=visit(false)
    var candidate:=visit(true)
    check(old.shapes==candidate.shapes and old.shapes.size()==4,"four original authored shapes unchanged")
    check(old.ordinary==candidate.ordinary,"same ordinary vessel/trim nodes and arrays")
    check(old.meshes==24 and candidate.meshes==16,"actual visible mesh count")
    check(old.surfaces==32 and candidate.surfaces==20,"actual mesh surfaces")
    check(candidate.leaves==80,"two ten-leaf rosettes per actual planter")
    check(candidate.triangles<old.triangles,"lower real triangle count")
    var unknown:=Node3D.new()
    check(not Planter.install(unknown,"unknown"),"unknown visual fails closed")
    unknown.free()
    if old_env.is_empty(): OS.unset_environment("CQB_MOTEL_ROOTED_PLANTERS")
    else: OS.set_environment("CQB_MOTEL_ROOTED_PLANTERS",old_env)
    print("MOTEL_PLANTER_EVIDENCE ",JSON.stringify({"old_meshes":old.meshes,"new_meshes":candidate.meshes,"old_surfaces":old.surfaces,"new_surfaces":candidate.surfaces,"old_triangles":old.triangles,"new_triangles":candidate.triangles,"new_leaves":candidate.leaves,"colliders":candidate.shapes.size()}))
    print("MOTEL_PLANTER_CONTRACT checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
