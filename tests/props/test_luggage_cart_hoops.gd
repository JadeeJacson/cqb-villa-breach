extends SceneTree
const H:=preload("res://scripts/props/prop_hotel.gd")
const G:=preload("res://scripts/props/props_geo.gd")
var total:=0
var failed:=0
func check(ok:bool, msg:String)->void:
    total+=1
    if not ok:failed+=1;print("CART_FAIL ",msg)

func ray(f:PackedVector3Array,o:Vector3,d:Vector3)->float:
    var best:=INF
    for i in range(0,f.size(),3):
        var a:=f[i];var b:=f[i+1];var c:=f[i+2]
        if (c-a).cross(b-a).dot(d)>=0:continue
        var hit=Geometry3D.ray_intersects_triangle(o,d,a,b,c)
        if hit!=null:best=minf(best,o.distance_to(hit))
    return best

func _initialize()->void:
    run.call_deferred()

func run()->void:
    var cart:=H.luggage_cart({});root.add_child(cart)
    var count:=G.tri_count(cart)
    print("Cart triangles including suitcase: ",count)
    check(count<=1260,"catalog budget including luggage")
    var mesh_faces:=PackedVector3Array()
    for m:MeshInstance3D in cart.find_children("*","MeshInstance3D",true,false):
        mesh_faces.append_array(m.global_transform*m.mesh.get_faces())
    for x in [-.22,-.06,.035,.195]:
        for z in [-.14,-.032,.11]:
            check(ray(mesh_faces,Vector3(x,1.65,z),Vector3.DOWN)>.47,"open crown, no obstructing slab")
    for x in [-.28,.28]:
        for z in [-.21,.21]:
            # Caster flats rest on the floor; a side fork must bridge the old 65 mm air gap.
            var fh:=ray(mesh_faces,Vector3(x+.019,.128,z+.08),Vector3.FORWARD)
            check(fh>.05 and fh<.08,"visible fork above wheel")
            check(ray(mesh_faces,Vector3(x+.001,-.1,z),Vector3.UP)<.101,"wheel touches floor")
    var front:=cart.get_node_or_null("FrontBrassHoop") as MeshInstance3D
    var back:=cart.get_node_or_null("RearBrassHoop") as MeshInstance3D
    check(front!=null and back!=null,"two shaped rails")
    if front and back:
        check(front.mesh==back.mesh,"both hoops reuse one mesh")
        var a:=front.mesh.surface_get_arrays(0)
        var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
        var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var edges:Dictionary={}
        var bad:=0
        for i in range(0,idx.size(),3):
            var v0:=idx[i];var v1:=idx[i+1];var v2:=idx[i+2]
            var face:=(p[v2]-p[v0]).cross(p[v1]-p[v0])
            if face.length_squared()<1e-14 or face.dot(norm[v0]+norm[v1]+norm[v2])<=0:bad+=1
            for k in 3:
                var f:=Vector3i((p[idx[i+k]]*100000).round());var t:=Vector3i((p[idx[i+((k+1)%3)]]*100000).round())
                var edge:=[f,t] if f<t else [t,f]
                edges[edge]=int(edges.get(edge,0))+1
        check(bad==0,"all triangles finite, nonzero, consistent front direction")
        check(edges.values().all(func(n):return n==2),"closed rails")
        check(front.get_aabb().position.y<.225 and front.get_aabb().end.y>1.30,"posts extend from the deck to the crown")
    cart.free()
    print("[LUGGAGE-CART] checks=%d failed=%d" % [total,failed]);quit(int(failed>0))
