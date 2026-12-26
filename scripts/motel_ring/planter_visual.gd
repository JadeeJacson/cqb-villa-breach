extends RefCounted
## Cosmetic courtyard planter adapter; authoritatively recognizes the
## existing primitive catalog recipe and only its two shrub cylinders.
const Rosette=preload("res://scripts/world/materials/rooted_rosette.gd")
const SoilSize:=Vector3(1.64,.012,1.04)
const SoilTop:=1.312
static var _soil_mesh: BoxMesh
static var _soil_material: StandardMaterial3D

static func install(root: Node3D, id: String, trimmed_meshes: Variant = null) -> bool:
    if OS.get_environment("CQB_MOTEL_ROOTED_PLANTERS")=="0":
        return false
    if root.get_meta("motel_kind","")!="motel_planter":
        return false
    var recipe: Dictionary=MotelRingPropFactory.CATALOG.data.kinds.get("motel_planter",{})
    # A changed catalog is not automatically covered by this specific look.
    if recipe.get("parts",[]) != [
        {"box":[2.0,1.25,1.4],"pos":[0.0,.625,0.0],"mat":"grey_panel"},
        {"box":[1.8,.1,1.2],"pos":[0.0,1.25,0.0],"mat":"wood_dark"},
        {"cyl":[.45,.65],"pos":[-.4,1.55,0.0],"mat":"fabric_dark"},
        {"cyl":[.35,.5],"pos":[.5,1.5,0.0],"mat":"fabric_dark"}]:
        return false
    var visual:=root.get_node_or_null("Visual") as MeshInstance3D
    if visual==null or not visual.mesh is ArrayMesh or visual.mesh.get_surface_count()!=3:
        return false
    var defaults:=MotelRingMaterials.default()
    var shrub:=-1
    var other:=[]
    for i in visual.mesh.get_surface_count():
        var material:=visual.mesh.surface_get_material(i)
        if material==defaults.fabric_dark: shrub=i
        else: other.append(material)
    if shrub<0 or other.size()!=2 or defaults.grey_panel not in other or defaults.wood_dark not in other:
        return false
    # The existing wooden rim and grey vessel remain exact; never alter
    # the shared catalog mesh or the independently authored body shapes.
    # Within one art-build pass only, share the identical immutable trimmed
    # vessel resource by its original mesh handle. No cross-scene cache,
    # and never share between different source resources or mutate a source.
    var source := visual.mesh as ArrayMesh
    var reuse := trimmed_meshes is Dictionary and OS.get_environment("CQB_MOTEL_SHARED_PLANTER_MESH")!="0"
    var existing: ArrayMesh
    if reuse:
        existing=trimmed_meshes.get(source) as ArrayMesh
    if existing==null:
        existing=source.duplicate() as ArrayMesh
        existing.surface_remove(shrub)
        if reuse:
            trimmed_meshes[source]=existing
    visual.mesh=existing
    if _soil_mesh==null:
        _soil_mesh=BoxMesh.new()
        _soil_mesh.size=SoilSize
        _soil_material=StandardMaterial3D.new()
        _soil_material.albedo_color=Color("473b2d")
        _soil_material.roughness=1.0
    var soil:=MeshInstance3D.new()
    soil.name="InsetSoil"
    soil.mesh=_soil_mesh
    soil.material_override=_soil_material
    soil.position=Vector3(0,SoilTop-SoilSize.y*.5,0)
    root.add_child(soil)
    for cluster in 2:
        # Both new plants grow from the existing top and do not extend
        # beyond the original source shrub heights or vessel silhouette.
        var size:=Vector3(.84,1.87,.9) if cluster==0 else Vector3(.66,1.74,.75)
        var plant:=Rosette.create(size,SoilTop,Color("364d38"),Color("536a45"),str([id,cluster]).hash(),true)
        plant.name="CourtyardRosette_%d" % cluster
        plant.position.x=-.4 if cluster==0 else .5
        root.add_child(plant)
    return true
