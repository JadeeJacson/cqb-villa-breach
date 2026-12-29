"""Godot/glTF (+Y up, -Z spine) clothbinding atlas, top-left UV origin."""
SERIES = ("VL_Paper", "VL_BookGreen", "VL_BookOchre", "VL_BookBlue")
BOOKS = {"bookcase": 33, "sideboard": 5, "media_console": 4}
# Every rectangular chart has its own bleed. Covers can reuse the design;
# fore-edge & top/tail are narrow pale paper striped across the thickness.
CHARTS = {"spine": (12, 12, 72, 370), "cover": (88, 12, 310, 370),
          "ends": (326, 12, 392, 370), "fore": (408, 12, 478, 370)}

def atlas(series, normal, pos):
    x,y,z=(min(1.0,max(0.0,v)) for v in pos)
    axis=max(range(3),key=lambda k:abs(normal[k]))
    if axis==0:
        # From the outside, screen-right is -Z on +X (and +Z on -X).
        face="cover"; u,v=(1-z if normal[axis]>0 else z),1-y
    elif axis==1:
        face="ends"; u,v=x,(z if normal[axis]>0 else 1-z)
    elif normal[axis]<0:
        face="spine"; u,v=1-x,1-y
    else:
        face="fore"; u,v=x,1-y
    l,t,r,b=CHARTS[face]
    return ((512*(series%2)+l+.5+u*(r-l-1))/1024,
            (512*(series//2)+t+.5+v*(b-t-1))/1024)

def blender_uv(obj,series):
    """Assign the same atlas to newly authored beveled boxes, after bevels."""
    mesh=obj.data; uv=mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    def gltf(v):return (v.x,v.z,-v.y)
    pts=[gltf(v.co) for v in mesh.vertices]
    lo=[min(v[k] for v in pts) for k in range(3)]
    dim=[max(v[k] for v in pts)-lo[k] for k in range(3)]
    for p in mesh.polygons:
        for j in p.loop_indices:
            v=pts[mesh.loops[j].vertex_index]
            u,t=atlas(series,gltf(p.normal),[(v[k]-lo[k])/dim[k] for k in range(3)])
            uv.data[j].uv=(u,1-t)
