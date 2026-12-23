"""Exercise the real updated Blender box authoring path on all seven slabs."""
import ast
from pathlib import Path
import json
import bpy
from mathutils import Vector

path=Path(__file__).with_name("build_villa_living.py")
tree=ast.parse(path.read_text())
names={"point","activate","finish","uv_project","floor_top_chart","box"}
functions=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in names]
constants=[n for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id in {"TILE","FLOOR_INSTALL_ORIGINS"} for t in n.targets)]
assert len(functions)==len(names) and len(constants)==2
def register(ob,name,mat):return ob
exec(compile(ast.Module(body=constants+functions,type_ignores=[]),str(path),"exec"),globals())
spec=json.loads((path.parents[2]/"data/levels/villa_living_wing.json").read_text())
checks=0
def ck(ok,label):
    global checks
    assert ok,label
    checks+=1
for row in [r for r in spec["geometry"] if r["group"]=="surfaces"]:
    name=row["id"]
    CURRENT_NAME="not_a_floor"
    before=box(name,row["center"],row["size"],row["material"],bevel=0)
    CURRENT_NAME="surfaces"
    after=box(name,row["center"],row["size"],row["material"],bevel=0)
    ax,az=FLOOR_INSTALL_ORIGINS[name]
    bm,am=before.data,after.data
    ck(len(bm.polygons)==len(am.polygons)==6 and len(bm.vertices)==len(am.vertices)==8,name+" same base cube")
    ck(all((b.co-a.co).length<1e-7 for b,a in zip(bm.vertices,am.vertices)),name+" positions identical")
    old_uv=bm.uv_layers.active.data;uv=am.uv_layers.active.data
    changed=[]
    for face in am.polygons:
        if face.normal.z>.9999:
            for i in face.loop_indices:
                q=am.vertices[am.loops[i].vertex_index].co+after.location
                ck((uv[i].uv-Vector(((q.x-ax)/3.2,(q.y+az)/3.2))).length<1e-6,name+" continuous new top source")
                ck(am.corner_normals[i].vector.dot(Vector((0,0,1)))>.999999,name+" flat top loop normal")
                changed.append(i)
        else:
            for i in face.loop_indices:
                ck((uv[i].uv-old_uv[i].uv).length<1e-7,name+" original side/bottom UV")
                ck((am.corner_normals[i].vector-bm.corner_normals[i].vector).length<.002,name+" preserved side/bottom loop normal")
    ck(len(changed)==4,name+" only four top face loop corners")
    bpy.data.objects.remove(before,do_unlink=True);bpy.data.objects.remove(after,do_unlink=True)
print(f"[FLOOR-AUTHORING] {checks}/{checks} checks")
