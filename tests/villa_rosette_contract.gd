extends Node3D
const Outdoor=preload("res://scripts/world/villa_outdoor_kit.gd")
const Rosette=preload("res://scripts/world/materials/rooted_rosette.gd")
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
const SPEC="res://data/levels/villa_exterior_furniture_m1.json"
var checks:=0
var failures:=0
func check(ok: bool,label: String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("VILLA_ROSETTE_FAIL ",label)

func snapshot_colliders(root: Node3D)->Array:
    var rows:=[]
    for node: CollisionShape3D in root.find_children("*","CollisionShape3D",true,false):
        rows.append([String(node.get_path()).get_file(),node.global_transform,node.shape.size])
    return rows

func visit(candidate: bool, palette: Dictionary, spec: Dictionary)->Dictionary:
    OS.set_environment("CQB_VILLA_ROOTED_ROSETTES","1" if candidate else "0")
    var root:=Node3D.new()
    var collision_root:=Node3D.new()
    add_child(root)
    add_child(collision_root)
    var leaves:=0
    var triangles:=0
    var bodies:=[]
    var foliage_materials:={}
    for row in spec.props:
        var prop:=Outdoor.build(root,collision_root,row,palette)
        var ordinary:=[]
        for child in prop.get_children():
            if child is MeshInstance3D and child.has_meta("soft_foliage_no_cover"):
                leaves+=1
                triangles+=child.mesh.get_faces().size()/3
                foliage_materials[child.material_override.get_instance_id()]=true
                if candidate:
                    check(child.get_meta("rooted_leaf_count")==15,"actual leaf count")
                    var size:=Vector3(row.size[0],row.size[1],row.size[2])
                    var soil_top: float=float(row.size[1])*.60-.025
                    var a: Array=child.mesh.surface_get_arrays(0)
                    var verts: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
                    var normals: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
                    var colors: PackedColorArray=a[Mesh.ARRAY_COLOR]
                    var root_vertices:=0
                    var in_bounds:=true
                    var valid_normals:=true
                    for i in verts.size():
                        var v:=verts[i]
                        if v.y<=soil_top:
                            root_vertices+=1
                            in_bounds=in_bounds and absf(v.x)<size.x*.5-.035 and absf(v.z)<size.z*.5-.035
                        in_bounds=in_bounds and absf(v.x)<=size.x*.5 and absf(v.z)<=size.z*.5 and v.y>=soil_top-.004 and v.y<=size.y
                        valid_normals=valid_normals and normals[i].is_finite() and is_equal_approx(normals[i].length(),1.0)
                    check(root_vertices>=15*3,"all authored leaves root in the actual soil")
                    check(in_bounds,"entire foliage inside original envelope")
                    check(valid_normals and colors.size()==verts.size(),"finite smooth normals and vertex colors")
                    check(child.mesh.get_surface_count()==1 and child.material_override.cull_mode==BaseMaterial3D.CULL_DISABLED,"single opaque double-sided surface")
                    check(child.get_child_count()==0,"no extra nodes below visual")
                    var repeat:=Rosette.create(size,soil_top,palette.leaf.albedo_color,palette.leaf_light.albedo_color,String(row.id).hash())
                    check(repeat.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==verts,"deterministic local seed")
                    repeat.free()
            elif child is MeshInstance3D:
                ordinary.append([String(child.name),child.transform,child.mesh.get_aabb(),child.mesh.get_faces().size(),child.material_override])
        bodies.append([String(prop.name),prop.transform,ordinary])
    var colliders:=snapshot_colliders(collision_root)
    root.free()
    collision_root.free()
    return {"bodies":bodies,"colliders":colliders,"meshes":leaves,"triangles":triangles,"material_count":foliage_materials.size()}

func _ready()->void:
    var old_env:=OS.get_environment("CQB_VILLA_ROOTED_ROSETTES")
    var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    var palette:=Art.palette()
    palette.soil=Art.mat(Color("302c22"))
    palette.leaf=Art.mat(Color("385746"))
    palette.leaf_light=Art.mat(Color("668060"))
    var legacy:=visit(false,palette,spec)
    var candidate:=visit(true,palette,spec)
    check(legacy.bodies==candidate.bodies,"all ten original furniture rows/pot geometry and material references unchanged")
    check(legacy.colliders==candidate.colliders,"original physical parts unchanged")
    check(legacy.meshes==84 and candidate.meshes==7,"seven actual planters, one visual mesh each")
    check(candidate.triangles<legacy.triangles,"actual foliage triangle count lower")
    check(candidate.material_count==1,"single shared foliage material")
    if old_env.is_empty(): OS.unset_environment("CQB_VILLA_ROOTED_ROSETTES")
    else: OS.set_environment("CQB_VILLA_ROOTED_ROSETTES",old_env)
    print("VILLA_ROSETTE_EVIDENCE ",JSON.stringify({"original_nodes":legacy.meshes,"new_nodes":candidate.meshes,"original_triangles":legacy.triangles,"new_triangles":candidate.triangles,"colliders":candidate.colliders.size(),"rows":candidate.bodies.size()}))
    print("VILLA_ROSETTE_CONTRACT checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
