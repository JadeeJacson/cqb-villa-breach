extends RefCounted
## Scene-owned surface overrides. Do not change default material resources,
## cached primitive meshes, imported models, or any physical property.
const Surfaces=preload("res://scripts/world/materials/realistic_surfaces.gd")
const Scan=preload("res://scripts/world/materials/furniture_scan.gdshader")
const KINDS := ["shelf","laundry_basket","nightstand","wardrobe","desk","chair_dining","bed_single","armchair","tv_cabinet","kitchen_counter","dining_table","counter_reception","sink_counter","motel_bench"]
const ROLES := {
    "wood":["wood",Vector3(.122,.089,.071),.8,.60,.42],
    "wood_dark":["wood",Vector3(.122,.089,.071),.8,.55,.38],
    "fabric":["fabric",Vector3(.465,.476,.485),.25,.65,.30],
}

static func palette(defaults: Dictionary)->Dictionary:
    var result:={}
    for role in ROLES:
        var base:=defaults.get(role) as StandardMaterial3D
        if base==null or base.emission_enabled or base.albedo_texture!=null or base.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or base.metallic>0.0:
            continue
        var definition: Array=ROLES[role]
        var maps:=Surfaces.texture_set(definition[0])
        if maps.size()!=3 or maps.has(null):
            continue
        var scan:=ShaderMaterial.new()
        scan.shader=Scan
        scan.set_shader_parameter("base_color",base.albedo_color)
        scan.set_shader_parameter("base_roughness",base.roughness)
        scan.set_shader_parameter("scan_mean",definition[1])
        scan.set_shader_parameter("metres",definition[2])
        scan.set_shader_parameter("albedo_strength",definition[3])
        scan.set_shader_parameter("normal_strength",definition[4])
        for i in 3:
            scan.set_shader_parameter("scan_"+["albedo","normal","orm"][i],maps[i])
        result[base]=scan
    return result

static func apply(by_id: Dictionary)->Dictionary:
    var stats:={"records":0,"surfaces":0,"roles":0}
    if OS.get_environment("CQB_MOTEL_FURNITURE_SCAN")=="0":
        return stats
    var defaults:=MotelRingMaterials.default()
    var replacements:=palette(defaults)
    stats.roles=replacements.size()
    for id in by_id:
        var root: Node3D=by_id[id]
        var kind: String=root.get_meta("motel_kind","")
        if kind not in KINDS:
            continue
        var recipe: Dictionary=MotelRingPropFactory.CATALOG.data.kinds.get(kind,{})
        var has_import:=false
        for part in recipe.get("parts",[]):
            if part.has("model"): has_import=true
        if recipe.is_empty() or has_import:
            continue
        var changed:=0
        for child in root.get_children():
            if not child is MeshInstance3D or not child.mesh is ArrayMesh or child.material_override!=null:
                continue
            for i in child.mesh.get_surface_count():
                var base: Material=child.mesh.surface_get_material(i)
                if replacements.has(base) and child.get_surface_override_material(i)==null:
                    child.set_surface_override_material(i,replacements[base])
                    changed+=1
        if changed>0:
            stats.records+=1
            stats.surfaces+=changed
    return stats
