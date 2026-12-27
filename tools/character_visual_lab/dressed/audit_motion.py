import bpy,sys,json,math
from argparse import ArgumentParser
from pathlib import Path
from mathutils.bvhtree import BVHTree
parser=ArgumentParser();parser.add_argument("--asset",type=Path,required=True);parser.add_argument("--out",type=Path,required=True);args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.asset))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
shoe=next(o for o in bpy.context.scene.objects if o.type=='MESH' and 'shoes02' in o.name)
cloth=next(o for o in bpy.context.scene.objects if o.type=='MESH' and 'casualsuit' in o.name)
for track in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(track)
selected=[v.index for v in shoe.data.vertices if (shoe.matrix_world@v.co).z>.105]
print("upper rest vertices",len(selected),"all shoe vertices",len(shoe.data.vertices))
results={}
for name in ["Idle","Walk","Walk_Formal"]:
 action=next(a for a in bpy.data.actions if a.name==name or a.name.startswith(name+"_") and (name!="Idle" or "Talking" not in a.name) and (name!="Walk" or "Formal" not in a.name))
 rig.animation_data.action=action
 start,end=action.frame_range
 sample=[]
 for phase in range(12):
  frame=start+(end-start)*phase/12
  bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame))
  bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
  obj=cloth.evaluated_get(deps);mesh=obj.to_mesh();vertices=[obj.matrix_world@v.co for v in mesh.vertices];tree=BVHTree.FromPolygons(vertices,[list(f.vertices) for f in mesh.polygons]);obj.to_mesh_clear()
  obj=shoe.evaluated_get(deps);mesh=obj.to_mesh();coords=[obj.matrix_world@v.co for v in mesh.vertices];obj.to_mesh_clear()
  outside=[]
  for index in selected:
   v=coords[index];point,normal,i,dist=tree.find_nearest(v);signed=(v-point).dot(normal)
   if signed>.001:outside.append(signed)
  min_z=min(v.z for v in coords)
  sample.append({"phase":phase/12,"floor_y_m":min_z,"outside_over_1mm":len(outside),"max_signed_m":max(outside,default=0)})
 results[name]={"samples":sample,"upper_sock_vertices":len(selected),"min_floor_m":min(x["floor_y_m"] for x in sample),"max_floor_m":max(x["floor_y_m"] for x in sample),"maximum_outside_vertices":max(x["outside_over_1mm"] for x in sample),"max_signed_m":max(x["max_signed_m"] for x in sample)}
 print(name,results[name])
args.out.write_text(json.dumps(results,indent=2)+"\n")
