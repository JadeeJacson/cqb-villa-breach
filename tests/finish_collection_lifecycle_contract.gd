extends SceneTree
var checks:=0
var failures:=0
var rows:Array[Dictionary]=[]
var snapshots:Array[Dictionary]=[]
const MATERIAL_PROPERTIES:Array[String]=["albedo_color","metallic","roughness","normal_enabled","normal_scale","roughness_texture_channel","metallic_texture_channel","emission_enabled","transparency","cull_mode"]
const TEXTURES:Array[String]=["albedo_texture","normal_texture","roughness_texture","metallic_texture"]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("FAIL ",label)
func _initialize()->void:
    call_deferred("run")
func digest(data:PackedByteArray)->String:
    var ctx:=HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(data)
    return ctx.finish().hex_encode()
func record_ref(refs:Dictionary,obj:Object,kind:String)->void:
    if obj!=null and not refs.has(obj.get_instance_id()):
        refs[obj.get_instance_id()]={"kind":kind,"ref":weakref(obj)}
func snapshot(art:Node3D)->Dictionary:
    var refs:Dictionary={}
    var images:Dictionary={}
    var texture_slots:=0
    var image_bytes:=0
    var image_refs:Dictionary={}
    var semantic_records:Array=[]
    record_ref(refs,art,"node")
    for node:Node in art.find_children("*","Node3D",true,false):
        record_ref(refs,node,"node")
    for node:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
        record_ref(refs,node,"node")
        record_ref(refs,node.mesh,"mesh")
        for surface in node.mesh.get_surface_count():
            var material:=node.mesh.surface_get_material(surface) as StandardMaterial3D
            record_ref(refs,material,"material")
            if material==null:continue
            var record:Dictionary={"mesh":String(node.name),"global_transform":node.global_transform,
                "surface":surface,"mesh_arrays":digest(var_to_bytes(node.mesh.surface_get_arrays(surface))),
                "material":material.resource_name,"properties":{},"textures":{}}
            for property in MATERIAL_PROPERTIES:
                record.properties[property]=material.get(property)
            for key in TEXTURES:
                var tex:Texture2D=material.get(key)
                if tex==null:
                    record.textures[key]=null
                    continue
                texture_slots+=1
                record_ref(refs,tex,"texture")
                if image_refs.has(tex.get_instance_id()):
                    record.textures[key]=image_refs[tex.get_instance_id()]
                    continue
                var img:=tex.get_image()
                check(img!=null and not img.is_empty(),"actual decoded texture")
                if img==null or img.is_empty():continue
                var data:=img.get_data()
                var hash:="%s:%s:%s:%s:%s" % [img.get_width(),img.get_height(),img.get_format(),img.has_mipmaps(),digest(data)]
                var bucket:Array=images.get(hash,[])
                bucket.append(tex.get_instance_id())
                images[hash]=bucket
                image_refs[tex.get_instance_id()]=hash
                record.textures[key]=hash
                image_bytes+=data.size()
            semantic_records.append(record)
    var counts:Dictionary={}
    for info in refs.values():
        var kind:String=info.kind
        counts[kind]=int(counts.get(kind,0))+1
    return {"refs":refs,"counts":counts,"texture_slots":texture_slots,
           "distinct_decoded_image_contents":images.size(),"texture_objects":image_refs.size(),
           "total_texture_object_decoded_bytes":image_bytes,
           "semantic_sha256":digest(var_to_bytes(semantic_records))}
func retained(prior:Dictionary,current:Dictionary)->Dictionary:
    var reused:Dictionary={}
    var stale:Dictionary={}
    for id in prior.refs:
        var entry:Dictionary=prior.refs[id]
        if entry.ref.get_ref()!=null:
            var kind:String=entry.kind
            var target:Dictionary=reused if current.refs.has(id) else stale
            target[kind]=int(target.get(kind,0))+1
    return {"reused":reused,"stale":stale}
func describe(state:Dictionary)->Dictionary:
    return {"counts":state.counts,"texture_slots":state.texture_slots,
        "distinct_decoded_image_contents":state.distinct_decoded_image_contents,
        "texture_objects":state.texture_objects,
        "total_texture_object_decoded_bytes":state.total_texture_object_decoded_bytes,
        "semantic_sha256":state.semantic_sha256}
