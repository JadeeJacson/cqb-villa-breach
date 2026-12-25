extends Node
const Profile := preload("res://scripts/world/materials/site_scan_profile.gd")
const Legacy := preload("res://scripts/world/site/site_materials.gd")
const Builder := preload("res://scripts/world/site/site_level_builder.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("SITE_SCAN_FAIL ",label)

func snapshot(root: Node3D) -> Dictionary:
    var out := {}
    for node in root.find_children("*","",true,false):
        if node is MeshInstance3D:
            out[str(root.get_path_to(node))]=[node.global_transform,node.mesh.get_aabb(),node.mesh.get_faces().size()]
        elif node is CollisionShape3D:
            out[str(root.get_path_to(node))]=[node.global_transform,node.shape.size]
        elif node is MultiMeshInstance3D:
            out[str(root.get_path_to(node))]=[node.global_transform,node.multimesh.mesh.get_aabb(),node.multimesh.instance_count]
    return out

func _ready() -> void:
    var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/tv_station/tv_station.geometry.json"))
    var old := Builder.new()
    var candidate := Builder.new()
    old.name = "Legacy"
    candidate.name = "Scanned"
    add_child(old)
    add_child(candidate)
    old.materials = Legacy.building_set()
    candidate.materials = Profile.building_set()
    var baseline := old.build(level)
    var enhanced := candidate.build(level)
    check(baseline==enhanced,"actual source geometry counts")
    check(baseline.walls==level.walls.size() and baseline.slabs==level.slabs.size() and baseline.windows==level.windows.size() and baseline.stairs==level.stairs.size(),"actual exported records")
    var old_snapshot := snapshot(old)
    var new_snapshot := snapshot(candidate)
    check(old_snapshot.size()>0 and old_snapshot==new_snapshot,"same mesh/collision transforms and bounds")
    for key in candidate.materials:
        var material: Material = candidate.materials[key]
        if key in ["slab","roof"]:
            check(material is ShaderMaterial and material.get_shader_parameter("top_albedo")!=null and material.get_shader_parameter("underside_normal")!=null,"real slab/ceiling scan "+key)
            check(material.get_shader_parameter("top_albedo")!=material.get_shader_parameter("underside_albedo"),"distinct floor and ceiling "+key)
        else:
            check(material is StandardMaterial3D and material.albedo_texture!=null and material.normal_texture!=null and material.uv1_world_triplanar,"real world-scale structure "+key)
    check(candidate.materials.slab==candidate.materials.roof,"shared slab material")
    check(not candidate.materials.has("glass"),"preserve original glass material path")
    var defaults := PropMaterials.default()
    var palette := Profile.prop_set(defaults)
    check(defaults.size()==palette.size(),"same material key set")
    var modified := 0
    for key in defaults:
        if palette[key]==defaults[key]:
            continue
        modified += 1
        check(key in Profile.PROP_ROLES and defaults[key].albedo_texture==null,"only known roles; original cache untouched "+key)
        check(palette[key].albedo_color==defaults[key].albedo_color and palette[key].normal_texture!=null and palette[key].uv1_triplanar and not palette[key].uv1_world_triplanar,"local scan, unchanged tint "+key)
    for key in ["glass","mirror","screen","led","led_warm","chroma_green","plastic"]:
        check(palette[key]==defaults[key],"preserve special material "+key)
    check(modified>0,"actual base palette upgraded")
    var custom := StandardMaterial3D.new()
    custom.emission_enabled=true
    check(Profile.prop_set({"wood":custom}).wood==custom,"unknown emissive variant fallback")
    var original := OS.get_environment("CQB_SITE_SCAN_LOOK")
    OS.set_environment("CQB_SITE_SCAN_LOOK","1")
    check(Profile.enabled("tv_station") and not Profile.enabled("mall_reset") and not Profile.enabled("motel"),"bounded rollout")
    OS.set_environment("CQB_SITE_SCAN_LOOK","0")
    check(not Profile.enabled("tv_station"),"rollback")
    if original.is_empty(): OS.unset_environment("CQB_SITE_SCAN_LOOK")
    else: OS.set_environment("CQB_SITE_SCAN_LOOK",original)
    print("SITE_SCAN_CONTRACT checks=%d failures=%d geometry=%s snapshot=%d modified_prop_roles=%d" % [checks,failures,JSON.stringify(enhanced),new_snapshot.size(),modified])
    get_tree().quit(0 if failures==0 else 1)
