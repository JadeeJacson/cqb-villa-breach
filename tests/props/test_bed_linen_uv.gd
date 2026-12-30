extends SceneTree
const Factory:=preload("res://scripts/props/prop_furniture.gd")
const Geo:=preload("res://scripts/props/props_geo.gd")
var checks:=0
var errors:=0
func ck(ok:bool,what:String):
    checks+=1
    if not ok: errors+=1;print("LINEN_FAIL ",what)
func _initialize():run.call_deferred()
func run():
    var bed:=Factory.bed_double({"seed":461})
    var other:=Factory.bed_double({"seed":987})
    var whole_min:=INF;var whole_max:=0.
    for i in range(10,15):
        var mesh:=bed.get_child(i) as MeshInstance3D
        var surface:=mesh.mesh.surface_get_arrays(0)
        var v:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
        var uv:PackedVector2Array=surface[Mesh.ARRAY_TEX_UV]
        var t:PackedFloat32Array=surface[Mesh.ARRAY_TANGENT]
        var n:PackedVector3Array=surface[Mesh.ARRAY_NORMAL]
        var h:int=[14,12,10,10,10][i-10]
        var size:Vector3=[Vector3(1.9,.26,1.96),Vector3(1.94,.14,1.302),Vector3(1.9,.07,.34),Vector3(.62,.14,.36),Vector3(.62,.14,.36)][i-10]
        var pow_:float=[9.,5.,3.6,3.2,3.2][i-10]
        var built:=Geo.rounded_box(size,pow_,null,Vector3.ZERO,h)
        var raw:=built.mesh.surface_get_arrays(0)
        var expected:PackedVector3Array=raw[Mesh.ARRAY_VERTEX]
        var identical:=expected.size()==v.size()
        if identical:
            for k in v.size():identical=identical and expected[k].distance_to(v[k])<.000002
        ck(identical,"original surface vertices for fabric piece "+str(i))
        built.free()
        var mat:=mesh.get_active_material(0) as StandardMaterial3D
        var scale_uv:=Vector2(mat.uv1_scale.x,mat.uv1_scale.y)
        var bounded:=true;var metric:=true;var tangents:=true;var faces:=0;var top_count:=0
        for j in range(0,v.size(),3):
            var e1:=v[j+1]-v[j];var e2:=v[j+2]-v[j];var normal:=e2.cross(e1)
            if normal.length()<1e-7:continue
            var u:=(uv[j+1]-uv[j])*scale_uv*.24
            var w:=(uv[j+2]-uv[j])*scale_uv*.24
            var ratio:=absf(u.cross(w))/normal.length()
            whole_min=minf(whole_min,ratio);whole_max=maxf(whole_max,ratio)
            bounded=bounded and ratio>=.574 and ratio<=1.004
            if normal.y>0 and normal.abs().max_axis_index()==1:
                top_count+=1
                metric=metric and u.distance_to(Vector2(e1.x,e1.z))<.0002 and w.distance_to(Vector2(e2.x,e2.z))<.0002
            for c in range(j,j+3):
                var tangent:=Vector3(t[c*4],t[c*4+1],t[c*4+2])
                tangents=tangents and tangent.is_finite() and absf(tangent.length()-1)<.015 and absf(tangent.dot(n[c]))<.025
            faces+=1
        ck(faces>90 and top_count>25,"broad top and curved sides exercised")
        ck(bounded,"nonstretched metric projection throughout")
        ck(metric,"straight grain across complete top panels")
        ck(tangents,"finite unit tangents perpendicular to shading normals")
        ck(mesh.mesh==other.get_child(i).mesh and mat!=other.get_child(i).get_active_material(0),"different seed color shares only geometry")
    ck(bed.get_child(13).mesh==bed.get_child(14).mesh,"pair of pillows shares linen geometry")
    ck(Geo.tri_count(bed)==1945,"whole bed has unchanged triangle count")
    print("LINEN area ratios ",whole_min," to ",whole_max," checks=",checks," errors=",errors)
    bed.free();other.free();quit(int(errors>0))
