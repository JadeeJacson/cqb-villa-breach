extends SceneTree
var checks:=0
var failures:=0
const NAMES: Array[String] = ["retail-counter-high","retail-counter-low","column-high","column-low","ceiling-high","ceiling-low","bench-neutral-high","bench-neutral-low","bench-sage-high","bench-sage-low"]
const PROPERTIES: Array[String] = ["albedo_color","metallic","roughness","normal_enabled","normal_scale","roughness_texture_channel","metallic_texture_channel","emission_enabled","transparency","cull_mode"]
const TEXTURES: Array[String] = ["albedo_texture","normal_texture","roughness_texture","metallic_texture"]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FAIL ",label)
func _initialize()->void:
    call_deferred("run")
func read_model(path:String)->Node3D:
    var document:=GLTFDocument.new()
    var state:=GLTFState.new()
    if document.append_from_file(path,state)!=OK:
        return null
    return document.generate_scene(state) as Node3D
func compare_texture(a:Texture2D,b:Texture2D,label:String)->void:
    check((a==null)==(b==null),label+" presence")
    if a==null or b==null:
        return
    check(a.get_width()==b.get_width() and a.get_height()==b.get_height(),label+" dimensions")
    var ia:=a.get_image()
    var ib:=b.get_image()
    check(ia!=null and ib!=null and not ia.is_empty() and not ib.is_empty(),label+" actual decoded images")
    if ia!=null and ib!=null and not ia.is_empty() and not ib.is_empty():
        check(ia.get_format()==ib.get_format() and ia.has_mipmaps()==ib.has_mipmaps() and ia.get_data()==ib.get_data(),label+" identical decoded pixels")
func compare_models(a:Node3D,b:Node3D,key:String)->void:
    var aa:=a.find_children("*","MeshInstance3D",true,false)
    var bb:=b.find_children("*","MeshInstance3D",true,false)
    check(aa.size()==bb.size(),key+" mesh count")
    check(b.find_children("*","PhysicsBody3D",true,false).is_empty() and b.find_children("*","Light3D",true,false).is_empty(),key+" no physics or light")
    for i in mini(aa.size(),bb.size()):
        var ma:=aa[i] as MeshInstance3D
        var mb:=bb[i] as MeshInstance3D
        check(ma.name==mb.name and ma.transform==mb.transform,key+" mesh name/transform")
        check(ma.mesh.get_surface_count()==mb.mesh.get_surface_count(),key+" surface count")
        for surface in mini(ma.mesh.get_surface_count(),mb.mesh.get_surface_count()):
            check(ma.mesh.surface_get_arrays(surface)==mb.mesh.surface_get_arrays(surface),key+" exact actual surface arrays")
            var p:=ma.mesh.surface_get_material(surface) as StandardMaterial3D
            var q:=mb.mesh.surface_get_material(surface) as StandardMaterial3D
            check(p!=null and q!=null,key+" actual material")
            if p==null or q==null:continue
            for property in PROPERTIES:
                check(p.get(property)==q.get(property),key+" "+property)
            for property in TEXTURES:
                compare_texture(p.get(property),q.get(property),key+" "+property)
func original_path(key:String)->String:
    if key.begins_with("bench-"):
        var parts:=key.split("-")
        return "res://artifacts/upholstered_bench_art_lab/%s/upholstered-bench-%s.glb" % [parts[1],parts[2]]
    if key.begins_with("retail-counter-"):
        return "res://artifacts/retail_counter_art_lab/"+key+".glb"
    return "res://artifacts/architectural_finishes_lab/"+key+".glb"
func run()->void:
    for key in NAMES:
        var a:=read_model(original_path(key))
        var b:=read_model("res://artifacts/finish_collection/"+key+".gltf")
        check(a!=null and b!=null,key+" both actual assets load")
        if a!=null and b!=null:
            root.add_child(a);root.add_child(b)
            compare_models(a,b,key)
            a.free();b.free()
        elif a!=null:a.free()
        elif b!=null:b.free()
    await process_frame
    print("SHARED_FINISH_ASSETS_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
