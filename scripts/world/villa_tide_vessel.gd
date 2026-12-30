extends RefCounted
## A hand-built display vessel for one gallery console. Only the old decorative
## ceramic surface is replaced. The other two copies of the console stay put.
const MATERIAL := "res://assets/environment/villa_tide_vessel/tide_glaze.tres"
const SEGMENTS := 64
# Cross-section from the bottom centre to the top centre. Values are radius,
# height and rim-wave weight in metres. The soft rolled lip connects both
# sides of one opaque shell; the body is not a two-sided surface.
const PROFILE := [
    Vector3(0,-.003,0), Vector3(.052,-.003,0), Vector3(.071,-.003,0),
    Vector3(.083,.001,0), Vector3(.097,.010,0), Vector3(.122,.025,.10),
    Vector3(.144,.044,.48), Vector3(.154,.066,.90),
    Vector3(.155,.072,1), Vector3(.151,.076,1), Vector3(.146,.073,1),
    Vector3(.142,.062,.89), Vector3(.132,.044,.48),
    Vector3(.106,.025,.13), Vector3(.076,.017,0),
    Vector3(.036,.015,0), Vector3(0,.015,0),
]

static func _point(ring:int, t:float) -> Vector3:
    var p:Vector3=PROFILE[ring]
    var rim := 1.0 + smoothstep(.075,.155,p.x)*(.046*cos(3*t+.35)+.023*sin(5*t))
    var wave := .013*sin(3*t+.70)+.005*cos(5*t-.5)
    return Vector3(p.x*rim*cos(t),p.y+p.z*wave,p.x*.89*rim*sin(t))

static func _normal(ring:int,t:float) -> Vector3:
    if ring==0:return Vector3.DOWN
    if ring==PROFILE.size()-1:return Vector3.UP
    var along := _point(ring+1,t)-_point(ring-1,t)
    var around := _point(ring,t+.0008)-_point(ring,t-.0008)
    return along.cross(around).normalized()

static func _mesh() -> ArrayMesh:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var last:=PROFILE.size()-1
    for ring in PROFILE.size():
        for j in SEGMENTS+1:
            var u:=float(j)/SEGMENTS
            # The two UV seam copies have exactly matching position and normal.
            var angle:=TAU*float(j%SEGMENTS)/SEGMENTS
            st.set_uv(Vector2(u,float(ring)/last))
            st.set_normal(_normal(ring,angle))
            st.add_vertex(_point(ring,angle))
    for ring in last:
        for j in SEGMENTS:
            var a:=ring*(SEGMENTS+1)+j
            var b:=a+1
            var c:=a+SEGMENTS+1
            var d:=c+1
            # Godot front faces are clockwise. Skip the degenerate half-quad
            # at each central pole, preserving the closed triangle fan.
            if ring!=0:
                for idx in [a,b,c]:st.add_index(idx)
            if ring!=last-1:
                for idx in [b,d,c]:st.add_index(idx)
    var mesh:=st.commit()
    mesh.resource_name="VL_TideVessel"
    return mesh

static func bind(item:Node3D,id:String,cache:Dictionary)->bool:
    if id!="gallery.console":return true
    var old:=item.find_child("sideboard__VL_Ceramic",true,false) as MeshInstance3D
    if old==null or old.mesh==null or old.mesh.get_surface_count()!=1:return false
    var key:="VL_TideVessel"
    if not cache.has(key):
        var material:=load(MATERIAL) as StandardMaterial3D
        if material==null or material.albedo_texture==null or material.roughness_texture==null:return false
        cache[key]={"mesh":_mesh(),"surface":material}
    old.mesh=cache[key].mesh
    old.set_surface_override_material(0,cache[key].surface)
    return true
