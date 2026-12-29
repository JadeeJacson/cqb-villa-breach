extends RefCounted
## A small open, painted museum pot. Keep the original outer profile dimensions
## and handle attachments while giving the clay lip, inner walls and base.
const G:=preload("res://scripts/props/props_geo.gd")
const FINISH:=preload("res://assets/environment/museum_amphora/reed_slip.tres")
const SECTORS:=28
# radius at source scale, y as a fraction of the requested height. Exterior
# joins the interior across a visibly thick lip, not an opaque mouth disc.
const CROSS_SECTION:=[
    Vector2(0,0),Vector2(.055,0),Vector2(.062,.02),Vector2(.115,.16),
    Vector2(.150,.34),Vector2(.135,.52),Vector2(.080,.68),Vector2(.070,.86),
    Vector2(.095,.95),Vector2(.088,1),Vector2(.075,1),Vector2(.059,.86),
    Vector2(.068,.68),Vector2(.124,.52),Vector2(.137,.34),Vector2(.103,.16),
    Vector2(.043,.055),Vector2(0,.055),
]
static func make_body(height:float,scale_:float)->MeshInstance3D:
    var profile:=PackedVector2Array()
    var chart:=PackedFloat32Array()
    for i in CROSS_SECTION.size():
        var p:Vector2=CROSS_SECTION[i]
        profile.append(Vector2(p.x*scale_,p.y*height))
        if i==0:chart.append(.002)
        elif i<=9:chart.append(.035+.735*p.y)
        elif i==10:chart.append(.800)
        elif i==17:chart.append(.998)
        else:chart.append(.815+.165*(1-p.y)/.945)
    var body:=G.lathe(profile,SECTORS,FINISH,Vector3.ZERO,1.0,true,true,chart)
    body.name="PaintedEarthenware"
    return body


## Drawn clay ears use a fixed plane instead of changing the cross-section
## frame whenever the centerline crosses a threshold near vertical.
const EAR_RINGS := 8
const EAR_SIDES := 8

static func make_handle(height:float, scale_:float, side:float)->MeshInstance3D:
    var p0:=Vector3(.077*scale_*side,.928*height,0)
    var p1:=Vector3(.216*scale_*side,.962*height,0)
    var p2:=Vector3(.220*scale_*side,.527*height,0)
    var p3:=Vector3(.135*scale_*side,.460*height,0)
    var centers:=PackedVector3Array()
    var tangents:=PackedVector3Array()
    var positions:=PackedVector3Array()
    var normals:=PackedVector3Array()
    for i in EAR_RINGS:
        var t:=float(i)/(EAR_RINGS-1)
        var center:=p0.bezier_interpolate(p1,p2,p3,t)
        var tangent:=p0.bezier_derivative(p1,p2,p3,t).normalized()
        var width_axis:=Vector3.BACK.cross(tangent).normalized()
        # Broaden each attachment into a thumb-pressed clay pad. Keep the
        # free middle section rounded and slightly thicker toward its face.
        var foot:=pow(absf(2*t-1),3)
        var radius:=scale_*(.012+.004*foot)
        var depth:=scale_*(.013+.007*foot)
        centers.append(center);tangents.append(tangent)
        for j in EAR_SIDES:
            var a:=TAU*float(j)/EAR_SIDES
            var cs:=cos(a);var sn:=sin(a)
            positions.append(center+radius*cs*width_axis+depth*sn*Vector3.BACK)
            normals.append((cs/radius*width_axis+sn/depth*Vector3.BACK).normalized())

    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in EAR_RINGS-1:
        var v0:=.828+.130*float(i)/(EAR_RINGS-1)
        var v1:=.828+.130*float(i+1)/(EAR_RINGS-1)
        for j in EAR_SIDES:
            var a:=i*EAR_SIDES+j;var b:=i*EAR_SIDES+(j+1)%EAR_SIDES
            var c:=a+EAR_SIDES;var d:=b+EAR_SIDES
            var u0:=float(j)/EAR_SIDES;var u1:=float(j+1)/EAR_SIDES
            G._tri(st,positions[a],positions[c],positions[d],Vector2(u0,v0),Vector2(u0,v1),Vector2(u1,v1),normals[a],normals[c],normals[d])
            G._tri(st,positions[a],positions[d],positions[b],Vector2(u0,v0),Vector2(u1,v1),Vector2(u1,v0),normals[a],normals[d],normals[b])
    for i in [0,EAR_RINGS-1]:
        var normal:Vector3=-tangents[i] if i==0 else tangents[i]
        var middle:=Vector2(.5,.90)
        for j in EAR_SIDES:
            var k:=(j+1)%EAR_SIDES
            var a:int=i*EAR_SIDES+j;var b:int=i*EAR_SIDES+k
            var ua:=middle+Vector2(cos(TAU*float(j)/EAR_SIDES)*.035,sin(TAU*float(j)/EAR_SIDES)*.035)
            var ub:=middle+Vector2(cos(TAU*float(k)/EAR_SIDES)*.035,sin(TAU*float(k)/EAR_SIDES)*.035)
            if i==0:G._tri(st,centers[i],positions[a],positions[b],middle,ua,ub,normal,normal,normal)
            else:G._tri(st,centers[i],positions[b],positions[a],middle,ub,ua,normal,normal,normal)
    var ear:=G.node(st.commit(),FINISH)
    ear.name="DrawnEarLeft" if side<0 else "DrawnEarRight"
    return ear
