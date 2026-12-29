extends RefCounted
## Static, open cloth surface. X is across the arm, Y relative to its top.
## The longer tail hangs outside; the short end lies on the seat.
const PROFILE := [
    Vector2(-.26,-.147), Vector2(-.18,-.146), Vector2(-.135,-.14),
    Vector2(-.111,-.112), Vector2(-.106,-.047), Vector2(-.10,-.022),
    Vector2(-.083,-.001), Vector2(-.048,.003), Vector2(0,.004),
    Vector2(.048,.003), Vector2(.082,-.001), Vector2(.098,-.018),
    Vector2(.104,-.047), Vector2(.101,-.103), Vector2(.10,-.185),
    Vector2(.098,-.265), Vector2(.098,-.32)
]
const LANES := 14
static var _standard: ArrayMesh

static func _point(i:int, j:int, length:float)->Vector3:
    var p:Vector2=PROFILE[i]
    var v:=float(j)/LANES
    var hang:=clampf((-p.y-.05)/.27,0.,1.) if p.x>0. else 0.
    var crease:=.5+.5*cos(TAU*(2.6*v+.16))
    var inner:=clampf((-p.x-.13)/.13,0.,1.)
    return Vector3(p.x+hang*(.006+.014*crease),p.y+.006*inner*crease+hang*.014*(1.-crease),
        (v-.5)*length+.022*hang+.01*inner)

static func mesh(depth:float)->ArrayMesh:
    var length:=minf(.49,depth*.52)
    if length == .49 and _standard != null:
        return _standard
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var along:=PackedFloat32Array([0.0])
    for i in range(1,PROFILE.size()):
        along.append(along[-1]+PROFILE[i-1].distance_to(PROFILE[i]))
    for i in range(PROFILE.size()-1):
        for j in LANES:
            for ij:Vector2i in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,j+1),
                    Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i,j+1)]:
                st.set_smooth_group(0)
                st.set_uv(Vector2(along[ij.x], length*float(ij.y)/LANES)/.34)
                st.add_vertex(_point(ij.x,ij.y,length))
    st.index()
    st.generate_normals()
    st.generate_tangents()
    var result:=st.commit()
    if length == .49:
        _standard = result
    return result
