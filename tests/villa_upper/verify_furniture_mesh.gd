extends SceneTree
func _initialize() -> void:
    var kit=load("res://scripts/world/villa_furniture_kit.gd")
    var failures:=0
    var cases:=0
    for size in [Vector3(.002,.016,.004),Vector3(1.5,.24,2.2),Vector3(.1,.8,.1),Vector3(2.4,.64,.45)]:
        for bevel in [.008,.035]:
            cases+=1
            var mesh: ArrayMesh=kit.bevel(size,bevel)
            var arrays: Array=mesh.surface_get_arrays(0)
            var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
            var edges: Dictionary={}
            var okay:=vertices.size()==132 and mesh.get_aabb().size.is_equal_approx(size)
            for i in range(0,vertices.size(),3):
                var a:=vertices[i]
                var b:=vertices[i+1]
                var c:=vertices[i+2]
                var cross: Vector3=(b-a).cross(c-a)
                okay=okay and cross.length()>1e-10 and cross.dot(normals[i])<0
                for pair in [[a,b],[b,c],[c,a]]:
                    var u: String=str(pair[0])
                    var v: String=str(pair[1])
                    var key: String=u+"/"+v if u<v else v+"/"+u
                    edges[key]=edges.get(key,0)+1
            for edge in edges:okay=okay and edges[edge]==2
            if not okay:failures+=1
            print("[UPPER-MESH] ",size," bevel=",bevel," triangles=",vertices.size()/3," closed_clockwise_nondegenerate=",okay)
    print("[UPPER-MESH-SUMMARY] cases=",cases," failed=",failures)
    quit(failures)
