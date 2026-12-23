"""Exercise and round-trip the same two actual Blender mesh constructor results."""
from pathlib import Path
import sys
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
from villa_cushion_panels import make,blender_mesh
from mathutils import Vector
checks=0
def ck(ok,msg):
    global checks
    checks+=1
    if not ok:raise AssertionError(msg)
for style in (0,1):
    p,n,uv,tris=make(style);mesh=blender_mesh("Panel-%d"%style,style)
    ck(not mesh.validate(clean_customdata=False),"no invalid Blender geometry to repair")
    ck(len(mesh.vertices)==365 and len(mesh.polygons)==560 and all(f.use_smooth for f in mesh.polygons),"real native Blender sizes and smooth flags")
    ck(mesh.has_custom_normals,"authored shading normals present")
    P=lambda v:Vector((v[0],-v[2],v[1]))
    ck(max((v.co-P(point)).length for v,point in zip(mesh.vertices,p))<1e-6,"same actual shape in Blender axes")
    ck(all(tuple(f.vertices)==tuple(t) for f,t in zip(mesh.polygons,tris)),"same winding as patched production geometry")
    ck(max((mesh.uv_layers.active.data[j].uv-Vector((uv[loop.vertex_index][0],1-uv[loop.vertex_index][1]))).length for j,loop in enumerate(mesh.loops))<1e-6,"exact loop UV after Blender/glTF V inversion")
    bpy.data.meshes.remove(mesh)
print("[SOFA-BLENDER-AUTHOR] checks=%d failed=0"%checks)
