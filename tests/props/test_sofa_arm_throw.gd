extends SceneTree
const F=preload("res://scripts/props/prop_furniture.gd")
const G=preload("res://scripts/props/props_geo.gd")
var passed:=0
var failed:=0
func ck(v:bool,msg:String):
    if v:passed+=1
    else:failed+=1;print("THROW_FAIL ",msg)
func _initialize():run.call_deferred()
# Intersect the actual facet mesh. A pair of hits encloses a candidate sample.
func box_at_z(mesh:MeshInstance3D,p:Vector3)->Vector2:
    var low:=INF;var high:=-INF
    if not mesh.mesh.get_aabb().grow(.0001).has_point(p-mesh.position):return Vector2(low,high)
    var triangles:=mesh.mesh.get_faces()
    for i in range(0,triangles.size(),3):
        var hit=Geometry3D.ray_intersects_triangle(Vector3(-4,p.y,p.z)-mesh.position,Vector3.RIGHT,triangles[i],triangles[i+1],triangles[i+2])
        if hit!=null:low=minf(low,hit.x+mesh.position.x);high=maxf(high,hit.x+mesh.position.x)
    return Vector2(low,high)
func top(mesh:MeshInstance3D,p:Vector3)->float:
    var highest:=-INF;var triangles:=mesh.mesh.get_faces()
    var start:=Vector3(p.x,2,p.z)-mesh.position
    for i in range(0,triangles.size(),3):
        var hit=Geometry3D.ray_intersects_triangle(start,Vector3.DOWN,triangles[i],triangles[i+1],triangles[i+2])
        if hit!=null:highest=maxf(highest,hit.y+mesh.position.y)
    return highest
func run():
    var standard:Mesh
    for dims:Vector2 in [Vector2(2.6,.98),Vector2(2.15,.85),Vector2(2.9,1.12)]:
        var couch:=F.sofa_3seat({"w":dims.x,"d":dims.y})
        var seat:=couch.get_child(6) as MeshInstance3D
        var arm:=couch.get_child(10) as MeshInstance3D
        var cap:=couch.get_child(11) as MeshInstance3D
        var cloth:=couch.get_child(18) as MeshInstance3D
        if standard == null:standard=cloth.mesh
        else:ck((cloth.mesh==standard)==(dims.y>=.98),"reuse only matching drape depth")
        var faces:=cloth.mesh.get_faces();var intrusion:=0;var sampled:=0
        var highest:=-INF;var lowest:=INF
        var min_cap:=INF;var max_cap:=-INF;var min_seat:=INF;var max_seat:=-INF
        var on_cap:=0;var on_seat:=0;var flat:=0
        for i in range(0,faces.size(),3):
            var a:=cloth.transform*faces[i];var b:=cloth.transform*faces[i+1];var c:=cloth.transform*faces[i+2]
            if (b-a).cross(c-a).length_squared()<1e-14:flat+=1
            for p:Vector3 in [a,(a+b+c)/3.]:
                sampled+=1
                highest=maxf(highest,p.y);lowest=minf(lowest,p.y)
                for support:MeshInstance3D in [seat,arm,cap]:
                    var bounds:=box_at_z(support,p)
                    if p.x>bounds.x+.0001 and p.x<bounds.y-.0001:intrusion+=1
                if absf(p.x-cap.position.x)<.026:
                    var clearance:=p.y-top(cap,p)
                    min_cap=minf(min_cap,clearance);max_cap=maxf(max_cap,clearance);on_cap+=1
                if p.x<cap.position.x-.20:
                    var clearance:=p.y-top(seat,p)
                    min_seat=minf(min_seat,clearance);max_seat=maxf(max_seat,clearance);on_seat+=1
        ck(intrusion==0,"no sampled cloth vertices/centres inside cushions")
        ck(on_cap>12 and min_cap>=0 and max_cap<.02,"top held by arm cap")
        ck(on_seat>12 and min_seat>=0 and max_seat<.025,"inner end supported on seat")
        ck(highest-lowest>.30 and lowest>.30,"outer tail falls past arm without touching floor")
        ck(flat==0,"no collapsed triangles")
        ck(G.tri_count(couch)<=4150,"complete sofa within original budget")
        var arr:=cloth.mesh.surface_get_arrays(0);var tangent:PackedFloat32Array=arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
        ck(tangent.size()==arr[Mesh.ARRAY_VERTEX].size()*4,"normal-map tangents exist")
        print("size ",dims," samples=",sampled," overlaps=",intrusion," crown_mm=",Vector2(min_cap,max_cap)*1000," seat_mm=",Vector2(min_seat,max_seat)*1000)
        couch.free()
    print("Sofa throw: ",passed," passed, ",failed," failed");quit(int(failed>0))
