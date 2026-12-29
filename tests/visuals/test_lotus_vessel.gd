extends Node
## Inspect the catalogue shell, not a synthetic lathe. Actual Godot front-face
## winding is clockwise; weld only for topology accounting, not for rendering.
const Props := preload("res://scripts/props/props_lib.gd")
const G := preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0
func ck(ok: bool, msg: String) -> void:
    checks+=1
    if not ok: failed+=1;print("LOTUS_VESSEL_FAIL ",msg)

func key(p: Vector3) -> Vector3i:
    return Vector3i(roundi(p.x*100000),roundi(p.y*100000),roundi(p.z*100000))

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    var jar:=Props.make("lotus_jar",{"seed":2941})
    add_child(jar)
    var visual:=jar.get_node("Visual")
    var shell:=visual.get_child(0) as MeshInstance3D
    var water:=visual.get_child(1) as MeshInstance3D
    ck(shell!=null and water!=null,"actual catalogue vessel and water")
    if shell==null:finish();return
    var data:=shell.mesh.surface_get_arrays(0)
    var v: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
    var n: PackedVector3Array=data[Mesh.ARRAY_NORMAL]
    var uv: PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
    var ids:=PackedInt32Array()
    if data[Mesh.ARRAY_INDEX]!=null:ids=data[Mesh.ARRAY_INDEX]
    if ids.is_empty():
        for i in v.size():ids.append(i)
    var points: Dictionary={}
    var edges: Dictionary={}
    var collapsed:=0;var reversed:=0;var flat:=0
    var min_u:=INF;var max_u:=-INF
    var inside:=0;var outside:=0;var normals_ok:=true
    var low_floor:=false
    for i in v.size():
        var k:=key(v[i])
        if not points.has(k):points[k]=points.size()
        normals_ok=normals_ok and n[i].is_finite() and absf(n[i].length()-1)<.002
        min_u=minf(min_u,uv[i].x);max_u=maxf(max_u,uv[i].x)
        if Vector2(v[i].x,v[i].z).length()<.00001 and v[i].y>.001 and v[i].y<water.position.y:
            low_floor=low_floor or n[i].y>.999
    for i in range(0,ids.size(),3):
        var a:=ids[i];var b:=ids[i+1];var c:=ids[i+2]
        var face:=(v[c]-v[a]).cross(v[b]-v[a])
        if face.length_squared()<1e-14:collapsed+=1;continue
        var agreement:=face.normalized().dot((n[a]+n[b]+n[c]).normalized())
        if agreement<=0:reversed+=1
        if agreement<.40:flat+=1
        var center:=(v[a]+v[b]+v[c])/3
        var radial:=Vector3(center.x,0,center.z).normalized()
        if center.y>.08 and center.y<.75:
            var dot:=face.normalized().dot(radial)
            if dot>.5:outside+=1
            elif dot<-.5:inside+=1
        var p: int=points[key(v[a])];var q: int=points[key(v[b])];var r: int=points[key(v[c])]
        for e in [Vector2i(mini(p,q),maxi(p,q)),Vector2i(mini(q,r),maxi(q,r)),Vector2i(mini(r,p),maxi(r,p))]:
            edges[e]=int(edges.get(e,0))+1
    var boundaries:=0;var overlap:=0
    for count: int in edges.values():
        if count==1:boundaries+=1
        if count>2:overlap+=1
    print("LOTUS_VESSEL_SOURCE shell_tris=",ids.size()/3," zero=",collapsed," reverse=",reversed,
        " low_alignment=",flat," boundary=",boundaries," overlaps=",overlap," outward=",outside," inward=",inside,
        " u_range=",min_u,",",max_u," total=",G.tri_count(jar))
    ck(collapsed==0,"no axis-degenerate triangles")
    ck(reversed==0 and flat==0,"front-face winding and shading normals agree")
    ck(normals_ok,"finite unit normals")
    ck(is_zero_approx(min_u) and is_equal_approx(max_u,1.0),"one exact UV revolution only")
    ck(boundaries==0 and overlap==0,"every welded edge shared by exactly two visible shell faces")
    ck(outside>0 and inside>0 and low_floor,"closed inner bowl extends below water")
    ck(shell.mesh.get_aabb().size.is_equal_approx(Vector3(.8,.83,.8)),"outer scale and proportions unchanged")
    const ORIGINAL_PROFILE := [Vector2(0,0),Vector2(.20,0),Vector2(.24,.05),Vector2(.36,.22),
        Vector2(.40,.44),Vector2(.36,.66),Vector2(.30,.76),Vector2(.33,.80),
        Vector2(.325,.83),Vector2(.29,.80)]
    var original_silhouette:=true
    for ring in ORIGINAL_PROFILE:
        for i in 20:
            var a:=TAU*i/20
            original_silhouette=original_silhouette and points.has(key(Vector3(ring.x*cos(a),ring.y,ring.x*sin(a))))
    ck(original_silhouette,"every original outer profile point remains in the same location")
    # Intersect the actual triangles at the zero-angle meridian. The outer
    # and inner walls must not cross at low, middle or submerged rim heights.
    for y: float in [.10,.25,.50,.72]:
        var hits: Dictionary={}
        for i in range(0,ids.size(),3):
            var indices:=[ids[i],ids[i+1],ids[i+2]]
            for k in 3:
                var a:=v[indices[k]];var b:=v[indices[(k+1)%3]]
                if absf(a.z)>.00001 or absf(b.z)>.00001 or minf(a.x,b.x)<=0 or is_equal_approx(a.y,b.y):continue
                if y<=minf(a.y,b.y) or y>=maxf(a.y,b.y):continue
                var r:=lerpf(a.x,b.x,(y-a.y)/(b.y-a.y))
                hits[roundi(r*100000)]=true
        var radii:=hits.keys()
        radii.sort()
        ck(radii.size()==2 and radii[1]-radii[0]>900,"separate inner/outer walls at height "+str(y))
    var mat:=shell.material_override as StandardMaterial3D
    ck(mat!=null and mat.cull_mode==BaseMaterial3D.CULL_BACK and not mat.emission_enabled and mat.albedo_texture!=null,"existing single-sided, non-emissive glazed ceramic")
    ck(is_equal_approx(water.position.y,.74) and visual.find_children("ShieldLeaf*","MeshInstance3D",true,false).size()==3 and
       visual.find_children("LotusPetal*","MeshInstance3D",true,false).size()==10,"existing water level and all botanical detail preserved")
    ck(G.tri_count(jar)<=1000,"entire prop stays inside 1,000-triangle catalogue budget")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var d:=GLTFDocument.new();var st:=GLTFState.new()
        var err:=d.append_from_scene(jar,st)
        if err==OK:err=d.write_to_filesystem(st,args[0])
        ck(err==OK,"native specimen export")
    finish()

func finish() -> void:
    print("[LOTUS-VESSEL] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed>0))
