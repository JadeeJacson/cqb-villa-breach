extends Node3D
const Builder:=preload("res://scripts/world/villa_living_builder.gd")
var checks:=0
var failed:=0
func ck(ok:bool,text:String)->void:
    checks+=1
    if not ok:failed+=1;print("SPUN_BRASS_FAIL ",text)
func _ready()->void:_run.call_deferred()
func _run()->void:
    var spec:=Builder._json(Builder.SPEC)
    var pack:=Builder._resources(spec)
    ck(pack.ok,"actual production assets and manifest")
    if not pack.ok:finish();return
    var registry:=Builder._materials(pack.scenes,spec.material_bindings)
    ck(registry.ok,"full material registry")
    if not registry.ok:finish();return
    var item:Node3D=pack.scenes.pendant_round.instantiate()
    add_child(item)
    var metrics:=Builder.geometry_statistics(item)
    var count:={}
    Builder._apply_materials(item,registry.shared,count)
    var brass:=item.find_child("pendant_round__VL_Brass",true,false) as MeshInstance3D
    var metal:=brass.get_active_material(0) as StandardMaterial3D
    var base:=brass.mesh.surface_get_material(0) as StandardMaterial3D
    ck(metrics==Builder.geometry_statistics(item) and metrics.triangles==1392,"existing whole pendant triangle and node budget")
    ck(brass!=null and brass.mesh.surface_get_array_index_len(0)==2880,"existing 960-triangle turned shell")
    ck(metal!=base and metal.resource_name=="VL_SpunBrass" and count.get("VL_SpunBrass",0)==1,"one intended finish, no shared source mutation")
    ck(metal.albedo_color.is_equal_approx(base.albedo_color),"original base brass tint retained")
    ck(metal.metallic>=.85 and metal.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not metal.emission_enabled,"metallic opaque shading, not baked glow")
    ck(metal.roughness_texture!=null and metal.normal_enabled and metal.normal_texture!=null,"micro-roughness and tangent-space turning marks")
    if metal.roughness_texture!=null and metal.normal_texture!=null:
        ck(metal.roughness_texture.get_size()==Vector2(512,512) and metal.normal_texture.get_size()==Vector2(512,512),"small shared finish maps")
        ck(metal.roughness_texture.get_image().has_mipmaps() and metal.normal_texture.get_image().has_mipmaps(),"both authored maps mipmapped")
        ck(metal.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED and metal.normal_scale>0 and metal.normal_scale<=.5,"controlled normal strength and scalar channel")
        ck(metal.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,"linear mipmapped angular filtering")
    var ar:=brass.mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
    var indices:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
    var tangents:PackedFloat32Array=ar[Mesh.ARRAY_TANGENT]
    var collapsed:=0;var seams:=0;var area_min:=1.0e6;var valid_tangent:=tangents.size()==4*uv.size()
    for i in range(0,indices.size(),3):
        var a:=uv[indices[i]];var b:=uv[indices[i+1]];var c:=uv[indices[i+2]]
        var area:=absf((b-a).cross(c-a))
        if area<.000002:collapsed+=1
        if maxf(a.x,maxf(b.x,c.x))-minf(a.x,minf(b.x,c.x))>.5:seams+=1
        area_min=minf(area_min,area)
    if valid_tangent:
        for j in uv.size():
            var t:=Vector3(tangents[j*4],tangents[j*4+1],tangents[j*4+2])
            if not t.is_finite() or absf(t.length()-1)>.015:valid_tangent=false
    print("SPUN_BRASS_CHART triangles=",indices.size()/3," collapsed=",collapsed," crossing=",seams," min_double_area=",area_min)
    ck(collapsed==0,"including bottom lip: no triangle collapses to a row")
    ck(seams==0,"no circumferential seam triangle crosses the atlas")
    ck(valid_tangent,"all imported tangent directions finite and unit-length")
    for pair in [["pendant_round__VL_BlackMetal","VL_BlackMetal"],["pendant_round__VL_Practical","VL_Practical"]]:
        var part:=item.find_child(pair[0],true,false) as MeshInstance3D
        ck(part!=null and part.get_active_material(0).resource_name==pair[1],pair[0]+" untouched")
    var emitter:=item.find_child("pendant_round__VL_Practical",true,false) as MeshInstance3D
    ck(emitter.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"original emitter shadow setting")
    for key in ["floor_lamp","pendant_linear","bookcase"]:
        var other:Node3D=pack.scenes[key].instantiate()
        var counts:={}
        Builder._apply_materials(other,registry.shared,counts)
        var unrelated:=other.find_child(key+"__VL_Brass",true,false) as MeshInstance3D
        ck(unrelated!=null and unrelated.get_active_material(0).resource_name=="VL_Brass" and not counts.has("VL_SpunBrass"),key+" brass unrelated")
        other.free()
    var sibling:Node3D=pack.scenes.pendant_round.instantiate()
    Builder._apply_materials(sibling,registry.shared,{})
    var copy:=sibling.find_child("pendant_round__VL_Brass",true,false) as MeshInstance3D
    ck(copy.get_active_material(0)==metal and copy.mesh==brass.mesh,"instances reuse the source mesh and material")
    sibling.free()
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var doc:=GLTFDocument.new();var state:=GLTFState.new()
        var err:=doc.append_from_scene(item,state)
        if err==OK:err=doc.write_to_filesystem(state,args[0])
        ck(err==OK,"native production material and geometry export")
    item.free();finish()
func finish()->void:print("[SPUN-BRASS] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
