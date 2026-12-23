"""Exercise the actual authoring function in Blender without rebuilding the Villa."""
import ast,bpy,math
from mathutils import Vector
from pathlib import Path
path=Path(__file__).with_name("build_villa_living.py")
tree=ast.parse(path.read_text());fn=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=="lathe")
def point(p):return Vector((p[0],-p[2],p[1]))
def register(ob,name,mat):return ob
TILE={"VL_Walnut":1.3,"VL_Stone":3.2,"VL_FabricOat":.65}
exec(compile(ast.Module(body=[fn],type_ignores=[]),str(path),"exec"),globals())
fixtures=[("VL_Walnut",[(0,.20),(.035,.21),(.055,.13),(.44,.085),(.50,.16)],32),
 ("VL_Stone",[(0,.235),(.008,.26),(.036,.26),(.045,.235)],40),
 ("VL_FabricOat",[(0,.255),(.012,.26),(.36,.185),(.372,.178),(.365,.172),(.018,.245),(0,.255)],40)]
for material,profile,segments in fixtures:
 ob=lathe("Authoring UV specimen",(0,0,0),profile,material,segments)
 mesh=ob.data;uv=mesh.uv_layers.active.data
 count=0
 for face in mesh.polygons:
  cap=len({v//segments for v in face.vertices})==1
  if cap:
   count+=1
   for loop in face.loop_indices:
    pos=mesh.vertices[mesh.loops[loop].vertex_index].co
    assert (uv[loop].uv-Vector((pos.x/TILE[material],pos.y/TILE[material]))).length<1e-6
  else:
   us=[uv[loop].uv.x for loop in face.loop_indices]
   assert max(us)-min(us)<1.01/segments
 assert count==(2 if profile[0]!=profile[-1] else 0)
 print("AUTHORING_LATHE_UV",material,"caps",count)
print("AUTHORING_LATHE_UV PASS")
