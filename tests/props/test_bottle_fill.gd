extends SceneTree
## Validate the native decoration, not a procedural proxy for the bottle.
const Props := preload("res://scripts/props/prop_clutter.gd")
const Materials := preload("res://scripts/props/props_mat.gd")
const Geo := preload("res://scripts/props/props_geo.gd")
var checks := 0
var errors := 0
func ck(b: bool, msg: String):
    checks+=1
    if not b: errors+=1; print("BOTTLE_FAIL ",msg)
func _initialize(): run.call_deferred()
func mesh_data(n: MeshInstance3D):
    var a := n.mesh.surface_get_arrays(0)
    var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    if ids.is_empty():
        for i in v.size():ids.append(i)
    return [v, ids, a[Mesh.ARRAY_NORMAL]]
func geometry(n: MeshInstance3D):
    var data=mesh_data(n);var vs: PackedVector3Array=data[0];var ix: PackedInt32Array=data[1];var ns: PackedVector3Array=data[2]
    var bad:=0;var zero:=0;var edges:={}
    for j in range(0,ix.size(),3):
        var a:=ix[j];var b:=ix[j+1];var c:=ix[j+2]
        var cross:=(vs[c]-vs[a]).cross(vs[b]-vs[a])
        if cross.length_squared()<1e-16:zero+=1
        elif cross.normalized().dot((ns[a]+ns[b]+ns[c]).normalized())<=.05:bad+=1
        for e in [[a,b],[b,c],[c,a]]:
            var pts:=[str(Vector3i((vs[e[0]]*1e6).round())),str(Vector3i((vs[e[1]]*1e6).round()))]
            pts.sort();var key:="|".join(pts);edges[key]=int(edges.get(key,0))+1
    ck(bad==0,"outward normals/winding: "+n.name+" wrong="+str(bad))
    ck(zero==0,"nondegenerate mesh: "+n.name+" zero="+str(zero))
    ck(edges.values().all(func(v):return v==2),"welded mesh closed: "+n.name)
func hit_radius(n: MeshInstance3D, y: float, az: float)->float:
    var d=mesh_data(n);var vs: PackedVector3Array=d[0];var ix: PackedInt32Array=d[1]
    var result:=INF
    var o:=Vector3(0,y,0)*1000;var dir:=Vector3(cos(az),0,sin(az))
    for j in range(0,ix.size(),3):
        var h: Variant=Geometry3D.ray_intersects_triangle(o,dir,n.transform*vs[ix[j]]*1000,n.transform*vs[ix[j+1]]*1000,n.transform*vs[ix[j+2]]*1000)
        if h!=null:result=minf(result,(h as Vector3).distance_to(o)/1000.0)
    return result
func run():
    var b:=Props.bottle_wine({"seed":621});root.add_child(b)
    var shell:=b.get_child(0) as MeshInstance3D
    var fills:Array[MeshInstance3D]=[]
    var fill_mat:=Materials.surface("glass",{"tint":Color(.28,.04,.06),"clarity":.85})
    for mesh: MeshInstance3D in b.get_children():
        if mesh.get_active_material(0)==fill_mat:fills.append(mesh)
    ck(fills.size()==1,"one continuous liquid volume")
    ck(shell.get_active_material(0)==Materials.surface("glass",{"tint":Color(.08,.18,.10),"clarity":.55}),"preserve glass material")
    geometry(shell)
    if fills.size()==1:geometry(fills[0])
    var ok:=true;var inside:=true
    for i in 120:
        var y:=lerpf(.0061,.1294,float(i)/119.0)
        for az:float in [.065,.69,2.8,4.9]:
            var inner:=INF
            for f in fills:inner=minf(inner,hit_radius(f,y,az))
            if inner==INF:ok=false
            else:inside=inside and inner+.0008<hit_radius(shell,y,az)
    ck(ok,"liquid continuous through 480 height/azimuth samples")
    ck(inside,"liquid stays inside glass")
    var aabb:=shell.mesh.get_aabb()
    ck(absf(aabb.size.x-.076)<.0001 and absf(aabb.size.y-.22)<.0001,"original shell dimensions")
    ck(Geo.tri_count(b)<=600,"decorative mesh budget")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var doc:=GLTFDocument.new();var state:=GLTFState.new()
        var err:=doc.append_from_scene(b,state)
        if err==OK:err=doc.write_to_filesystem(state,args[0])
        ck(err==OK,"original native geometry export")
    print("Bottle meshes=",b.get_child_count()," triangles=",Geo.tri_count(b)," checks=",checks," errors=",errors)
    b.free();quit(int(errors>0))
