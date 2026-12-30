extends Node3D
const Kit=preload("res://scripts/world/villa_furniture_kit.gd")
const Outdoor=preload("res://scripts/world/villa_outdoor_kit.gd")
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
const UPPER="res://data/levels/villa_upper_furniture_m1.json"
const EXTERIOR="res://data/levels/villa_exterior_furniture_m1.json"
var checks:=0
var failures:=0
func check(ok: bool,label: String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("VILLA_INDEX_FAIL ",label)

# Compare the expanded full vertex records, not only positions or triangle count.
func expanded(array: Array, channel: int)->Array:
    var data: Variant=array[channel]
    if data==null: return []
    var indexed: Variant=array[Mesh.ARRAY_INDEX]
    var out:=[]
    if indexed==null or indexed.is_empty():
        out=Array(data)
    else:
        for index in indexed: out.append(data[index])
    return out

func inspect(root: Node3D, collision_root: Node3D)->Dictionary:
    var visuals:=[]
    var colliders:=[]
    for mi: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
        var arrays:=[]
        for surface in mi.mesh.get_surface_count():
            arrays.append(mi.mesh.surface_get_arrays(surface))
        visuals.append({"name":String(root.get_path_to(mi)),"pose":mi.global_transform,"aabb":mi.mesh.get_aabb(),"material":mi.material_override,"id":mi.mesh.get_instance_id(),"arrays":arrays})
    for cs: CollisionShape3D in collision_root.find_children("*","CollisionShape3D",true,false):
        var shape_size: Variant=cs.shape.get_class()
        if cs.shape is BoxShape3D: shape_size=cs.shape.size
        elif cs.shape is CylinderShape3D: shape_size=Vector2(cs.shape.radius,cs.shape.height)
        colliders.append([String(collision_root.get_path_to(cs)),cs.global_transform,shape_size])
    return {"visuals":visuals,"colliders":colliders}

func visit(indexed: bool, palette: Dictionary)->Dictionary:
    OS.set_environment("CQB_VILLA_INDEXED_DETAILS","1" if indexed else "0")
    var root:=Node3D.new()
    var collision_root:=Node3D.new()
    add_child(root)
    add_child(collision_root)
    var upper: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(UPPER))
    var exterior: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(EXTERIOR))
    for row in upper.props:
        var prop:=Kit.build(root,collision_root,row,palette)
        if row.kind=="bed":
            # Same existing decorative quilt ribbons as upper builder.
            for z in [-.25,.25]:
                Kit.stitch(prop,"QuiltStitch_"+str(z),Vector3(float(row.size[0])-.07,.035,float(row.size[2])-.65),true,z,palette.thread)
    for row in exterior.props: Outdoor.build(root,collision_root,row,palette)
    var result:=inspect(root,collision_root)
    root.free()
    collision_root.free()
    return result

func vertex_bytes(array: Array)->int:
    # CPU-side logical array payload only (not renderer buffer size or VRAM).
    var counts: int=array[Mesh.ARRAY_VERTEX].size()*12
    if array[Mesh.ARRAY_NORMAL]!=null: counts+=array[Mesh.ARRAY_NORMAL].size()*12
    if array[Mesh.ARRAY_TEX_UV]!=null: counts+=array[Mesh.ARRAY_TEX_UV].size()*8
    if array[Mesh.ARRAY_INDEX]!=null: counts+=array[Mesh.ARRAY_INDEX].size()*4
    return counts

