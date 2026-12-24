"""Run the real Blender rod constructor for each of the 12 authored components."""
import ast
import math
from pathlib import Path
import sys
import bpy
from mathutils import Vector
root=Path(__file__).resolve().parent
sys.path.insert(0,str(root))
from villa_wood_rod_uv import author_uv as wood_rod_uv,rod_specs
source=root/"build_villa_living.py"
tree=ast.parse(source.read_text())
functions=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ("point","rod")]
assert len(functions)==2
def register(ob,name,mat):return ob
exec(compile(ast.Module(body=functions,type_ignores=[]),str(source),"exec"),globals())
checks=0;rods=0;low=99.;high=0.
for CURRENT_NAME in ("armchair","dining_chair"):
    for i,(a,b,r,n) in enumerate(rod_specs(CURRENT_NAME)):
        name={"armchair":"SplayedLeg" if i<4 else "ArmUpright",
              "dining_chair":"TaperedLeg" if i<4 else "BackSupport"}[CURRENT_NAME]
        ob=rod(name,a,b,r,"VL_Walnut",n);mesh=ob.data
        mesh.calc_loop_triangles()
        assert len(mesh.loop_triangles)==4*n-4 and len(mesh.vertices)==2*n
        uv=mesh.uv_layers.active.data
        for tri in mesh.loop_triangles:
            p=[mesh.vertices[i].co for i in tri.vertices]
            q=[uv[i].uv for i in tri.loops]
            geometric=(p[1]-p[0]).cross(p[2]-p[0]).length
            tex=abs((q[1]-q[0]).cross(q[2]-q[0]))*1.3**2
            ratio=tex/geometric;low=min(low,ratio);high=max(high,ratio)
            assert abs(ratio-1)<.003,(CURRENT_NAME,i,ratio)
            checks+=1
        rods+=1;bpy.data.objects.remove(ob,do_unlink=True);bpy.data.meshes.remove(mesh)
assert rods==12 and checks==688
# Nonselected source names preserve Blender's original chart unchanged.
CURRENT_NAME="fixture_unselected"
ob=rod("Unselected",(0,0,0),(0,.4,0),.02,"VL_Walnut",16)
mesh=ob.data;uv=mesh.uv_layers.active.data
assert min(v.uv.x for v in uv)==0.0 and max(v.uv.x for v in uv)==1.0
print(f"[WOOD-ROD-BLENDER] {rods} rods, {checks}/{checks} author triangles, density {low:.6f}..{high:.6f}; unrelated source chart unchanged")
