extends Node
## Presentation-only deformation of the imported pleated curtain; rail, rings and collision untouched.
## Two absolute shape targets are cached for every shared imported fabric mesh. At runtime
## only two weights per instance change, not 1425 vertex and normal arrays every frame.
const CLOTH_NAME := "curtain__VL_Curtain"
const EXCURSION := .034
const PERIOD := 8.5
# One full-strength ambient breeze nearby; at normal viewing distance fade
# the tiny hem movement to zero before restoring the imported mesh and LODs.
const FADE_START := 10.0
const RESTORE_SOURCE := 16.0
static var _source: Mesh
static var _animated_mesh: ArrayMesh
var fabric: MeshInstance3D
var _stock: Mesh
var _paint: Material
var _dynamic := false
var _unsupported := false
var menu_preview := false
var _clock := 0.0
var _phase := 0.0

static func attach(panel: Node3D, backdrop: bool) -> void:
    var cloth := panel.get_node_or_null(CLOTH_NAME) as MeshInstance3D
    if cloth == null or cloth.mesh == null or panel.has_node("CurtainBreeze"): return
    if cloth.mesh.get_surface_count()!=1 or cloth.get_blend_shape_count()!=0: return
    var controller:=new()
    controller.name="CurtainBreeze"
    controller.fabric=cloth
    controller._stock=cloth.mesh
    controller._paint=cloth.get_surface_override_material(0)
    controller.menu_preview=backdrop
    controller._phase=float(posmod(String(panel.name).hash(),360))*PI/180.0
    panel.add_child(controller)

func _ready()->void:
    if menu_preview:
        # The entire backdrop is assembled before entry to the tree. Apply
        # this here, after Godot enables scripted _process during entry.
        GameState.menu_motion_changed.connect(set_process)
        var enabled:=GameState.menu_motion_enabled()
        set_process(enabled)
        # A static-at-opening backdrop keeps its stock mesh. A preference
        # changed later freezes the current pose instead of resetting it.
        if not enabled:return
    _set_dynamic(_distance_fade()>0.0)

func _distance_fade()->float:
    var camera:=get_viewport().get_camera_3d()
    # Offline direct art previews/exports without a camera sample the complete
    # authored animation, as they did before. Live scenes use distance only.
    if camera==null:return 1.0
    var point:=fabric.to_global(_stock.get_aabb().get_center())
    return 1.0-smoothstep(FADE_START,RESTORE_SOURCE,camera.global_position.distance_to(point))

func _set_dynamic(enabled:bool)->void:
    if _dynamic==enabled or _unsupported:return
    if enabled:
        if _animated_mesh==null or _source!=_stock:
            _source=_stock
            _animated_mesh=_build_shape_mesh(_source)
        if _animated_mesh==null:
            _unsupported=true
            set_process(false)
            return
        fabric.mesh=_animated_mesh
    else:
        # The original ArrayMesh retains its imported position-only shadow
        # mesh and all four native LOD levels; never use a stale posed shadow.
        fabric.mesh=_stock
    if _paint!=null:fabric.set_surface_override_material(0,_paint)
    _dynamic=enabled

func _process(delta:float)->void:
    if menu_preview and not GameState.menu_motion_enabled():return
    if _unsupported or not is_instance_valid(fabric) or not is_finite(delta) or delta<=0:return
    _clock+=delta
    var fade:=_distance_fade()
    _set_dynamic(fade>0.0)
    if not _dynamic:return
    var mix:=fade*smoothstep(0.0,.8,_clock)*sin(_clock*TAU/PERIOD+_phase)
    fabric.set_blend_shape_value(0,maxf(mix,0.0))
    fabric.set_blend_shape_value(1,maxf(-mix,0.0))

static func _build_shape_mesh(source:Mesh)->ArrayMesh:
    var arrays:=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
    var bounds:=source.get_aabb()
    if vertices.is_empty() or normals.size()!=vertices.size() or tangents.size()!=vertices.size()*4 or bounds.size.y<=0.0:return null
    var targets:Array[Array]=[]
    for sign_value:float in [1.0,-1.0]:
        var vs:=PackedVector3Array()
        var ns:=PackedVector3Array()
        var ts:=PackedFloat32Array()
        vs.resize(vertices.size());ns.resize(vertices.size());ts.resize(tangents.size())
        for i in vertices.size():
            var p:=vertices[i]
            var t:=clampf((bounds.end.y-p.y)/bounds.size.y,0.0,1.0)
            # Fixed top (including the derivative) and increasingly soft deflection down the cloth.
            var envelope:=t*t*(3.0-2.0*t)
            var envelope_dy:=-6.0*t*(1.0-t)/bounds.size.y
            var wave_phase:=(p.x-bounds.position.x)*TAU/bounds.size.x+t*PI
            var wave:=.72+.28*sin(wave_phase)
            var wave_dx:=.28*cos(wave_phase)*TAU/bounds.size.x
            var wave_dy:=-.28*cos(wave_phase)*PI/bounds.size.y
            var shift:=sign_value*EXCURSION
            var dz:=shift*envelope*wave
            var dx:=shift*.18*envelope
            var dzdx:=shift*envelope*wave_dx
            var dzdy:=shift*(envelope_dy*wave+envelope*wave_dy)
            var dxdy:=shift*.18*envelope_dy
            vs[i]=p+Vector3(dx,0,dz)
            # Transform the vertex's authored tangent plane with the local deformation Jacobian.
            var n:=normals[i]
            var nx:=n.x-dzdx*n.z
            ns[i]=Vector3(nx,n.y-dxdy*nx-dzdy*n.z,n.z).normalized()
            var t0:=Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
            var t1:=Vector3(t0.x+dxdy*t0.y,t0.y,t0.z+dzdx*t0.x+dzdy*t0.y).normalized()
            ts[4*i]=t1.x;ts[4*i+1]=t1.y;ts[4*i+2]=t1.z;ts[4*i+3]=tangents[4*i+3]
        var target:Array=[]
        target.resize(Mesh.ARRAY_MAX)
        target[Mesh.ARRAY_VERTEX]=vs
        target[Mesh.ARRAY_NORMAL]=ns
        target[Mesh.ARRAY_TANGENT]=ts
        targets.append(target)
    var baked:=ArrayMesh.new()
    baked.resource_name="LivingCurtainBreeze"
    baked.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
    baked.add_blend_shape(&"BreezeOut")
    baked.add_blend_shape(&"BreezeIn")
    baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,targets)
    baked.surface_set_material(0,source.surface_get_material(0))
    # GPU culling includes both directions without modifying any physical bounds.
    baked.custom_aabb=bounds.grow(EXCURSION*1.15)
    return baked
