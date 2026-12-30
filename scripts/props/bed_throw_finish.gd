extends RefCounted
## A narrow woven throw laid directly over the real faceted coverlet.
## Clipping the source triangles avoids piercing rounded corners; each raised
## hem/crease uses the same silhouette rather than a second floating plane.
const X := [-.90,-.68,-.63,-.55,-.16,-.10,-.02,.41,.48,.56,.90]
const Y := [.0025,.003,.009,.003,.0028,.008,.003,.003,.010,.003,.0025]
const Z0 := .070
const Z1 := .558

static func _clip(poly:PackedVector3Array,axis:int,limit:float,sign_:float)->PackedVector3Array:
    var out:=PackedVector3Array()
    if poly.is_empty():return out
    var a:=poly[-1]
    var da:=(a[axis]-limit)*sign_
    for b:Vector3 in poly:
        var db:=(b[axis]-limit)*sign_
        if (da<0)!=(db<0):out.append(a.lerp(b,da/(da-db)))
        if db>=0:out.append(b)
        a=b;da=db
    return out

static func mesh(quilt:Mesh)->ArrayMesh:
    var a:=quilt.surface_get_arrays(0)
    var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    if idx.is_empty():
        for i in verts.size():idx.append(i)
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for j in range(0,idx.size(),3):
        var tri:=PackedVector3Array([verts[idx[j]],verts[idx[j+1]],verts[idx[j+2]]])
        var up:=(tri[2]-tri[0]).cross(tri[1]-tri[0])
        if absf(up.y)<1e-10:continue
        # rounded_box includes a closed underside and polar seam. Retain
        # only the upper surface, in clockwise order as seen from above.
        tri=_clip(tri,1,.008,1)
        tri=_clip(tri,2,Z0,1)
        tri=_clip(tri,2,Z1,-1)
        if tri.size()<3:continue
        if up.y<0:tri.reverse()
        for k in X.size()-1:
            var poly:=_clip(_clip(tri,0,X[k],1),0,X[k+1],-1)
            if poly.size()<3:continue
            for m in poly.size():
                var t:=inverse_lerp(float(X[k]),float(X[k+1]),poly[m].x)
                poly[m].y+=lerpf(float(Y[k]),float(Y[k+1]),t)
            for m in range(1,poly.size()-1):
                var norm:=(poly[m+1]-poly[0]).cross(poly[m]-poly[0])
                if norm.length_squared()<1e-14:continue
                norm=norm.normalized()
                for v:Vector3 in [poly[0],poly[m],poly[m+1]]:
                    st.set_normal(norm);st.set_uv(Vector2(v.x+.90,v.z-Z0))
                    st.add_vertex(v)
    return st.commit()