class FaultGallery extends "res://scripts/lab/finish_collection/gallery.gd":
    var inject_failure := false
    var trial_refs:Array[WeakRef]=[]
    func load_specimen(key:String,value:String)->Node3D:
        if inject_failure and key=="ceiling":
            return null
        var model:=super.load_specimen(key,value)
        if inject_failure and model!=null:
            trial_refs.append(weakref(model))
            for node:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
                trial_refs.append(weakref(node.mesh))
        return model

func run()->void:
    var studio=load("res://scenes/labs/finish_collection.tscn").instantiate()
    root.add_child(studio)
    check(studio.art!=null,"initial art")
    if studio.art==null:
        quit(1)
        return
    var all_modes:Dictionary={}
    var semantic_by_variant:Dictionary={}
    var order:Array=[true,false] if "--reuse-first" in OS.get_cmdline_user_args() else [false,true]
    for reuse in order:
        check(studio.choose_collection("high","sage",reuse),"initial requested mode")
        var prior:=snapshot(studio.art)
        var initial:=describe(prior)
        var mode_rows:Array[Dictionary]=[]
        var mode_name:="reuse" if reuse else "baseline"
        check(prior.texture_objects==(15 if reuse else 39),"initial texture object count")
        for index in 12:
            var quality:String=["low","low","high","high"][index%4]
            var palette:String=["sage","neutral","neutral","sage"][index%4]
            var start:=Time.get_ticks_usec()
            check(studio.choose_collection(quality,palette,reuse),"actual variant switched")
            var elapsed:=Time.get_ticks_usec()-start
            await process_frame
            await process_frame
            var current:=snapshot(studio.art)
            var result:=retained(prior,current)
            var variant:="%s/%s" % [quality,palette]
            if not semantic_by_variant.has(variant):
                semantic_by_variant[variant]=current.semantic_sha256
            check(semantic_by_variant[variant]==current.semantic_sha256,"actual mesh, material and decoded slot semantic digest unchanged")
            mode_rows.append({"iteration":index+1,"quality":quality,"palette":palette,
                 "previous_reused":result.reused,"previous_stale":result.stale,
                 "headless_switch_usec":elapsed,"active":describe(current)})
            check(result.stale.is_empty(),"old unattached references released")
            check(current.counts.get("mesh",0)==19,"19 active mesh resources")
            check(current.texture_objects==(15 if reuse else 39),"active texture object count")
            check(current.texture_slots==52 and current.distinct_decoded_image_contents==15,"all slots and contents retained")
            check(int(result.reused.get("texture",0))==(15 if reuse else 0),"actual prior resource identity reuse")
            prior=current
        # Disable reuse or close the baseline display; all old objects must die.
        check(studio.choose_collection("high","sage",false),"rollback to unshared baseline")
        await process_frame
        await process_frame
        var rollback:=snapshot(studio.art)
        var released:=retained(prior,rollback)
        check(released.stale.is_empty() and released.reused.is_empty(),"rollback releases prior texture objects")
        check(rollback.texture_objects==39 and not studio.sharing_enabled,"baseline mode restored")
        all_modes[mode_name]={"initial":initial,"rows":mode_rows,"rollback":released,"restored":describe(rollback)}
    var final:=snapshot(studio.art)
    studio.free()
    await process_frame
    await process_frame
    var exit_state:=retained(final,{"refs":{}})
    check(exit_state.stale.is_empty(),"final art resources released after studio exit")
    # Failure during the last model load must not touch current art or retain staging objects.
    var fault:=FaultGallery.new()
    root.add_child(fault)
    var before:=snapshot(fault.art)
    fault.inject_failure=true
    check(not fault.choose_collection("low","neutral",true),"injected final specimen load failure")
    await process_frame
    await process_frame
    var after:=snapshot(fault.art)
    check(before.semantic_sha256==after.semantic_sha256 and before.refs.keys()==after.refs.keys(),"old display and object identities unchanged")
    check(fault.quality=="high" and fault.palette=="sage" and not fault.sharing_enabled,"old display mode preserved")
    for trial in fault.trial_refs:
        check(trial.get_ref()==null,"failed trial candidate released")
    var trial_ref_count:=fault.trial_refs.size()
    fault.free()
    await process_frame
    await process_frame
    check(retained(after,{"refs":{}}).stale.is_empty(),"fault test cleanup released")
    print("LIFECYCLE_EVIDENCE ",JSON.stringify({"mode_order":order,"modes":all_modes,"exit":exit_state,"fault_trial_refs":trial_ref_count,"checks":checks,"failures":failures}))
    print("FINISH_COLLECTION_LIFECYCLE_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
