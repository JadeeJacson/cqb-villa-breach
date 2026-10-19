extends Node3D
## Shape-level bedding refinement regression, not a subjective visual sign-off.
const Kit=preload("res://scripts/world/villa_furniture_kit.gd")
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
var checks:=0
var failures:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failures+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var nav:=Node3D.new()
    add_child(nav)
    var materials:=Art.palette()
    var row: Dictionary={"id":"RegressionBed","kind":"bed","position":[0,0,0],"size":[1.8,1.12,2.3],"yaw":0}
    var p: Node3D=Kit.build(self,nav,row,materials)
    var body: StaticBody3D=nav.get_node("RegressionBed_Collision")
    check(body.get_child_count()==10,"unchanged ten bed solids; no collision deletion")
    var smooth_parts:=0
    for cs in body.get_children():
        var name:=String(cs.name).trim_suffix("_Shape")
        var visual: MeshInstance3D=p.get_node(name)
        check(visual.transform.is_equal_approx(cs.transform) and visual.mesh.get_aabb().size.is_equal_approx(cs.shape.size),"original solid envelope and transform retained: "+name)
        if not name.begins_with("Pillow_") and not name.begins_with("Mattress_"):continue
        smooth_parts+=1
        var a:=visual.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
        var indices:=PackedInt32Array()
        if a[Mesh.ARRAY_INDEX]!=null:indices=a[Mesh.ARRAY_INDEX]
        if indices.is_empty():
            for i in vertices.size():indices.append(i)
        var normal_keys: Dictionary={}
        var edges: Dictionary={}
        var geometry_ok:=true
        var normals_ok:=normals.size()==vertices.size()
        var bounds_ok:=true
        var half: Vector3=cs.shape.size*.5
        for i in vertices.size():
            var v:=vertices[i]
            bounds_ok=bounds_ok and absf(v.x)<=half.x+.00001 and absf(v.y)<=half.y+.00001 and absf(v.z)<=half.z+.00001
            normals_ok=normals_ok and is_equal_approx(normals[i].length(),1)
            normal_keys[str(normals[i].snapped(Vector3.ONE*.0001))]=true
        for i in range(0,indices.size(),3):
            var va:=vertices[indices[i]]
            var vb:=vertices[indices[i+1]]
            var vc:=vertices[indices[i+2]]
            var cross: Vector3=(vb-va).cross(vc-va)
            geometry_ok=geometry_ok and cross.length_squared()>1e-14 and cross.dot(normals[indices[i]]+normals[indices[i+1]]+normals[indices[i+2]])<0
            var tri: Array=[va,vb,vc]
            for j in 3:
                var keys: Array=[str(tri[j].snapped(Vector3.ONE*.00001)),str(tri[(j+1)%3].snapped(Vector3.ONE*.00001))]
                keys.sort()
                var key: String=keys[0]+"|"+keys[1]
                edges[key]=edges.get(key,0)+1
        var closed:=true
        for n in edges.values():closed=closed and n==2
        check(normal_keys.size()>32,"curved normals replace hard chamfer on bedding: "+name)
        check(indices.size()/3<=800,"bounded mesh budget <=800 triangles: "+name)
        check(geometry_ok,"nondegenerate clockwise triangles: "+name)
        check(normals_ok,"unit vertex normals: "+name)
        check(closed,"position-welded mesh has no open boundary: "+name)
        check(bounds_ok,"all visible vertices within original solid envelope: "+name)
    check(smooth_parts==3,"both pillows and the mattress tested")
    # Existing bevel remains the hard-furniture path and keeps its original 44 triangles.
    var hard: ArrayMesh=Kit.bevel(Vector3(1,.3,.5))
    check(hard.get_faces().size()==132,"hard-furniture mesh unchanged")
    p.free()
    nav.free()
    print("[ROUND1-BEDDING-MESH] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)
