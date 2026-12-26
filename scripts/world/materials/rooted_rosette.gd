extends RefCounted
## Compact opaque, rooted ornamental rosette for an existing soil-filled
## planter. All vertices stay inside the original authored pot envelope.
## No physical nodes, animation, texture downloads, or global RNG.
const SEGMENTS := 9
const LEAF_COUNT := 15
static var _material: StandardMaterial3D

static func foliage_material() -> StandardMaterial3D:
    if _material==null:
        _material=StandardMaterial3D.new()
        _material.vertex_color_use_as_albedo=true
        _material.vertex_color_is_srgb=true
        _material.cull_mode=BaseMaterial3D.CULL_DISABLED
        _material.roughness=.88
        _material.metallic=0.0
    return _material

static func create(size: Vector3, soil_top: float, dark: Color, light: Color, seed: int, compact: bool=false) -> MeshInstance3D:
    var available := size.y-soil_top
    var random := RandomNumberGenerator.new()
    random.seed=seed
    var builder:=SurfaceTool.new()
    builder.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Stagger three tiers: longer spreading leaves, middle leaves, and
    # narrower upright buds. Each base starts 3mm inside the soil.
    var tiers := [[4,.32,.085,.43,.23],[4,.24,.073,.68,.13],[2,.135,.052,.91,.06]] if compact else [[6,.32,.078,.43,.23],[6,.24,.065,.68,.13],[3,.135,.043,.91,.06]]
    var segments := 6 if compact else SEGMENTS
    for tier in tiers.size():
        var config: Array=tiers[tier]
        for leaf in int(config[0]):
            var angle:=TAU*leaf/float(config[0])+tier*.52+random.randf_range(-.13,.13)
            var radial:=Vector2(cos(angle),sin(angle))
            var cross:=Vector2(-radial.y,radial.x)
            var length: float=config[1]*random.randf_range(.92,1.04)
            var width: float=config[2]*random.randf_range(.89,1.10)
            var rise: float=config[3]*random.randf_range(.93,1.02)
            var arch: float=config[4]
            var tint := dark.lerp(light,random.randf_range(.15,.72))
            for segment in segments:
                for side in 2:
                    for point: Vector2i in [Vector2i(segment,side),Vector2i(segment+1,side),Vector2i(segment+1,side+1),Vector2i(segment,side),Vector2i(segment+1,side+1),Vector2i(segment,side+1)]:
                        var t:=float(point.x)/segments
                        var across:=float(point.y-1)
                        var taper:=.018+.982*pow(maxf(sin(PI*t),0.0),.79)
                        var plan:=radial*(.012+length*t)+cross*(across*width*taper)
                        var lift:=rise*t+arch*sin(PI*t)
                        var ridge:=.035*sin(PI*t)*(1.0-absf(across))
                        var y:=soil_top-.003+available*(lift+ridge)
                        var color:=tint.lerp(light,t*.18)
                        builder.set_color(color.lightened(.08) if point.y==1 else color.darkened(.09))
                        builder.set_uv(Vector2(float(point.y)*.5,t))
                        builder.add_vertex(Vector3(plan.x*size.x,y,plan.y*size.z))
    builder.index()
    builder.generate_normals()
    var node:=MeshInstance3D.new()
    node.name="RootedRosette"
    node.mesh=builder.commit()
    node.material_override=foliage_material()
    node.set_meta("soft_foliage_no_cover",true)
    node.set_meta("rooted_leaf_count",10 if compact else LEAF_COUNT)
    node.set_meta("soil_top",soil_top)
    return node
