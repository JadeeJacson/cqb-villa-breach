extends Node
## Check the actual catalogue urn and the dimensions used by the exhibit.
const Props:=preload("res://scripts/props/props_lib.gd")
const G:=preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("AMPHORA_FAIL ",label)
func key(v:Vector3)->Vector3i:return Vector3i(roundi(v.x*100000),roundi(v.y*100000),roundi(v.z*100000))
func _ready()->void:run.call_deferred()
func run()->void:
    var shared:Material
    for row in [["catalog",.58,1.0],["exhibit",.40,.8]]:
        var name_:String=row[0];var h:float=row[1];var scale_:float=row[2]
        var item:=Props.make("amphora",{"seed":2061,"h":h,"scale":scale_})
        add_child(item)
        var visual:=item.get_node("Visual")
        var shell:=visual.get_child(0) as MeshInstance3D
        ck(shell!=null and item.get_meta("prop")=="amphora",name_+" actual catalogue export")
        ck(visual.get_child_count()==3,name_+" clay body and two handles; no freestanding painted rings")
        ck(G.tri_count(item)<=1170,name_+" existing catalogue budget")
        var ar:=shell.mesh.surface_get_arrays(0);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=ar[Mesh.ARRAY_NORMAL];var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
        var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
        if ids.is_empty():
            for i in v.size():ids.append(i)
        var points:={};var edges:={};var zero:=0;var wrong:=0;var bad_uv:=0
        var misplaced_uv:=0;var sealed:=false;var bottom:=false;var inner:=0;var outer:=0
        var ymin:=INF;var ymax:=-INF;var radius:=0.0;var uv_ok:=true
        for i in v.size():
            var pos:=v[i];var r:=Vector2(pos.x,pos.z).length()
            ymin=minf(ymin,pos.y);ymax=maxf(ymax,pos.y);radius=maxf(radius,r)
            var k:=key(pos)
            if not points.has(k):points[k]=points.size()
            if r<.02*scale_ and pos.y>.68*h:sealed=true
            if r<.002*scale_ and pos.y>.02*h and pos.y<.09*h:bottom=true
            uv_ok=uv_ok and uv[i].is_finite() and uv[i].x>=-.00001 and uv[i].x<=1.00001 and uv[i].y>=-.00001 and uv[i].y<=1.00001
        for j in range(0,ids.size(),3):
            var a:=ids[j];var b:=ids[j+1];var c:=ids[j+2]
            var face:=(v[c]-v[a]).cross(v[b]-v[a])
            if face.length()<.00000001:zero+=1;continue
            var mid:=(v[a]+v[b]+v[c])/3
            var normal:=(normals[a]+normals[b]+normals[c]).normalized()
            if face.normalized().dot(normal)<.05:wrong+=1
            if mid.y>.20*h and mid.y<.83*h:
                var sign_:= face.normalized().dot(Vector3(mid.x,0,mid.z).normalized())
                var mean_v:float=(uv[a].y+uv[b].y+uv[c].y)/3.0
                if sign_>.4:
                    outer+=1
                    if absf(mean_v-(.035+.735*mid.y/h))>.003:misplaced_uv+=1
                elif sign_<-.4:
                    inner+=1
                    if mean_v<.81:misplaced_uv+=1
            var ua:=uv[a];var ub:=uv[b];var uc:=uv[c]
            if absf((ub-ua).cross(uc-ua))<.00000004 or maxf(ua.x,maxf(ub.x,uc.x))-minf(ua.x,minf(ub.x,uc.x))>.07:bad_uv+=1
            var p:int=points[key(v[a])];var q:int=points[key(v[b])];var r:int=points[key(v[c])]
            for e in [Vector2i(mini(p,q),maxi(p,q)),Vector2i(mini(q,r),maxi(q,r)),Vector2i(mini(r,p),maxi(r,p))]:edges[e]=int(edges.get(e,0))+1
        var open_edges:=0
        for n:int in edges.values():
            if n!=2:open_edges+=1
        print("AMPHORA_SOURCE ",name_," body=",ids.size()/3," all=",G.tri_count(item)," wrong=",wrong," zero=",zero," open_edges=",open_edges," painted_uv_errors=",bad_uv)
        ck(zero==0 and wrong==0,name_+" surface front orientation agrees with lighting normals")
        ck(open_edges==0,name_+" watertight ceramic manifold, only the vessel cavity is open")
        ck(not sealed and bottom and inner>50 and outer>80,name_+" genuine open neck, inner walls and ceramic floor")
        ck(is_zero_approx(ymin) and absf(ymax-h)<.0001 and absf(radius-.150*scale_)<.0001,name_+" retains source exterior bounds")
        ck(misplaced_uv==0 and inner>50 and outer>80,name_+" clay interior uses plain atlas; exterior motif stays at authored height")
        ck(uv_ok and bad_uv==0,name_+" continuous circumference, non-overlapping exterior/interior layout")
        var mat:=shell.get_active_material(0) as StandardMaterial3D
        ck(mat!=null and mat.resource_name=="MuseumSpireSlip" and mat.albedo_texture!=null and mat.roughness_texture!=null,name_+" fired-clay and painted slip maps")
        if mat!=null and mat.resource_name=="MuseumSpireSlip":
            ck(mat.albedo_texture.get_size()==Vector2(1024,512) and mat.roughness_texture.get_size()==Vector2(512,256),name_+" compact maps and shared original design")
            ck(mat.albedo_texture.get_image().has_mipmaps() and mat.roughness_texture.get_image().has_mipmaps() and mat.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED,name_+" mipmapped matte scalar detail")
            ck(mat.cull_mode==BaseMaterial3D.CULL_BACK and not mat.emission_enabled and mat.metallic==0,name_+" normal single-sided unlit-by-itself clay")
            if shared!=null:ck(mat==shared,"shared surface resource across both physical sizes")
            shared=mat
        var handles:=0
        for mi:MeshInstance3D in visual.find_children("*","MeshInstance3D",true,false):
            if mi!=shell and G.tri_count(mi)==36:handles+=1
        ck(handles==2 and item.find_children("*","CollisionObject3D",true,false).is_empty(),name_+" both original handles and art-only scope")
        var args:=OS.get_cmdline_user_args()
        if args.size()==1:
            var doc:=GLTFDocument.new();var state:=GLTFState.new();var err:=doc.append_from_scene(item,state)
            if err==OK:err=doc.write_to_filesystem(state,args[0].path_join(name_+".glb"))
            ck(err==OK,name_+" native actual materials export")
        item.free()
    print("[MUSEUM-AMPHORA] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
