"""Shared, metre-scale sewn-panel model for the two existing sofa scatter cushions.

Coordinates are local glTF x/y/z. Two 10×10 fabric panels and a narrow, closed
three-row welt. Attribute-chart splits do not interrupt the welded silhouette.
"""
from math import sin, cos, pi, sqrt, exp, hypot, dist
GRID=10
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(v):
    n=sqrt(sum(x*x for x in v))
    if n<1e-14:raise ValueError("collapsed cloth normal")
    return tuple(x/n for x in v)

def contour(u,v,style):
    # A stuffed broad panel is pulled in along its edges while the corners
    # retain a little more diagonal reach. Keep the original 43 cm envelope.
    phase=(.4,1.65)[style]
    x=.215*u*(1-.098*(1-v*v)*u*u-.062*abs(u*v)**7)
    y=.215*v*(1-.090*(1-u*u)*v*v-.060*abs(u*v)**7)
    x+=.0021*(1-u*u)*v*sin(3.2*v+phase)
    y+=.0034*(1-v*v)*sin(2.4*u+phase)
    seam=.0037*sin(3.2*u+phase)*v*v+.0027*sin(3.5*v-.4*phase)*u*u+.0015*u*v
    return x,y,seam

def panel(u,v,side,style):
    x,y,seam=contour(u,v,style);phase=(.4,1.65)[style]
    q=max(0,(1-u*u)*(1-v*v))
    # Asymmetric broad fullness, actual soft corners, slight local fabric pulls
    # on the face. Do not simulate cloth, add normal-map dents or move the sofa.
    w=q**.59
    cut=.15*exp(-((u-.66*(1-2*style))/.26)**2-((v+.64)/.22)**2)
    cut+=.11*exp(-((u+.62*(1-2*style))/.24)**2-((v-.68)/.20)**2)
    pull=.016*exp(-((abs(u)-abs(v)-.03*sin(phase+u*v))/.19)**2-((abs(u)+abs(v)-1.30)/.34)**2)
    depth=max(0.,(.061 if side<0 else .058)*w*(1-cut+.065*u*sin(1.2*v+phase)-.025*v)-pull*w**.3)
    z=seam+side*(.009+depth)
    return (x,y,z)

def make(style):
    if style not in (0,1):raise ValueError("expected two authored covers")
    # Index space identity is independent of UV seams. Accumulate the same
    # smooth normal at the three chart boundaries before mapping to glTF.
    p=[];uv=[];weld=[];faces=[]
    def add(pos,chart,id):
        p.append(pos);uv.append(chart);weld.append(id);return len(p)-1
    vals=[sin((i/GRID-.5)*pi) for i in range(GRID+1)]
    surfaces={}
    def face(a,b,c,d,alternate=False,flip=False):
        tri=[(a,b,d),(b,c,d)] if alternate else [(a,b,c),(a,c,d)]
        faces.extend([(r,t,s) for r,s,t in tri] if flip else tri)
    for side in (1,-1):
        g={};surfaces[side]=g
        for j,v in enumerate(vals):
            for i,u in enumerate(vals):
                pos=panel(u,v,side,style)
                # Old VL linen density: 65 cm per repeat, not one tightly
                # stretched image per panel. Mirrored on the reverse only.
                tex=((-side)*pos[0]/.65,1-pos[1]/.65)
                g[i,j]=add(pos,tex,(side,i,j))
        for j in range(GRID):
            for i in range(GRID):
                face(g[i,j],g[i+1,j],g[i+1,j+1],g[i,j+1],(i+j)%2==1,side<0)
    ring=[(i,0) for i in range(GRID)]+[(GRID,j) for j in range(GRID)]+[(i,GRID) for i in range(GRID,0,-1)]+[(0,j) for j in range(GRID,0,-1)]
    bounds=[contour(vals[i],vals[j],style) for i,j in ring];loop=ring+[ring[0]]
    lengths=[0.]
    for a,b in zip(bounds,bounds[1:]+bounds[:1]):lengths.append(lengths[-1]+dist(a,b))
    band=[]
    for k,(i,j) in enumerate(loop):
        u,v=vals[i],vals[j];x,y,z=contour(u,v,style);indices=[]
        # Small genuine sewn ridge, centered between the two cloth panels.
        dx=(1 if i==GRID else -1 if i==0 else 0);dy=(1 if j==GRID else -1 if j==0 else 0);ln=hypot(dx,dy)
        for layer,off in [(1,0.),(0,.009),(-1,.018)]:
            pt=p[surfaces[layer][i,j]] if layer else (x+.0018*dx/ln,y+.0018*dy/ln,z)
            indices.append(add(pt,(lengths[k]/.65,.45+off/.65),(layer,i,j)))
        band.append(indices)
    for a,b in zip(band,band[1:]):
        for j in (0,1):face(a[j],a[j+1],b[j+1],b[j])
    sums={}
    for a,b,c in faces:
        n=cross(sub(p[b],p[a]),sub(p[c],p[a]))
        if sum(v*v for v in n)<1e-16:raise ValueError("collapsed cushion face")
        for k in [a,b,c]:
            acc=sums.setdefault(weld[k],[0.,0.,0.])
            for j in range(3):acc[j]+=n[j]
    ns=[unit(sums[k]) for k in weld]
    return p,ns,uv,faces

def blender_mesh(name,style):
    import bpy
    verts,ns,uv,faces=make(style)
    convert=lambda v:(v[0],-v[2],v[1])
    mesh=bpy.data.meshes.new(name);mesh.from_pydata([convert(p) for p in verts],[],faces);mesh.update()
    layer=mesh.uv_layers.new(name="LinenPanels")
    for face in mesh.polygons:
        face.use_smooth=True
        for loop in face.loop_indices:
            q=uv[mesh.loops[loop].vertex_index];layer.data[loop].uv=(q[0],1-q[1])
    if hasattr(mesh,"use_auto_smooth"):mesh.use_auto_smooth=True
    mesh.normals_split_custom_set_from_vertices([convert(n) for n in ns])
    return mesh
