"""Exercise the same Blender box, bevel and UV functions as the source generator."""
from pathlib import Path
import sys,ast,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from villa_book_layout import blender_uv as bind_book_uv,CHARTS
path=Path(__file__).with_name("build_villa_living.py");tree=ast.parse(path.read_text())
names={"books","box","point","finish","uv_project","activate"}
fns=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in names]
def register(ob,name,mat):ob.name=name;return ob
TILE={}
exec(compile(ast.Module(body=fns,type_ignores=[]),str(path),"exec"),globals())
books(0,.1,0,4)
for j in range(4):
    ob=bpy.data.objects["Book_%02d"%j];mesh=ob.data;mesh.calc_loop_triangles()
    assert len(mesh.loop_triangles)==188
    charts=set();off_u=j%2*512;off_v=j//2*512
    for tr in mesh.loop_triangles:
        coords=[mesh.uv_layers.active.data[i].uv for i in tr.loops]
        assert abs((coords[1]-coords[0]).cross(coords[2]-coords[0]))>1e-12
        u=sum(v.x for v in coords)/3*1024-off_u;v=sum(1-v.y for v in coords)/3*1024-off_v
        matches=[k for k,(l,t,r,b) in CHARTS.items() if l<=u<=r and t<=v<=b]
        assert len(matches)==1;charts.add(matches[0])
    assert len(charts)==4
    print("BOOK_AUTHORING",j,"188 triangles and all four atlas charts")
print("BOOK_AUTHORING_OK")
