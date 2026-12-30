import bpy,math,json,sys
from argparse import ArgumentParser
from mathutils import Quaternion,Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
parser=ArgumentParser();parser.add_argument('--asset-dir',type=Path,required=True);root=parser.parse_args(sys.argv[sys.argv.index('--')+1:]).asset_dir
results={}
for name in ('human-opaque.glb','human-fitted.glb'):
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.ops.import_scene.gltf(filepath=str(root/name))
 rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
 cloth=next(o for o in bpy.context.scene.objects if o.type=='MESH' and 'casualsuit' in o.name)
 shoe=next(o for o in bpy.context.scene.objects if o.type=='MESH' and 'shoes02' in o.name)
 selected=[v.index for v in shoe.data.vertices if (shoe.matrix_world@v.co).z>.105]
 def rotate(name,degrees):
  bone=rig.pose.bones[name]; q=bone.bone.matrix_local.to_quaternion()
  bone.rotation_mode='QUATERNION';bone.rotation_quaternion=q.inverted()@Quaternion(Vector((1,0,0)),math.radians(degrees))@q
 results[name]={}
 poses={'rest':{},'left_forward':{'thigh_l':-10,'calf_l':14,'foot_l':-4,'thigh_r':8,'calf_r':4,'foot_r':-5},'right_forward':{'thigh_r':-10,'calf_r':14,'foot_r':-4,'thigh_l':8,'calf_l':4,'foot_l':-5}}
 for pose,changes in poses.items():
  for bone in rig.pose.bones:
   bone.rotation_mode='QUATERNION';bone.rotation_quaternion=Quaternion((1,0,0,0))
  for b,degrees in changes.items():rotate(b,degrees)
  bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
  a=cloth.evaluated_get(deps);mesh=a.to_mesh()
  vertices=[a.matrix_world@v.co for v in mesh.vertices];tree=BVHTree.FromPolygons(vertices,[list(f.vertices) for f in mesh.polygons]);a.to_mesh_clear()
  a=shoe.evaluated_get(deps);mesh=a.to_mesh();coords=[a.matrix_world@v.co for v in mesh.vertices];a.to_mesh_clear()
  outside=[]
  for i in selected:
   v=coords[i];point,normal,index,dist=tree.find_nearest(v);signed=(v-point).dot(normal)
   if signed>.001:outside.append(signed)
  results[name][pose]={"sampled_upper_vertices":len(selected),"outside_over_1mm":len(outside),"max_m":max(outside,default=0)}
  print(name,pose,results[name][pose])
(root/'ankle-pose-audit.json').write_text(json.dumps(results,indent=2)+"\n")
