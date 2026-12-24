extends SceneTree
const Maker := preload("res://scripts/props/prop_hotel.gd")
var checks := 0
var failed := 0

func ck(ok:bool, msg:String) -> void:
    checks+=1
    if not ok:
        failed+=1
        print("BATH_FAIL ",msg)

# Query the actual triangles in factory space; ignores backfaces.
func first(faces:PackedVector3Array, from:Vector3, dir:Vector3)->float:
    var near:=INF
    for i in range(0,faces.size(),3):
        var a:=faces[i];var b:=faces[i+1];var c:=faces[i+2]
        if (c-a).cross(b-a).dot(dir)>=0: continue
        var hit=Geometry3D.ray_intersects_triangle(from,dir,a,b,c)
        if hit!=null: near=minf(near,from.distance_to(hit))
    return near

func _initialize()->void:
    for width in [1.30,1.60,1.90]:
        var tub:=Maker.bathtub({"w":width})
        root.add_child(tub)
        var all:=PackedVector3Array()
        for item in tub.find_children("*","MeshInstance3D",true,false):
            all.append_array((item as MeshInstance3D).transform * (item as MeshInstance3D).mesh.get_faces())
        print("BATH_TRIANGLES ",all.size()/3)
        ck(all.size()/3 <= 440,"bathtub factory catalog triangle budget (440)")
        for row in [.15,.31,.46]:
            for x in [-.3,0.0,.3]:
                var ft:=first(all,Vector3(x*width,row,.8),Vector3.FORWARD)
                ck(ft>=.385 and ft<=.435,"front skirt present at %s" % Vector2(x,row))
                var bk:=first(all,Vector3(x*width,row,-.8),Vector3.BACK)
                ck(bk>=.397 and bk<=.433,"continuous rear skirt")
        var ceramic:=tub.get_node_or_null("EnamelShell") as MeshInstance3D
        if ceramic:
            var f:=ceramic.mesh.get_faces()
            var clean:=true
            var edges:Dictionary={}
            for i in range(0,f.size(),3):
                clean=clean and (f[i+1]-f[i]).cross(f[i+2]-f[i]).length_squared()>1e-15
                for j in 3:
                    var a:=Vector3i((f[i+j]*100000.0).round())
                    var b:=Vector3i((f[i+((j+1)%3)]*100000.0).round())
                    var key:=[a,b] if a<b else [b,a]
                    edges[key]=int(edges.get(key,0))+1
            ck(clean,"no collapsed ceramic triangle")
            ck(edges.values().all(func(n):return n==2),"watertight two faces per geometric edge")
            var floor_y:=1.0-first(f,Vector3(0,1,0),Vector3.DOWN)
            ck(absf(floor_y-.105)<.0001,"open cavity with glazed interior floor")
            ck(absf(1.0-first(f,Vector3(width*.28,1,-.35),Vector3.DOWN)-.56)<.001,"tap has solid landing")
            var towel:=tub.get_node("BathLinen") as MeshInstance3D
            var bounds:=towel.get_aabb()
            ck(bounds.position.z<.28 and bounds.end.z>.40 and bounds.end.y>.56,"linen crosses rim")
        else:
            ck(false,"continuous enamel shell")
        var drain:=tub.get_node_or_null("BathDrain") as MeshInstance3D
        if drain:
            var drain_faces:=drain.transform*drain.mesh.get_faces()
            var hit:=first(drain_faces,Vector3(width*.28+.002,1,.002),Vector3.DOWN)
            ck(is_finite(hit) and absf(1.0-hit-.105)<.0005,"flush visible drain")
            ck(drain_faces.size()/3==14,"flat chrome inlay uses only its visible fan")
        var cloth:=tub.get_node_or_null("BathLinen") as MeshInstance3D
        if cloth:
            ck(cloth.mesh.get_faces().size()/3==84,"pleat silhouette without redundant halfway columns")
            var f:=cloth.mesh.get_faces()
            var front:=first(f,Vector3(-width*.18,.31,.8),Vector3.FORWARD)
            var crown:=first(f,Vector3(-width*.18,1,.347),Vector3.DOWN)
            ck(front<.399 and absf(1.0-crown-.575)<.007,"exterior drape and folded crown remain visible")
        tub.free()
    print("[ENAMEL-TUB] checks=%d failed=%d" % [checks,failed])
    quit(int(failed>0))
