extends SceneTree
const F=preload("res://scripts/props/prop_furniture.gd")
const G=preload("res://scripts/props/props_geo.gd")
var total:=0
var fails:=0
func ck(ok:bool,msg:String):
    total+=1
    if not ok:fails+=1;print("SOFA_UV_FAIL ",msg)
func _initialize():run.call_deferred()
func run():
    for dims:Vector2 in [Vector2(2.6,.98),Vector2(2.18,.84)]:
        var a:=F.sofa_3seat({"w":dims.x,"d":dims.y})
        var b:=F.sofa_3seat({"w":dims.x,"d":dims.y,"seed":477})
        var min_ratio:=INF;var max_ratio:=-INF
        for idx in [0,2,3,4,5,6,7,8,9,10,11,19]:
            var m:=a.get_child(idx) as MeshInstance3D
            var mat:=m.get_active_material(0) as StandardMaterial3D
            var scale_uv:=Vector2(mat.uv1_scale.x,mat.uv1_scale.y)*.24
            var ar:=m.mesh.surface_get_arrays(0)
            var pos:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
            var tangents:PackedFloat32Array=ar[Mesh.ARRAY_TANGENT] if ar[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
            var normals:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
            var valid:=true;var knot:=true;var warp:=true
            for j in range(0,pos.size(),3):
                var d1:=pos[j+1]-pos[j];var d2:=pos[j+2]-pos[j];var n:=d2.cross(d1)
                if n.length()<.0000001:continue
                var du:=(uv[j+1]-uv[j])*scale_uv;var dv:=(uv[j+2]-uv[j])*scale_uv
                var ratio:=absf(du.cross(dv))/n.length()
                min_ratio=minf(min_ratio,ratio);max_ratio=maxf(max_ratio,ratio)
                valid=valid and ratio>.57 and ratio<1.006
                # The crown and the front are each a continuous piece of cloth.
                if n.abs().max_axis_index()==1 and n.y>0:
                    warp=warp and du.distance_to(Vector2(d1.x,d1.z))<.0002 and dv.distance_to(Vector2(d2.x,d2.z))<.0002
                elif n.abs().max_axis_index()==2 and n.z>0:
                    warp=warp and du.distance_to(Vector2(-d1.x,d1.y))<.0002 and dv.distance_to(Vector2(-d2.x,d2.y))<.0002
                for k in range(j,j+3):
                    if tangents.size()!=4*pos.size():knot=false;break
                    var t:=Vector3(tangents[4*k],tangents[4*k+1],tangents[4*k+2])
                    knot=knot and t.is_finite() and absf(t.length()-1)<.02 and absf(t.dot(normals[k]))<.03
            ck(valid,"bounded fabric density "+str(idx))
            ck(knot,"tangents follow material "+str(idx))
            ck(warp,"straight warp on crown/front "+str(idx))
            ck(m.mesh==b.get_child(idx).mesh,"shared upholstery, independent of dye")
            ck(mat!=b.get_child(idx).get_active_material(0),"dye seed remains unique")
        ck(a.get_child(2).mesh==a.get_child(4).mesh and a.get_child(3).mesh==a.get_child(7).mesh,"seats and backs instanced")
        ck(G.tri_count(a)==3924,"exact triangle budget")
        print("area ratio ",min_ratio,"..",max_ratio);a.free();b.free()
    var charts=preload("res://scripts/props/bed_linen_finish.gd")
    var m:=StandardMaterial3D.new()
    var first:=charts.panel(Vector3(.35,.12,.3),4.,m,Vector3.ZERO,6)
    var positions:PackedVector3Array=first.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    for i in 72:
        charts.panel(Vector3(.45+i*.007,.12,.3),4.,m,Vector3.ZERO,6).free()
    ck(charts._panels.size()<=64,"unusual widths cannot grow the process cache indefinitely")
    ck(first.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==positions,"evicting cache entries does not invalidate displayed furniture")
    var raw:=G.rounded_box(Vector3(.35,.12,.3),4.,null,Vector3.ZERO,6)
    ck(raw.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==positions,"unmodified rounded box silhouette")
    raw.free();first.free()
    print("Sofa charts: ",total," checks, ",fails," failed");quit(int(fails>0))
