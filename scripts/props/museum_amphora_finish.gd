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
