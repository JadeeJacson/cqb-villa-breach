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

static func _ramp_derivative(lo:float, hi:float, x:float) -> float:
    if x<=lo or x>=hi:return 0.0
    var t:=(x-lo)/(hi-lo)
    return 6.0*t*(1.0-t)/(hi-lo)


static func _weighted(s:float, a:float, b:float)->Vector3:
    return .87*Vector3(s*(.0059*a+.0012*b),.0078*a+.0024*b,.0020*a-.0009*b)


## One evaluation of the two separable cheek/lip fields. Origin carries
## the original position delta; basis carries the local deformation gradient
## used for normals and tangents. At rest both are exactly identity/zero.
static func _field(p:Vector3, gradient:bool)->Transform3D:
    var x:=absf(p.x)
    if x<=.003 or x>=.076 or p.y<=1.565 or p.y>=1.660 or p.z>=-.090:
        return Transform3D.IDENTITY
    var s:=signf(p.x)
    var front:=1.0-smoothstep(-.140,-.090,p.z)
    var y0:=smoothstep(1.565,1.580,p.y)
    var y1:=1.0-smoothstep(1.648,1.660,p.y)
    var outskirts:=y0*y1
    var x0:=smoothstep(.003,.030,x)
    var x1:=1.0-smoothstep(.033,.074,x)
    var x2:=smoothstep(.017,.043,x)
    var x3:=1.0-smoothstep(.043,.076,x)
    var corner:=x0*x1
    var cheek:=x2*x3
    var g:=exp(-pow((p.y-1.606)/.026,2))
    var h:=exp(-pow((p.y-1.630)/.014,2))
    var a:=corner*g*front*outskirts
    var b:=cheek*h*front*outskirts
    var delta:=_weighted(s,a,b)
    if not gradient or delta.is_zero_approx():
        return Transform3D(Basis.IDENTITY,delta)

    # Reuse those exact shape weights rather than resampling the complete
    # field six more times per affected vertex for centered differences.
    var dcorner:=(_ramp_derivative(.003,.030,x)*x1-x0*_ramp_derivative(.033,.074,x))*s
    var dcheek:=(_ramp_derivative(.017,.043,x)*x3-x2*_ramp_derivative(.043,.076,x))*s
    var dskirts:=_ramp_derivative(1.565,1.580,p.y)*y1-y0*_ramp_derivative(1.648,1.660,p.y)
    var dfront:=-_ramp_derivative(-.140,-.090,p.z)
    var gx:=_weighted(s,dcorner*g*front*outskirts,dcheek*h*front*outskirts)
    var gy:=_weighted(s,corner*g*front*(dskirts-2.0*(p.y-1.606)/(.026*.026)*outskirts),
        cheek*h*front*(dskirts-2.0*(p.y-1.630)/(.014*.014)*outskirts))
    var gz:=_weighted(s,corner*g*dfront*outskirts,cheek*h*dfront*outskirts)
    return Transform3D(Basis(Vector3.RIGHT+gx,Vector3.UP+gy,Vector3.BACK+gz),delta)


static func displacement(p:Vector3)->Vector3:
    return _field(p,false).origin


static func _shape(base:Array)->Array:
    var verts:PackedVector3Array=base[Mesh.ARRAY_VERTEX].duplicate()
    var normals:PackedVector3Array=base[Mesh.ARRAY_NORMAL].duplicate()
    var tangents:PackedFloat32Array=base[Mesh.ARRAY_TANGENT].duplicate()
    for i in verts.size():
        var field:=_field(verts[i],true)
        var offset:=field.origin
        if offset.is_zero_approx():continue
        var jac:=field.basis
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
