extends SceneTree
## Real decorative wall mirror, independent of room capture or gameplay.
const Wall = preload("res://scripts/props/prop_wall.gd")
const Geo = preload("res://scripts/props/props_geo.gd")
const Mat = preload("res://scripts/props/props_mat.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func ck(result: bool, label: String) -> void:
    checks += 1
    if not result:
        failed += 1
        print("MIRROR_FAIL ", label)

# Intersect actual transformed, front-facing source triangles, using Godot
# clockwise geometry. This detects a nearer opaque stripe even if the pane
# under it advertises the right material.
func face_at(root_node: Node3D, xy: Vector2) -> Dictionary:
    var near := -INF
    var hit := {}
    for child in root_node.get_children():
        var mi := child as MeshInstance3D
        if mi == null:
            continue
        for surface in mi.mesh.get_surface_count():
            var a := mi.mesh.surface_get_arrays(surface)
            var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
            var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
            var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
            if ids.is_empty():
                for i in vv.size(): ids.append(i)
            for t in range(0, ids.size(), 3):
                var i := ids[t]; var j := ids[t+1]; var k := ids[t+2]
                var p := mi.transform * vv[i]; var q := mi.transform * vv[j]; var r := mi.transform * vv[k]
                var n := (r - p).cross(q - p).normalized()
                if n.z < 0.00001: continue
                var h = Geometry3D.ray_intersects_triangle(Vector3(xy.x,xy.y,0.3),Vector3.FORWARD,p,q,r)
                if h != null and h.z > near:
                    near = h.z
                    hit = {"node":mi, "n":n, "vertex_n":(mi.basis*(nn[i]+nn[j]+nn[k])).normalized(), "z":near}
    return hit

func _check_size(w: float,h: float,seed: int,export_path: String) -> void:
    var obj := Wall.mirror_wall({"w":w,"h":h,"seed":seed})
    root.add_child(obj)
    var pane := obj.get_child(1) as MeshInstance3D
    var wood := obj.get_child(2) as MeshInstance3D
    var back := obj.get_child(0) as MeshInstance3D
    var wm := Mat.surface("veneer",{"tone":Color(.22,.15,.10),"seed":seed+1})
    var silver := Mat.surface("solid",{"color":Color(.62,.68,.72),"metal":1.0,"rough":.025}) as StandardMaterial3D
    ck(obj.get_child_count()==3,"only three static drawing parts")
    ck(wood.get_active_material(0)==wm and pane.get_active_material(0)==silver,"authored materials and wood seed remain")
    var emits := false
    for ch in obj.get_children():
        var mi := ch as MeshInstance3D
        if mi == null or mi.get_child_count()!=0: emits=true; continue
        var m := mi.get_active_material(0) as BaseMaterial3D
        if m==null or m.emission_enabled: emits=true
    ck(not emits,"no emission, painted glare, extra light or view capture")
    ck(silver.metallic==1 and silver.roughness < .03 and silver.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque low-roughness PBR plane")
    ck(Geo.tri_count(obj)<=68,"within original 68-triangle budget")
    var bb: AABB = back.transform * back.get_aabb()
    var wb: AABB = wood.transform * wood.get_aabb()
    var gb: AABB = pane.transform * pane.get_aabb()
    ck(absf(bb.position.z-.003)<.00001 and bb.size.x>=w-.02001 and bb.size.y>=h-.02001,"wall anchor and external footprint")
    ck(absf(bb.end.z-wb.position.z)<.00001 and absf(bb.end.z-gb.position.z)<.00001,"sheet and timber meet backing without light gap")
    var tr := Vector2(w-.05,h-.05)
    var ap := tr*.5 - Vector2(tr.y,tr.x).normalized()*.05
    var center := face_at(obj,Vector2(.003,.011))
    ck(not center.is_empty() and center.node==pane and center.n.dot(Vector3.BACK)>.9999,"broad mirror face is planar")
    var stripe_sample := face_at(obj,Vector2(-w*.14,.031))
    ck(not stripe_sample.is_empty() and stripe_sample.node==pane,"no opaque bar over previously occluded reflective face")
    var sides := [Vector2(1,0),Vector2(0,1),Vector2(-1,0),Vector2(0,-1)]
    for dir:Vector2 in sides:
        var xy := dir*(ap-Vector2.ONE*.006)+Vector2(dir.y,dir.x)*.007
        var sample := face_at(obj,xy)
        var got:bool = not sample.is_empty() and sample.node==pane
        ck(got,"all four optical bevels visible within aperture")
        if got:
            var n:Vector3=sample.n
            ck(n.dot(Vector3(dir.x,dir.y,0))>.15 and n.z>.75 and n.z<.99 and n.dot(sample.vertex_n)>.999,"tilted facet faces out with matching native normals")
            ck(sample.z < center.z-.0005,"bevel drops physically rather than using a colored overlay")
        var outside := face_at(obj,dir*(ap+Vector2.ONE*.006)+Vector2(dir.y,dir.x)*.007)
        ck(not outside.is_empty() and outside.node==wood,"four glass edges tucked behind the unchanged wood surround")
    if export_path!="":
        var doc:=GLTFDocument.new();var state:=GLTFState.new()
        var e:=doc.append_from_scene(obj,state)
        if e==OK:e=doc.write_to_filesystem(state,export_path)
        ck(e==OK,"export actual factory geometry and materials")
    print("MIRROR_SOURCE ",w,"x",h," nodes=",obj.get_child_count()," tris=",Geo.tri_count(obj)," back_to_pane=",gb.position.z-bb.end.z)
    obj.free()

func _run() -> void:
    var args:=OS.get_cmdline_user_args()
    _check_size(.70,.94,171,args[0] if args.size()==1 else "")
    _check_size(.57,.57,839,"")
    _check_size(.91,.62,124,"")
    print("[BEVELED-MIRROR] checks=%d failed=%d"%[checks,failed])
    quit(int(failed>0))
