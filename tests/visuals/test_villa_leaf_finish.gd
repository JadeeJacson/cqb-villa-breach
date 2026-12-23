extends Node
## Production Villa foliage, distinct from the procedural props-library plants.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const TARGETS := {
    "plant_large": [["VL_LeafLight",66],["VL_Leaf",130]],
    "garden_tree": [["VL_LeafLight",66],["VL_Leaf",130]],
    "garden": [["VL_LeafLight",24],["VL_Leaf",46]],
    "dining_props": [["VL_LeafLight",12]],
}
const ORIGINAL_TRIANGLES := {"plant_large":7324,"garden_tree":7324,"garden":11516,"dining_props":7292}
var checks := 0
var failed := 0
var shared_maps: Array[Texture2D] = []

func _ready() -> void:
    _run.call_deferred()

func _ok(condition: bool,label: String) -> void:
    checks+=1
    if not condition:
        failed+=1
        print("VILLA_LEAF_FINISH_FAIL ",label)

func _check_leaf(mi: MeshInstance3D,leaf_count: int,original_name: String) -> void:
    var a: Array=mi.mesh.surface_get_arrays(0)
    var pos: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var ids:=PackedInt32Array()
    if a[Mesh.ARRAY_INDEX]!=null:ids=a[Mesh.ARRAY_INDEX]
    if ids.is_empty():
        for i in pos.size():ids.append(i)
    var uv:=PackedVector2Array()
    if a[Mesh.ARRAY_TEX_UV]!=null:uv=a[Mesh.ARRAY_TEX_UV]
    var complete_uv:=uv.size()==pos.size()
    var collapsed:=0
    var uv_collapsed:=0
    var min_uv:=Vector2(INF,INF)
    var max_uv:=Vector2(-INF,-INF)
    for i in range(0,ids.size(),3):
        var j:=ids[i]
        var k:=ids[i+1]
        var l:=ids[i+2]
        if (pos[k]-pos[j]).cross(pos[l]-pos[j]).length_squared()<1e-15:
            collapsed+=1
        elif complete_uv:
            if absf((uv[k]-uv[j]).cross(uv[l]-uv[j]))<1e-10:uv_collapsed+=1
    for u in uv:
        min_uv=min_uv.min(u)
        max_uv=max_uv.max(u)
    _ok(ids.size()/3==leaf_count*28 and collapsed==0,str(mi.name)+": all useful authored leaf triangles, no collapsed tips")
    _ok(complete_uv and uv_collapsed==0 and min_uv.is_equal_approx(Vector2.ZERO) and max_uv.is_equal_approx(Vector2.ONE),
        str(mi.name)+": complete continuous per-leaf UVs")
    var m:=mi.get_active_material(0) as StandardMaterial3D
    _ok(m!=null and m.resource_name=="VL_Veined"+original_name.trim_prefix("VL_") and
        m.albedo_texture!=null and m.roughness_texture!=null and m.normal_enabled and m.normal_texture!=null,
        str(mi.name)+": real leaf vein colour/roughness/normal material")
    _ok(m!=null and m.cull_mode==BaseMaterial3D.CULL_DISABLED and
        m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and m.metallic==0.0,
        str(mi.name)+": remains opaque two-sided dielectric foliage")
    var original := mi.mesh.surface_get_material(0) as StandardMaterial3D
    _ok(m!=null and original!=null and m.albedo_color.is_equal_approx(original.albedo_color) and
        not m.texture_repeat and m.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED,
        str(mi.name)+": original foliage tint and controlled nonrepeating roughness sampling")
    var tangents := PackedFloat32Array()
    if a[Mesh.ARRAY_TANGENT]!=null:tangents=a[Mesh.ARRAY_TANGENT]
    var norms: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var tangent_ok:=tangents.size()==pos.size()*4
    if tangent_ok:
        for i in pos.size():
            var t:=Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])
            tangent_ok=tangent_ok and absf(t.length()-1.0)<.01 and absf(t.dot(norms[i]))<.02 and absf(absf(tangents[i*4+3])-1.0)<.001
    _ok(tangent_ok,str(mi.name)+": imported unit tangent basis for the normal map")
    var maps: Array[Texture2D]=[m.albedo_texture,m.roughness_texture,m.normal_texture]
    var good_maps:=true
    for tex in maps:
        good_maps=good_maps and tex!=null and tex.get_size()==Vector2(256,512) and tex.get_image().has_mipmaps()
    _ok(good_maps and m.normal_scale>.1 and m.normal_scale<.8,str(mi.name)+": three compact mipmapped maps and a subtle normal response")
    if shared_maps.is_empty():shared_maps=maps
    _ok(maps==shared_maps,str(mi.name)+": shared texture resources across colour variants and placements")
    print("VILLA_LEAF_MESH ",mi.name," leaves=",leaf_count," triangles=",ids.size()/3,
        " collapsed=",collapsed," uv=",uv.size()," material=",m.resource_name,
        " tint=",m.albedo_color," roughness=",m.roughness," cull=",m.cull_mode,
        " texture_repeat=",m.texture_repeat)

func _run() -> void:
    var spec:=Builder._json(Builder.SPEC)
    var assets:=Builder._resources(spec)
    _ok(assets.ok,"complete live asset registry")
    if not assets.ok:
        print(assets)
        get_tree().quit(1)
        return
    var materials:=Builder._materials(assets.scenes,spec.material_bindings)
    _ok(materials.ok,"complete live shared material registry")
    if not materials.ok:
        print(materials)
        get_tree().quit(1)
        return
    var args:=OS.get_cmdline_user_args()
    for key: String in TARGETS:
        var item: Node3D=assets.scenes[key].instantiate()
        add_child(item)
        var placements:=0
        for row in spec.instances:
            if row.asset==key:placements+=1
        _ok(placements>0 or key in spec.visual_groups,key+": actually used in production layout")
        Builder._apply_materials(item,materials.shared,{})
        var total_leaves:=0
        for row: Array in TARGETS[key]:
            var mi:=item.find_child(key+"__"+row[0],true,false) as MeshInstance3D
            _ok(mi!=null,key+"/"+str(row[0])+": real authored leaf node")
            if mi!=null:_check_leaf(mi,int(row[1]),row[0])
            total_leaves+=int(row[1])
        var geo:=Builder.geometry_statistics(item)
        _ok(geo.triangles==ORIGINAL_TRIANGLES[key]-total_leaves*4,key+": only known zero-area triangles removed")
        if key=="dining_props":
            var stem:=item.find_child("dining_props__VL_Leaf",true,false) as MeshInstance3D
            _ok(stem!=null and stem.get_active_material(0).resource_name=="VL_Leaf" and
                stem.get_active_material(0).albedo_texture==null,"unmodified dining stems retain original flat material")
        print("VILLA_LEAF_GEOMETRY ",key," ",geo," placements=",placements)
        if args.size()==1 and key in ["plant_large","dining_props"]:
            var doc:=GLTFDocument.new()
            var state:=GLTFState.new()
            var err:=doc.append_from_scene(item,state)
            if err==OK:err=doc.write_to_filesystem(state,args[0].path_join(key+".glb"))
            if err!=OK:
                push_error("leaf review export failed "+error_string(err))
                failed+=1
        item.free()
    print("[VILLA-LEAF-FINISH] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
