extends RefCounted
## Opt-in facial expression for this neutral art head only. The original
## imported mesh, its existing blink and other instances are never modified.
const HEAD_SHA := "aca452745030e38fdcc421407735661eb7b295e30dfe26999ff55cd4b3a9f561"
const SHAPE := &"PortraitSmile"
const RISE := .32
const HOLD := .48
const FALL := .42
var head:MeshInstance3D
var original:ArrayMesh
var expressive:ArrayMesh
var time:=-1.0
var last_build_usec:=0

static func displacement(p:Vector3)->Vector3:
    # Mesh space, metres, for the shipped neutral head. Move both skin and lip
    # surfaces with exactly the same continuous field, including their seam.
    var x:=absf(p.x)
    if x<=.003 or x>=.076 or p.y<=1.565 or p.y>=1.660 or p.z>=-.090:return Vector3.ZERO
    var front:=1.0-smoothstep(-.140,-.090,p.z)
    var outskirts:=smoothstep(1.565,1.580,p.y)*(1.0-smoothstep(1.648,1.660,p.y))
    var corner:=smoothstep(.003,.030,x)*(1.0-smoothstep(.033,.074,x))
    var cheek:=smoothstep(.017,.043,x)*(1.0-smoothstep(.043,.076,x))
    var a:float=corner*exp(-pow((p.y-1.606)/.026,2))*front*outskirts
    var b:float=cheek*exp(-pow((p.y-1.630)/.014,2))*front*outskirts
    return .87*Vector3(signf(p.x)*(.0059*a+.0012*b),.0078*a+.0024*b,.0020*a-.0009*b)

static func _jacobian(p:Vector3)->Basis:
    var step:=.00010
    var gx:=(displacement(p+Vector3.RIGHT*step)-displacement(p-Vector3.RIGHT*step))/(2*step)
    var gy:=(displacement(p+Vector3.UP*step)-displacement(p-Vector3.UP*step))/(2*step)
    var gz:=(displacement(p+Vector3.BACK*step)-displacement(p-Vector3.BACK*step))/(2*step)
    return Basis(Vector3.RIGHT+gx,Vector3.UP+gy,Vector3.BACK+gz)

static func _shape(base:Array)->Array:
    var verts:PackedVector3Array=base[Mesh.ARRAY_VERTEX].duplicate()
    var normals:PackedVector3Array=base[Mesh.ARRAY_NORMAL].duplicate()
    var tangents:PackedFloat32Array=base[Mesh.ARRAY_TANGENT].duplicate()
    for i in verts.size():
        var offset:=displacement(verts[i])
        if offset.is_zero_approx():continue
        var jac:=_jacobian(verts[i])
        verts[i]+=offset
        # Normals follow inverse transpose; tangents follow the deformation
        # and are projected orthogonal to the new normal, retaining handedness.
        var n:Vector3=(jac.inverse().transposed()*normals[i]).normalized()
        var j:=4*i
        var t:=jac*Vector3(tangents[j],tangents[j+1],tangents[j+2])
        t=(t-n*n.dot(t)).normalized()
        normals[i]=n
        tangents[j]=t.x;tangents[j+1]=t.y;tangents[j+2]=t.z
    var target:=[];target.resize(Mesh.ARRAY_MAX)
    target[Mesh.ARRAY_VERTEX]=verts;target[Mesh.ARRAY_NORMAL]=normals;target[Mesh.ARRAY_TANGENT]=tangents
    return target

func attach(candidate:MeshInstance3D, imported_sha:String)->bool:
    if imported_sha!=HEAD_SHA:return false
    if candidate==null or not candidate.mesh is ArrayMesh:return false
    var source:=candidate.mesh as ArrayMesh
    if source.get_surface_count()!=2 or source.blend_shape_mode!=Mesh.BLEND_SHAPE_MODE_NORMALIZED:return false
    if source.get_blend_shape_count()!=1 or source.get_blend_shape_name(0)!=&"NeutralBlink":return false
    if source.surface_get_name(0)!="Skin_PBR" or source.surface_get_name(1)!="Lip":return false
    if source.surface_get_array_len(0)!=4067 or source.surface_get_array_len(1)!=536:return false
    head=candidate;original=source
    return true

func _build()->void:
    var started:=Time.get_ticks_usec()
    var copy:=ArrayMesh.new()
    copy.resource_name="Neutral portrait / friendly expression"
    copy.blend_shape_mode=original.blend_shape_mode
    copy.add_blend_shape(&"NeutralBlink");copy.add_blend_shape(SHAPE)
    for i in original.get_surface_count():
        var base:=original.surface_get_arrays(i)
        var targets:=original.surface_get_blend_shape_arrays(i)
        targets.append(_shape(base))
        copy.add_surface_from_arrays(original.surface_get_primitive_type(i),base,targets)
        copy.surface_set_material(i,original.surface_get_material(i))
        copy.surface_set_name(i,original.surface_get_name(i))
    expressive=copy
    last_build_usec=Time.get_ticks_usec()-started

func _swap(mesh:ArrayMesh)->void:
    var blinking:=head.get_blend_shape_value(head.find_blend_shape_by_name(&"NeutralBlink"))
    var overrides:Array[Material]=[]
    for i in head.get_surface_override_material_count():overrides.append(head.get_surface_override_material(i))
    head.mesh=mesh
    for i in overrides.size():head.set_surface_override_material(i,overrides[i])
    head.set_blend_shape_value(head.find_blend_shape_by_name(&"NeutralBlink"),blinking)

func start()->void:
    if head==null or time>=0 or head.mesh!=original:return
    if expressive==null:_build()
    _swap(expressive)
    time=0.0

func cancel()->void:
    if time<0:return
    time=-1.0
    if head.mesh==expressive:_swap(original)

func advance(delta:float)->void:
    if time<0:return
    time+=delta
    if time>=RISE+HOLD+FALL:
        cancel();return
    var value:=smoothstep(0,RISE,time)
    if time>RISE+HOLD:value=1.0-smoothstep(RISE+HOLD,RISE+HOLD+FALL,time)
    head.set_blend_shape_value(head.find_blend_shape_by_name(SHAPE),value)