func _ready()->void:
    var saved:=OS.get_environment("CQB_VILLA_INDEXED_DETAILS")
    var palette:=Art.palette()
    palette.mirror=Art.mat(Color("778e96"),.18,.82)
    palette.thread=Art.mat(Color("9aa6a1"),.9)
    palette.soil=Art.mat(Color("302c22"))
    palette.leaf=Art.mat(Color("385746"))
    palette.leaf_light=Art.mat(Color("668060"))
    var old:=visit(false,palette)
    var candidate:=visit(true,palette)
    check(old.colliders==candidate.colliders,"all existing physical shape records unchanged")
    check(old.visuals.size()==candidate.visuals.size(),"same visual instances")
    var changed:=0
    var indexed_old:={}
    var indexed_new:={}
    var inst_vertices_old:=0
    var inst_vertices_new:=0
    var unique_bytes_old:=0
    var unique_bytes_new:=0
    for i in old.visuals.size():
        var a: Dictionary=old.visuals[i]
        var b: Dictionary=candidate.visuals[i]
        check(a.name==b.name and a.pose==b.pose and a.aabb==b.aabb and a.material==b.material,"unchanged identity, geometry, material: "+a.name)
        check(a.arrays.size()==b.arrays.size(),"same surface count")
        for k in a.arrays.size():
            var x: Array=a.arrays[k]
            var y: Array=b.arrays[k]
            var px:=expanded(x,Mesh.ARRAY_VERTEX)
            var py:=expanded(y,Mesh.ARRAY_VERTEX)
            check(px==py,"exact expanded triangle positions "+a.name)
            check(expanded(x,Mesh.ARRAY_NORMAL)==expanded(y,Mesh.ARRAY_NORMAL),"exact expanded normals "+a.name)
            check(expanded(x,Mesh.ARRAY_TEX_UV)==expanded(y,Mesh.ARRAY_TEX_UV),"exact expanded UVs "+a.name)
            check(expanded(x,Mesh.ARRAY_COLOR)==expanded(y,Mesh.ARRAY_COLOR),"exact expanded colors "+a.name)
            var old_len: int=x[Mesh.ARRAY_VERTEX].size()
            var new_len: int=y[Mesh.ARRAY_VERTEX].size()
            if old_len>new_len:
                changed+=1
                inst_vertices_old+=old_len
                inst_vertices_new+=new_len
                if not indexed_old.has(a.id):
                    indexed_old[a.id]=true
                    unique_bytes_old+=vertex_bytes(x)
                if not indexed_new.has(b.id):
                    indexed_new[b.id]=true
                    unique_bytes_new+=vertex_bytes(y)
                check(y[Mesh.ARRAY_INDEX]!=null and y[Mesh.ARRAY_INDEX].size()==px.size(),"identical indexed triangle order")
            else:
                check(old_len==new_len,"no increased vertex count")
    check(changed>0 and inst_vertices_new<inst_vertices_old,"real authored detail vertices reduced")
    check(indexed_old.size()==indexed_new.size(),"same number of logical changed mesh resources")
    check(unique_bytes_new<unique_bytes_old,"lower unique logical vertex/index array payload")
    OS.set_environment("CQB_VILLA_INDEXED_DETAILS","0")
    var legacy_mesh:=Kit.bevel(Vector3(.2,.3,.4))
    check(legacy_mesh.surface_get_array_index_len(0)==0,"same-process legacy cache")
    OS.set_environment("CQB_VILLA_INDEXED_DETAILS","1")
    var indexed_mesh:=Kit.bevel(Vector3(.2,.3,.4))
    check(indexed_mesh.surface_get_array_index_len(0)>0 and indexed_mesh==Kit.bevel(Vector3(.2,.3,.4)),"same-process candidate cache")
    if saved.is_empty(): OS.unset_environment("CQB_VILLA_INDEXED_DETAILS")
    else: OS.set_environment("CQB_VILLA_INDEXED_DETAILS",saved)
    print("VILLA_INDEX_EVIDENCE ",JSON.stringify({"visuals":candidate.visuals.size(),"colliders":candidate.colliders.size(),"indexed_instances":changed,"unique_changed_resources":indexed_new.size(),"instance_vertices_old":inst_vertices_old,"instance_vertices_new":inst_vertices_new,"unique_array_bytes_old":unique_bytes_old,"unique_array_bytes_new":unique_bytes_new}))
    print("VILLA_INDEX_CONTRACT checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
