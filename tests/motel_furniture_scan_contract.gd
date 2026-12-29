extends Node3D
const Profile=preload("res://scripts/motel_ring/furniture_scan.gd")
const Factory=preload("res://scripts/motel_ring/prop_factory.gd")
const SPEC="res://data/levels/motel_ring/motel.props.json"
var checks:=0
var failures:=0
func check(ok: bool,label: String)->void:
    checks+=1
    if not ok:
        failures+=1
        printerr("MOTEL_FURNITURE_FAIL ",label)

func snapshot(root: Node3D)->Array:
    var result:=[]
    for child in root.get_children():
        if child is MeshInstance3D:
            result.append([child.transform,child.mesh.get_instance_id(),child.mesh.get_aabb(),child.mesh.get_faces().size()])
        elif child is CollisionShape3D:
            var value: Variant=child.shape.get_class()
            if child.shape is BoxShape3D: value=child.shape.size
            elif child.shape is ConvexPolygonShape3D: value=child.shape.points
            result.append([child.transform,value])
    return result

func visit()->Dictionary:
    var host:=Node3D.new()
    add_child(host)
    var records: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    var defaults:=MotelRingMaterials.default()
    var by_id:={}
    var before:={}
    var excluded_imports:=0
    for rec in records.props:
        var kind: String=rec.kind
        var recipe: Dictionary=Factory.CATALOG.data.kinds[kind]
        var imported:=false
        for part in recipe.get("parts",[]):
            if part.has("model"): imported=true
        if imported:
            excluded_imports+=1
            continue
        var node:=Factory.create(kind,rec.params)
        check(node!=null,"actual primitive source kind")
        node.position=Vector3(rec.position[0],rec.position[1],rec.position[2])
        node.rotation.y=deg_to_rad(float(rec.yaw_deg))
        host.add_child(node)
        by_id[rec.id]=node
        before[rec.id]=snapshot(node)
    check(by_id.size()==223 and excluded_imports==17,"actual full source record partition")
    OS.set_environment("CQB_MOTEL_FURNITURE_SCAN","0")
    check(Profile.apply(by_id).surfaces==0,"legacy arm leaves surfaces unchanged")
    OS.set_environment("CQB_MOTEL_FURNITURE_SCAN","1")
    var stats:=Profile.apply(by_id)
    var affected:=0
    var roles:={}
    var weak_materials:={}
    var changed:=0
    var mesh_ids:={}
    var collider_count:=0
    for id in by_id:
        var node: Node3D=by_id[id]
        var kind: String=node.get_meta("motel_kind","")
        check(snapshot(node)==before[id],"exact original geometry and collision: "+id)
        var per_record:=0
        for child in node.get_children():
            if child is CollisionShape3D: collider_count+=1
            if not child is MeshInstance3D: continue
            mesh_ids[child.mesh.get_instance_id()]=true
            for i in child.mesh.get_surface_count():
                var orig: Material=child.mesh.surface_get_material(i)
                var override: Material=child.get_surface_override_material(i)
                var role: String=""
                for key in Profile.ROLES:
                    if orig==defaults[key]: role=key
                if kind in Profile.KINDS and not role.is_empty():
                    check(override is ShaderMaterial and override.shader==Profile.Scan,"expected furniture role changed")
                    if override is ShaderMaterial:
                        var def: Array=Profile.ROLES[role]
                        check(override.get_shader_parameter("base_color")==orig.albedo_color,"original authored color retained")
                        check(override.get_shader_parameter("base_roughness")==orig.roughness,"original authored roughness anchor")
                        for channel in ["albedo","normal","orm"]:
                            var texture: Texture2D=override.get_shader_parameter("scan_"+channel)
                            check(texture!=null and texture.resource_path.ends_with(def[0]+"_"+channel+".webp"),"real scan map "+channel)
                        roles[role]=true
                        weak_materials[override.get_instance_id()]=weakref(override)
                    per_record+=1
                    changed+=1
                else:
                    check(override==null,"all other roles/kinds retained")
        if per_record>0: affected+=1
    check(affected==98 and stats.records==affected,"exact actual 98 furniture records")
    check(stats.surfaces==changed and changed>affected,"actual surface overrides")
    check(weak_materials.size()==3 and roles.size()==3 and stats.roles==3,"three shared scene-owned materials")
    check(defaults.wood.albedo_texture==null and defaults.wood_dark.albedo_texture==null and defaults.fabric.albedo_texture==null,"default materials not mutated")
    # P6's exact catalog/material pointers remain untouched; a second new
    # ordinary instance gets its original cache mesh without overrides.
    var fresh:=Factory.create("nightstand")
    check(fresh.get_node("Visual").get_surface_override_material(0)==null,"fresh original cache entry unaffected")
    fresh.free()
    check(Profile.apply(by_id).surfaces==0,"idempotent on already styled instances")
    host.free()
    return {"stats":stats,"weak":weak_materials,"colliders":collider_count,"unique_meshes":mesh_ids.size(),"records":by_id.size(),"excluded_imports":excluded_imports}

func _ready()->void:
    var saved:=OS.get_environment("CQB_MOTEL_FURNITURE_SCAN")
    var report:=visit()
    var retained:=0
    for ref: WeakRef in report.weak.values():
        if ref.get_ref()!=null: retained+=1
    check(retained==0,"scene-owned material overrides released after last instance")
    if saved.is_empty(): OS.unset_environment("CQB_MOTEL_FURNITURE_SCAN")
    else: OS.set_environment("CQB_MOTEL_FURNITURE_SCAN",saved)
    report.erase("weak")
    report["retained_materials"]=retained
    print("MOTEL_FURNITURE_EVIDENCE ",JSON.stringify(report))
    print("MOTEL_FURNITURE_CONTRACT checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
