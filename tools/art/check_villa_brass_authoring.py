"""Run the actual isolated Blender lathe authoring function on its real pendant arguments."""
import ast,math,sys
from pathlib import Path
import bpy
from mathutils import Vector
path=Path(__file__).with_name('build_villa_living.py');tree=ast.parse(path.read_text())
fn=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='lathe')
def point(p):return Vector((p[0],-p[2],p[1]))
def register(ob,name,mat):return ob
TILE={}
exec(compile(ast.Module(body=[fn],type_ignores=[]),str(path),'exec'),globals())
node=next(n for n in ast.walk(tree) if isinstance(n,ast.Call) and isinstance(n.func,ast.Name)
          and n.func.id=='lathe' and n.keywords and any(k.arg=='arc_uv' for k in n.keywords))
args=[ast.literal_eval(a) for a in node.args];kwargs={k.arg:ast.literal_eval(k.value) for k in node.keywords}
assert args[0]=='Shade' and args[3]=='VL_Brass' and kwargs=={'arc_uv':True}
mesh=lathe(*args,**kwargs).data;uv=mesh.uv_layers.active.data;sectors=args[4]
frac=[0.]
for a,b in zip(args[2],args[2][1:]):frac.append(frac[-1]+math.dist(a,b))
for poly in mesh.polygons:
    coords=[uv[i].uv for i in poly.loop_indices];assert len(coords)==4
    assert abs(max(x for x,y in coords)-min(x for x,y in coords)-1/sectors)<1e-6
    for i,(u,v) in zip(poly.loop_indices,coords):
        ring=mesh.loops[i].vertex_index//sectors
        assert abs((1-v)-frac[ring]/frac[-1])<1e-6
assert len(mesh.polygons)==480
print('AUTHORING_SPUN_BRASS PASS 480 native quad faces and their 1920 corner UVs')
