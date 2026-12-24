extends RefCounted
## One unbroken luggage-cart rail: eight-sided, capped, no duplicate seam.
static func mesh()->ArrayMesh:
    # Quarter-circle elbows join two straight posts to the open crown.
    const R:=0.155
    const POST:=0.280
    const SHOULDER:=1.145
    const SIDES:=8
    var path:=PackedVector2Array([Vector2(-POST,0.21),Vector2(-POST,SHOULDER)])
    var tangents:=PackedVector2Array([Vector2(0,1),Vector2(0,1)])
    for i in range(1,4):
        var a:=PI-i*PI/6.0
        path.append(Vector2(-POST+R,SHOULDER)+Vector2(cos(a),sin(a))*R)
        tangents.append(Vector2(sin(a),-cos(a)))
    for i in range(4):
        var a:=PI*.5-i*PI/6.0
        path.append(Vector2(POST-R,SHOULDER)+Vector2(cos(a),sin(a))*R)
        tangents.append(Vector2(sin(a),-cos(a)))
    path.append(Vector2(POST,0.21));tangents.append(Vector2(0,-1))
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var dist:=0.0
    for i in range(path.size()-1):
        var next:=dist+path[i].distance_to(path[i+1])
        for k in SIDES:
            for corner:Vector2i in [Vector2i(i,k),Vector2i(i+1,k+1),Vector2i(i+1,k),Vector2i(i,k),Vector2i(i,k+1),Vector2i(i+1,k+1)]:
                var j:=corner.x;var t:=tangents[j]
                var a:=float(corner.y%SIDES)/SIDES*TAU
                var n:=Vector3(t.y*cos(a),-t.x*cos(a),sin(a))
                st.set_normal(n);st.set_uv(Vector2(float(corner.y)/SIDES,(dist if i==j else next)))
                st.add_vertex(Vector3(path[j].x,path[j].y,0)+n*.017)
        dist=next
    # Cap only the two endpoints buried in the deck.
    for j in [0,path.size()-1]:
        var t:=tangents[j]
        var center:=Vector3(path[j].x,path[j].y,0)
        var normal:=Vector3(t.x,t.y,0)*(-1.0 if j==0 else 1.0)
        for k in SIDES:
            var angles:=[k+1,k] if j==0 else [k,k+1]
            st.set_normal(normal);st.set_uv(Vector2(.5,.5));st.add_vertex(center)
            for idx:int in angles:
                var a:=float(idx%SIDES)/SIDES*TAU
                st.set_normal(normal);st.set_uv(.5*Vector2(cos(a),sin(a))+Vector2(.5,.5))
                st.add_vertex(center+Vector3(t.y*cos(a),-t.x*cos(a),sin(a))*.017)
    st.generate_tangents();st.index()
    return st.commit()
