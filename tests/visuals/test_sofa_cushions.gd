extends Node3D
## Inspect the actual sofa assembled by the Villa rather than a standalone sample material.
const Living:=preload("res://scripts/world/villa_living_builder.gd")
var checks:=0;var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("SOFA_FAIL ",label)
func _ready()->void:run.call_deferred()
func export_sofa(sofa:Node3D,path:String)->bool:
    var copy:=Node3D.new();copy.name="VillaOriginalSofa";add_child(copy)
    for mi:MeshInstance3D in sofa.find_children("*","MeshInstance3D",true,false):
        var part:=MeshInstance3D.new();part.name=mi.name;part.mesh=mi.mesh;copy.add_child(part)
        part.transform=sofa.global_transform.affine_inverse()*mi.global_transform
        for i in part.mesh.get_surface_count():part.set_surface_override_material(i,mi.get_active_material(i))
    var doc:=GLTFDocument.new();var st:=GLTFState.new();var err:=doc.append_from_scene(copy,st)
    if err==OK:err=doc.write_to_filesystem(st,path)
    copy.free();return err==OK
func done()->void:print("[SOFA-CUSHIONS] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(int(failed>0))
func sample(sofa:Node3D,texture_ids:Dictionary)->void:
    var batches:=sofa.find_children("*","MeshInstance3D",true,false)
    ck(batches.size()==6,"six existing material batches")
    var tri_count:=0
    for part:MeshInstance3D in batches:tri_count+=part.mesh.surface_get_array_index_len(0)/3
    ck(tri_count==8804,"whole sofa triangle budget")
    for key:String in ["VL_FabricOlive","VL_FabricRust"]:
        var mi:=sofa.get_node("sofa__"+key) as MeshInstance3D
        var cover:=mi.get_active_material(0) as StandardMaterial3D
        ck(mi.mesh.get_surface_count()==1 and mi.get_blend_shape_count()==0,"single actual static cover surface")
        ck(cover!=null and cover.resource_name==Living.SCATTER_COVERS[mi.name][1],"only intended new cover on each real placement")
        if cover==null:continue
        ck(cover.albedo_texture!=null and cover.albedo_color.is_equal_approx(Color.WHITE) and cover.metallic==0.0 and not cover.emission_enabled,"dyed linen, no glowing or metallic surface")
        ck(cover.albedo_texture.get_image().has_mipmaps() and cover.albedo_texture.get_size()==Vector2(512,512),"compact mipmapped dye")
        ck(cover.normal_texture!=null and cover.roughness_texture!=null and cover.ao_texture!=null and cover.normal_enabled,"real catalog fibre normal and microsurface retained")
        if texture_ids.has(key):
            ck(texture_ids[key]==cover.albedo_texture,"both real assembly paths share the same dye texture")
        else:texture_ids[key]=cover.albedo_texture
        var a:=mi.mesh.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
        var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var tang:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
        var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
        var max_tri:=0.0;var min_tri:=1.0;var uv_min:=1.0
        for i in range(0,ix.size(),3):
            var a0:=ix[i];var a1:=ix[i+1];var a2:=ix[i+2]
            var area:float=(p[a1]-p[a0]).cross(p[a2]-p[a0]).length()*.5
            max_tri=maxf(max_tri,area);min_tri=minf(min_tri,area)
            uv_min=minf(uv_min,absf((uv[a1]-uv[a0]).cross(uv[a2]-uv[a0])))
        var peak:=0.0;var corner:=0.0;var middle:=0;var edge_count:=0;var finite:=true
        for k in p.size():
            var radial:=Vector2(p[k].x,p[k].y).length()
            if radial<.09:middle+=1;peak=maxf(peak,absf(p[k].z))
            if radial>.22:corner=maxf(corner,absf(p[k].z));edge_count+=1
            var t:=Vector3(tang[4*k],tang[4*k+1],tang[4*k+2])
            finite=finite and p[k].is_finite() and ns[k].is_finite() and absf(ns[k].length()-1)<.003 and absf(t.length()-1)<.003 and absf(t.dot(ns[k]))<.003
        ck(ix.size()/3==560 and min_tri>0.0000002 and max_tri<.0030,"no giant panels, all 560 valid triangles")
        ck(uv_min>.0000005 and uv.size()==p.size() and finite,"valid source cloth charts with finite perpendicular normal/tangent")
        ck(middle>=8 and edge_count>20 and peak>.066 and corner<.033,"stuffed crown and much thinner corner transitions")
        var rs:=RenderingServer.mesh_get_surface(mi.mesh.get_rid(),0)
        ck(rs.get("lods",[]).size()>=1,"engine keeps a reduced level for the new cloth")
        print("SOFA_NATIVE ",key," tris=",ix.size()/3," max_face_cm2=",max_tri*10000," highest_center_mm=",peak*1000," corner_mm=",corner*1000," min_area=",min_tri," min_uv=",uv_min," LOD_modes=",rs.get("lods",[]).size())
    ck(texture_ids["VL_FabricOlive"]!=texture_ids["VL_FabricRust"],"two original designs, not a duplicate recolor")
func run()->void:
    var world:=Node3D.new();add_child(world);var result:=Living.create(world)
    ck(result.get("ok",false),"actual Villa constructed")
    if not result.get("ok",false):print(result);done();return
    for key in ["sofa__VL_FabricOlive","sofa__VL_FabricRust"]:
        var pair:Array=Living.SCATTER_COVERS[key]
        var original:StandardMaterial3D=result.materials.shared[pair[0]]
        var finished:StandardMaterial3D=result.materials.shared[pair[1]]
        ck(original!=finished and original.normal_texture==finished.normal_texture and original.roughness_texture==finished.roughness_texture and original.ao_texture==finished.ao_texture and original.normal_scale==finished.normal_scale,"catalog normal/roughness/AO reused by exact reference")
        ck(original.albedo_texture!=finished.albedo_texture and original.albedo_color!=Color.WHITE and result.binding_counts[pair[1]]==1,"dyed precisely one real visible cover without mutating original all-purpose linen")
    var backdrop:=Node3D.new();add_child(backdrop);var menu:=Living.create_backdrop(backdrop)
    ck(menu.get("ok",false),"actual furnished menu constructed")
    var textures:Dictionary={}
    for host:Node3D in [world,backdrop]:
        var sofas:=host.find_children("living_sofa","Node3D",true,false);ck(sofas.size()==1,"real furniture present once")
        if sofas.size()!=1:done();return
        var sofa:=sofas[0] as Node3D
        ck(sofa.get_meta("asset_id")=="sofa" and sofa.position.is_equal_approx(Vector3(-5.45,0,2.3)),"actual placed sofa not standalone prototype")
        sample(sofa,textures)
        var unaltered:=true;var other_count:=0
        for pad:MeshInstance3D in host.find_children("*__VL_FabricOlive","MeshInstance3D",true,false):
            if pad.name==&"sofa__VL_FabricOlive":continue
            var m:=pad.get_active_material(0) as StandardMaterial3D
            unaltered=unaltered and m!=null and m.resource_name=="VL_FabricOlive" and m.albedo_texture not in textures.values()
            other_count+=1
        ck(unaltered and other_count>1,"existing dining/armchair pads keep old plain material")
        var args:=OS.get_cmdline_user_args()
        if host==world and args.size()==1:ck(export_sofa(sofa,args[0].path_join("sofa.glb")),"complete original furnished sofa export")
    world.free();backdrop.free();done()
