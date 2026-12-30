"""Exercise the actual leaf authoring function without rebuilding the Villa."""
import ast
import bpy
import math
from mathutils import Vector
from pathlib import Path

path=Path(__file__).with_name("build_villa_living.py")
tree=ast.parse(path.read_text())
leaf_fn=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=="leaf")
def point(v):return Vector((v[0],-v[2],v[1]))
def register(ob,name,mat):return ob
exec(compile(ast.Module(body=[leaf_fn],type_ignores=[]),str(path),"exec"),globals())
for direction,length,width in [((.8,.30,.6),.18,.079),((1,1,0),.48,.10),((-.6,.3,.8),.13,.044)]:
    existing=set(bpy.context.scene.objects)
    leaf("Leaf authoring sample",(0,0,0),direction,length,width,"VL_Leaf")
    created=set(bpy.context.scene.objects)-existing
    obj,=created
    mesh=obj.data;mesh.calc_loop_triangles()
    assert len(mesh.vertices)==23 and len(mesh.loop_triangles)==28
    uv=mesh.uv_layers.active.data
    for tri in mesh.loop_triangles:
        assert tri.area>1e-10
        a,b,c=[uv[j].uv for j in tri.loops]
        assert abs((b-a).cross(c-a))>1e-7
    coords={(round(uv[i].uv.x,4),round(uv[i].uv.y,4)) for i in range(len(uv))}
    assert (.5,0) in coords and (.5,1) in coords
    print("AUTHORING_LEAF",direction,"23 vertices / 28 triangles")
    bpy.data.objects.remove(obj,do_unlink=True)
print("AUTHORING_LEAF PASS")
