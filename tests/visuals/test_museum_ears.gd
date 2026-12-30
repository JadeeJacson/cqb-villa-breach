extends Node
## Confirm the production pottery's two drawn handles, not surrogate tubes.
const Props:=preload("res://scripts/props/props_lib.gd")
const G:=preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0

func ck(ok:bool,s:String)->void:
    checks+=1
    if not ok:failed+=1;print("EAR_FAIL ",s)

func key(v:Vector3)->Vector3i:
    return Vector3i(roundi(v.x*1000000),roundi(v.y*1000000),roundi(v.z*1000000))

func _ready()->void:run.call_deferred()

func run()->void:
    for row in [["catalog",.58,1.0],["exhibit",.40,.8]]:
        var label:String=row[0];var h:float=row[1];var s:float=row[2]
        var item:=Props.make("amphora",{"seed":2061,"h":h,"scale":s})
        add_child(item);var visual:=item.get_node("Visual")
        ck(visual.get_child_count()==3 and not item is CollisionObject3D,label+" unmodified assembly")
        var body:=visual.get_child(0) as MeshInstance3D;var expected:Material=body.get_active_material(0)
        ck(G.tri_count(body)==896 and expected.resource_name=="MuseumSpireSlip",label+" painted shell retained")
        var left:={}
        for x in [1,2]:
            var node:=visual.get_child(x) as MeshInstance3D
            var ar:=node.mesh.surface_get_arrays(0);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL];var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
            var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
            if ids.is_empty():
                for i in v.size():ids.append(i)
            var points:={};var edges:={};var errors:=0;var uv_errors:=0;var mirrored:=true
            var min_r:=INF;var max_r:=0.0;var ymin:=INF;var ymax:=-INF;var thick:=0.0
            for i in v.size():
                var q:=key(v[i]);var m:=key(Vector3(-v[i].x,v[i].y,v[i].z))
                if not points.has(q):points[q]=points.size()
                if x==1:left[q]=true
                elif not left.has(m):mirrored=false
                var r:=absf(v[i].x)/s;min_r=minf(min_r,r);max_r=maxf(max_r,r)
                ymin=minf(ymin,v[i].y/h);ymax=maxf(ymax,v[i].y/h);thick=maxf(thick,absf(v[i].z)/s)
                if not uv[i].is_finite() or uv[i].x<-.00001 or uv[i].x>1.00001 or uv[i].y<.805 or uv[i].y>.997:uv_errors+=1
                if not is_equal_approx(n[i].length(),1):errors+=1
            for j in range(0,ids.size(),3):
                var a:=ids[j];var b:=ids[j+1];var c:=ids[j+2]
                var face:=(v[c]-v[a]).cross(v[b]-v[a])
                if face.length_squared()<1e-15 or face.normalized().dot((n[a]+n[b]+n[c]).normalized())<.45:errors+=1
                var ua:=uv[a];var ub:=uv[b];var uc:=uv[c]
                if absf((ub-ua).cross(uc-ua))<1e-7:uv_errors+=1
                var pa:int=points[key(v[a])];var pb:int=points[key(v[b])];var pc:int=points[key(v[c])]
                for e in [Vector2i(mini(pa,pb),maxi(pa,pb)),Vector2i(mini(pb,pc),maxi(pb,pc)),Vector2i(mini(pc,pa),maxi(pc,pa))]:edges[e]=int(edges.get(e,0))+1
            var boundary:=0
            for e:int in edges.values():
                if e!=2:boundary+=1
            var title:=label+" ear "+str(x)
            print("EAR_NATIVE ",title," triangles=",ids.size()/3," boundary=",boundary," orientation=",errors," uv=",uv_errors," extent=",Vector3(min_r,max_r,thick))
            ck(boundary==0 and points.size()-edges.size()+ids.size()/3==2,title+" closed genus-zero clay handle, no missing strip or open caps")
            ck(errors==0,title+" plausible unit lighting normals and outward face orientation")
            ck(uv_errors==0 and node.get_active_material(0)==expected,title+" plain clay portion of shared painted-body resource")
            ck(min_r>.06 and min_r<.09 and max_r>.175 and max_r<.206 and thick>.012 and thick<.032 and ymin>.40 and ymin<.49 and ymax>.91 and ymax<.991,title+" substantial curved ear with original mount regions")
            if x==2:ck(mirrored and points.size()==left.size(),label+" geometrically mirrored ears")
        ck(G.tri_count(item)<=1170 and item.find_children("*","CollisionObject3D",true,false).is_empty(),label+" original art-only catalogue budget")
        var args:=OS.get_cmdline_user_args()
        if args.size()==1:
            var doc:=GLTFDocument.new();var state:=GLTFState.new();var e:=doc.append_from_scene(item,state)
            if e==OK:e=doc.write_to_filesystem(state,args[0].path_join(label+".glb"))
            ck(e==OK,label+" save actual assembled pottery")
        item.free()
    print("[MUSEUM-EARS] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
