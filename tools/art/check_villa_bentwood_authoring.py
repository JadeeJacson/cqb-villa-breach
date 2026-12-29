"""Re-create the actual curved plywood authoring block with real Blender modifiers."""
import ast
import math
from pathlib import Path
import sys
import bpy
from mathutils import Vector
root=Path(__file__).resolve().parent
sys.path.insert(0,str(root))
from villa_bentwood_uv import author_uv as bentwood_uv
script=root/"build_villa_living.py"
tree=ast.parse(script.read_text())
# The real source block from the curved plywood author comment up to rods.
start=next(i for i,line in enumerate(script.read_text().splitlines(),1) if line.startswith("# Curved plywood back:"))
end=next(i for i,line in enumerate(script.read_text().splitlines(),1) if line.startswith("bentwood_uv(ob)"))
fns=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ("activate","finish","uv_project","point")]
block=[n for n in tree.body if start<n.lineno<=end]
assert len(fns)==4 and len(block)==17
def register(ob,name,mat): return ob
exec(compile(ast.Module(body=fns+block,type_ignores=[]),str(script),"exec"),globals())
mesh=ob.data;mesh.calc_loop_triangles();uv=mesh.uv_layers.active.data
assert len(mesh.loop_triangles)==864,len(mesh.loop_triangles)
assert len(mesh.vertices)==434,len(mesh.vertices)
low=99.;high=0.;bad=0;checks=0;chart_faces=0
for tri in mesh.loop_triangles:
    pts=[mesh.vertices[i].co for i in tri.vertices];q=[uv[i].uv for i in tri.loops]
    physical=(pts[1]-pts[0]).cross(pts[2]-pts[0]).length
    tex=abs((q[1]-q[0]).cross(q[2]-q[0]))
    assert physical>1e-9
    checks+=1
    ratio=tex*1.3**2/physical;low=min(low,ratio);high=max(high,ratio)
    if ratio<.35:bad+=1
    if ratio<.35 or ratio>1.7:print("BAD",tri.polygon_index,ratio)
assert bad==0 and high<1.7,(bad,low,high)
print("[BENTWOOD-BLENDER-AUTHOR] checks=%d failed=0 area_ratio %.5f..%.5f"%(checks,low,high))
