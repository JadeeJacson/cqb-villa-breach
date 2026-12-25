extends RefCounted
## Shared gated visual palette. Materials are passed via the scene's existing
## builder interface; no global mutation of base caches, no lights or geometry.
## PropCatalog N2 shares custom primitive meshes by weak reference unless
## the legacy warm-cache rollback is explicitly selected.
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const SlabShader := preload("res://scripts/world/materials/scan_slab.gdshader")
const VERSION := "site-scan-v1"
const PROP_ROLES := {
    "wood":["wood",0.8,0.76], "wood_light":["wood",0.8,0.74], "wood_dark":["wood",0.8,0.82],
    "fabric":["fabric",0.35,0.95], "fabric_dark":["fabric",0.35,0.96],
    "cardboard":["cardboard",0.6,0.92],
    "metal_dark":["plaster",0.7,0.84], "grey_panel":["plaster",0.7,0.86],
    "steel":["steel",0.65,0.76], "grey_steel":["steel",0.65,0.80],
}

static func enabled(map_key: String) -> bool:
    # Deliberate rollout gate: only the TV station opts in at this stage.
    return map_key == "tv_station" and OS.get_environment("CQB_SITE_SCAN_LOOK") != "0"

static func building_set() -> Dictionary:
    var slab := ShaderMaterial.new()
    slab.shader = SlabShader
    for entry in [["top","concrete"],["underside","plaster"]]:
        var textures := Surfaces.texture_set(entry[1])
        slab.set_shader_parameter(entry[0]+"_albedo",textures[0])
        slab.set_shader_parameter(entry[0]+"_normal",textures[1])
        slab.set_shader_parameter(entry[0]+"_orm",textures[2])
    # Shared by all regular slabs and roof; stairs use a single exterior
    # matte concrete map instead of treating vertical risers as ceilings.
    var wall_ext := Surfaces.solid("concrete",1.8,Color("#a7a7a3"),0.93)
    var wall_int := Surfaces.solid("plaster",0.9,Color("#d2d1cc"),0.93)
    var rail := Surfaces.solid("plaster",0.7,Color("#777d82"),0.87)
    rail.normal_scale = 0.22
    var frame := Surfaces.solid("plaster",0.6,Color("#626971"),0.84)
    frame.normal_scale = 0.22
    var stair := Surfaces.solid("concrete",1.4,Color("#a1a2a0"),0.92)
    return {"wall_ext":wall_ext,"wall_int":wall_int,"slab":slab,"roof":slab,"rail":rail,"frame":frame,"stair":stair}

## Known standard roles only. Preserve handles to unrelated source materials
## (glass, indicators, patterned screens, mirror etc.). Cloning modified
## materials preserves the global PropMaterials cache. Object-local triplanar
## on moving furniture avoids world-space texture swimming.
static func prop_set(defaults: Dictionary) -> Dictionary:
    var out := defaults.duplicate()
    for key: String in PROP_ROLES:
        var base := defaults.get(key) as StandardMaterial3D
        if base == null or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or base.emission_enabled or base.albedo_texture != null:
            continue
        var role: Array = PROP_ROLES[key]
        var material := base.duplicate() as StandardMaterial3D
        var metal := 0.65 if key in ["steel","grey_steel"] else 0.0
        Surfaces.finish(material,role[0],role[1],base.albedo_color,role[2],metal)
        material.uv1_world_triplanar = false
        if role[0] == "plaster":
            material.normal_scale = 0.22
            material.roughness_texture = null
            material.ao_enabled = false
            material.ao_texture = null
        out[key] = material
    return out
