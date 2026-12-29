extends RefCounted
## A cosmetic surface-mounted diffuser. The caller owns all illumination;
## this class never creates, moves or edits a light or collision node.
const SIZE := Vector3(.45,.045,.18)
const CONTACT := .001
const EDGE_MARGIN := .02
const MAX_GAP := .9

var _mesh: BoxMesh
var _material: StandardMaterial3D

# Only a complete, nearby authored underside is valid. No raycast, runtime
# physics, or guessed ceiling height. If a slab doesn't cover all of the
# fixture's footprint (e.g. an open stairwell), don't float the diffuser.
static func underside(slabs: Array, center: Vector3) -> Variant:
    var best := INF
    var half := SIZE * .5 + Vector3(EDGE_MARGIN,0,EDGE_MARGIN)
    for slab in slabs:
        var mn: Array = slab.get("min",[])
        var mx: Array = slab.get("max",[])
        if mn.size()!=3 or mx.size()!=3:
            continue
        var y := float(mn[1])
        if y<=center.y or y-center.y>MAX_GAP:
            continue
        if center.x-half.x<mn[0] or center.x+half.x>mx[0] or center.z-half.z<mn[2] or center.z+half.z>mx[2]:
            continue
        best=minf(best,y)
    return null if is_inf(best) else best

static func diffuser_mesh() -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size=SIZE
    return mesh

static func diffuser_material() -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color=Color("fff3d7")
    material.roughness=.85
    material.emission_enabled=true
    material.emission=Color("ffe0aa")
    return material

func make(slabs: Array, center: Vector3) -> MeshInstance3D:
    var legacy := OS.get_environment("CQB_MOTEL_MOUNTED_FIXTURES")=="0"
    var position := center
    if not legacy:
        var support: Variant = underside(slabs,center)
        if support==null:
            return null
        position.y=float(support)-SIZE.y*.5+CONTACT
        if _mesh==null:
            _mesh=diffuser_mesh()
            _material=diffuser_material()
    var node := MeshInstance3D.new()
    node.mesh=diffuser_mesh() if legacy else _mesh
    node.material_override=diffuser_material() if legacy else _material
    node.position=position
    return node
