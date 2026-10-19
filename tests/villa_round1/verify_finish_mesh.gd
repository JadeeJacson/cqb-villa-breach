extends SceneTree
const Kit=preload("res://scripts/world/villa_furniture_kit.gd")
const Dressing=preload("res://scripts/world/villa_basement_dressing.gd")
var cases:=0
var failures:=0
func check_mesh(label: String,mesh: ArrayMesh) -> void:
    cases+=1
    var a:=mesh.surface_get_arrays(0)
    var v: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var n: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var edges: Dictionary={}
    var okay:=true
    for i in range(0,indices.size(),3):
        var ids: Array=[indices[i],indices[i+1],indices[i+2]]
        var cross: Vector3=(v[ids[1]]-v[ids[0]]).cross(v[ids[2]]-v[ids[0]])
        okay=okay and cross.length()>1e-10 and cross.dot(n[ids[0]])<0
        for pair in [[ids[0],ids[1]],[ids[1],ids[2]],[ids[2],ids[0]]]:
            # Weld shared positions across material/normal seams before counting manifold edges.
            var u: String=str(v[pair[0]].snapped(Vector3.ONE*.000001))
            var w: String=str(v[pair[1]].snapped(Vector3.ONE*.000001))
            var key: String=u+"/"+w if u<w else w+"/"+u
            edges[key]=edges.get(key,0)+1
    var bad_edges:=0
    for key in edges:
        if edges[key]!=2:bad_edges+=1
    okay=okay and bad_edges==0
    if not okay:failures+=1
    print("[FINISH-MESH] ",label," triangles=",indices.size()/3," manifold_bad_edges=",bad_edges," closed_clockwise_nondegenerate=",okay)
func _initialize() -> void:
    for size in [Vector3(1.73,.035,1.65),Vector3(1.43,.035,1.55)]:check_mesh("quilt "+str(size),Kit.quilt(size))
    var parent:=Node3D.new()
    var bottle:=Dressing.wine_bottle(parent,Vector3.ZERO,StandardMaterial3D.new())
    check_mesh("continuous bottle",bottle.mesh)
    var aabb:=bottle.mesh.get_aabb()
    if not aabb.size.is_equal_approx(Vector3(.11,.285,.11)):failures+=1
    parent.free()
    print("[FINISH-MESH-SUMMARY] cases=",cases," failed=",failures)
    quit(failures)
