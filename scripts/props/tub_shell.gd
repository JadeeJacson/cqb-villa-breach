extends RefCounted
## Ceramic shell only. A clockwise loop around each rounded rectangle is
## stitched from the outside base, over the lip, and down into the bowl.
const CORNER_STEPS := 3
const RING := 4 * (CORNER_STEPS + 1)

static func _corner(i: int, hx: float, hz: float, r: float) -> Vector2:
    var q := floori(float(i) / (CORNER_STEPS + 1))
    var angle := (q + float(i % (CORNER_STEPS + 1)) / CORNER_STEPS) * PI * 0.5
    var sx := 1 if q == 0 or q == 3 else -1
    var sz := 1 if q < 2 else -1
    return Vector2(sx * (hx-r), sz * (hz-r)) + Vector2(cos(angle),sin(angle))*r

static func _face(st:SurfaceTool, a:Vector3,b:Vector3,c:Vector3,ua:Vector2,ub:Vector2,uc:Vector2)->void:
    var n := (c-a).cross(b-a).normalized()
    st.set_normal(n);st.set_uv(ua);st.add_vertex(a)
    st.set_normal(n);st.set_uv(ub);st.add_vertex(b)
    st.set_normal(n);st.set_uv(uc);st.add_vertex(c)

static func mesh(width:float,depth:float,height:float)->ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Inset from footprint, height, corner radius.
    var profile := [Vector3(.028,0,.08),Vector3(.008,.025,.10),
        Vector3(0,height-.016,.105),Vector3(.01,height,.10),
        Vector3(.071,height,.105),Vector3(.085,height-.017,.11),
        Vector3(.148,.138,.15),Vector3(.174,.105,.16)]
    var rings:Array[PackedVector3Array]=[]
    for section:Vector3 in profile:
        var ring:=PackedVector3Array()
        for i in RING:
            var p:=_corner(i,width*.5-section.x,depth*.5-section.x,section.z)
            ring.append(Vector3(p.x,section.y,p.y))
        rings.append(ring)
    var v0:=0.0
    for j in range(rings.size()-1):
        var u0:=0.0
        var v1:=v0+rings[j][0].distance_to(rings[j+1][0])
        for i in RING:
            var k:=(i+1)%RING
            var a:=rings[j][i];var b:=rings[j][k];var c:=rings[j+1][k];var d:=rings[j+1][i]
            var u1:=u0+a.distance_to(b)
            _face(st,a,b,c,Vector2(u0,v0),Vector2(u1,v0),Vector2(u1,v1))
            _face(st,a,c,d,Vector2(u0,v0),Vector2(u1,v1),Vector2(u0,v1))
            u0=u1
        v0=v1
    for side in [0,1]:
        var ring:PackedVector3Array=rings[0] if side==0 else rings[-1]
        var center:=Vector3(0,ring[0].y,0)
        for i in RING:
            var a:=ring[i];var b:=ring[(i+1)%RING]
            if side==0:
                var tmp:=a;a=b;b=tmp
            _face(st,center,a,b,Vector2.ZERO,Vector2(a.x,a.z),Vector2(b.x,b.z))
    st.generate_tangents();st.index()
    return st.commit()

static func towel(width:float)->ArrayMesh:
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Follow the front rim in section, rather than hanging in the bowl.
    var line:=[Vector2(.244,.208),Vector2(.278,.381),Vector2(.317,.557),
        Vector2(.322,.570),Vector2(.377,.570),Vector2(.397,.555),Vector2(.406,.38),Vector2(.411,.235)]
    var ext:=minf(.21,width*.21)
    var v:=0.0
    for j in range(line.size()-1):
        var next_v:=v+(line[j] as Vector2).distance_to(line[j+1])
        # The old odd columns sit exactly midway along these linear pleat
        # facets. Keep crests/troughs, without splitting every quad twice.
        for i in 6:
            var pts:=PackedVector3Array()
            var uvs:=PackedVector2Array()
            for uv in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,j+1),Vector2i(i,j+1)]:
                var u:=float(uv.x)/6.0
                var section:Vector2=line[uv.y]
                var pleat:=0.0025*(1.0-cos(u*TAU*3))
                var direction:=Vector2(-1,0) if uv.y<3 else (Vector2.UP*-1 if uv.y<5 else Vector2.RIGHT)
                section+=direction*pleat
                pts.append(Vector3((u-.5)*ext*2-width*.18,section.y,section.x))
                uvs.append(Vector2(u*2*ext,v if uv.y==j else next_v))
            _face(st,pts[0],pts[1],pts[2],uvs[0],uvs[1],uvs[2])
            _face(st,pts[0],pts[2],pts[3],uvs[0],uvs[2],uvs[3])
        v=next_v
    st.generate_tangents();st.index()
    return st.commit()

static func fixture_tube(radius:float, height:float)->CylinderMesh:
    var tube:=CylinderMesh.new()
    tube.top_radius=radius;tube.bottom_radius=radius;tube.height=height
    tube.radial_segments=10;tube.rings=0
    # The lower end of both cylinders is recessed into a solid surface.
    tube.cap_bottom=false
    return tube

static func drain_face()->ArrayMesh:
    # Flat chrome insert, with its perimeter seated in the porcelain.
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in 14:
        var a:=Vector2(cos(i*TAU/14),sin(i*TAU/14))
        var b:=Vector2(cos((i+1)*TAU/14),sin((i+1)*TAU/14))
        _face(st,Vector3.ZERO,Vector3(a.x,0,a.y)*.027,Vector3(b.x,0,b.y)*.027,
            Vector2(.5,.5),Vector2(.5,.5)+a*.5,Vector2(.5,.5)+b*.5)
    st.generate_tangents();st.index();return st.commit()
