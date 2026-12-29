extends SceneTree
const Furniture:=preload("res://scripts/props/prop_furniture.gd")
const Geo:=preload("res://scripts/props/props_geo.gd")
var checks:=0
var bad:=0
func ck(ok:bool,label:String):
    checks+=1
    if not ok:bad+=1;print("THROW_FAIL ",label)
func triangles(mi:MeshInstance3D)->PackedVector3Array:
    var a:=mi.mesh.surface_get_arrays(0)
    var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    var out:=PackedVector3Array()
    if ix.is_empty():
        for p in v:out.append(mi.transform*p)
    else:
        for i in ix:out.append(mi.transform*v[i])
    return out
func top(v:PackedVector3Array,x:float,z:float)->float:
    var hit_y:=-INF
    for i in range(0,v.size(),3):
        var p:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,2,z),Vector3.DOWN,v[i],v[i+1],v[i+2])
        if p!=null:hit_y=maxf(hit_y,(p as Vector3).y)
    return hit_y
func _initialize():run.call_deferred()
func run():
    for seed_value in [461,629]:
        var bed:=Furniture.bed_double({"seed":seed_value})
        var quilt:=bed.get_child(11) as MeshInstance3D
        var cloth:=bed.get_child(15) as MeshInstance3D
        var a:=triangles(quilt);var b:=triangles(cloth)
        var min_gap:=INF;var max_gap:=-INF;var n:=0;var clear:=0;var floats:=0
        for xi in 47:
            for zi in 13:
                var x:=lerpf(-.898,.898,(xi+.43)/47.)
                var z:=lerpf(.344,.830,(zi+.67)/13.)
                var q:=top(a,x,z);var c:=top(b,x,z)
                if not is_finite(c):continue
                n+=1
                if not is_finite(q):floats+=1;continue
                var gap:=c-q
                min_gap=minf(min_gap,gap);max_gap=maxf(max_gap,gap)
                if gap>=.0023 and gap<=.0102:clear+=1
        ck(n>=520,"substantial cloth surface above quilt")
        ck(floats==0,"no unsupported samples")
        ck(clear==n and n>0,"all sampled texels sit on the visible side of the coverlet")
        ck(max_gap-min_gap>.005,"visible low-relief folds")
        var winding:=true
        for i in range(0,b.size(),3):
            var norm:=(b[i+2]-b[i]).cross(b[i+1]-b[i])
            winding=winding and norm.y>1e-9
        ck(winding,"clockwise front, all top triangles nondegenerate")
        var mesh_a:=cloth.mesh.surface_get_arrays(0)
        var ns:PackedVector3Array=mesh_a[Mesh.ARRAY_NORMAL]
        var face_up:=true
        for normal in ns:face_up=face_up and (cloth.basis*normal).y>.02
        ck(face_up,"lit upper cloth normals")
        ck(bed.get_child_count()==20 and Geo.tri_count(bed)<=2190,"within established whole-bed budget")
        ck(cloth.get_active_material(0) is StandardMaterial3D and not (cloth.get_active_material(0) as StandardMaterial3D).emission_enabled,"unlit textile material")
        print("BED_THROW samples=",n," within=",clear," floating=",floats," gap mm=",min_gap*1000,"..",max_gap*1000," triangles=",Geo.tri_count(bed))
        bed.free()
    print("[BED-THROW] checks=",checks," failed=",bad);quit(int(bad>0))
