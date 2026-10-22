import bpy,json,argparse
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve();O=R/'output/pass2';Q=R/'qa/pass2';bpy.ops.wm.open_mainfile(filepath=str(O/'reference_operator_pass5.blend'));rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');rig.data.pose_position='REST'
head=next(o for o in bpy.data.objects if o.get('category')=='head');hw=[head.matrix_world@v.co for v in head.data.vertices];hb=BVHTree.FromPolygons(hw,[tuple(p.vertices) for p in head.data.polygons]);collar=bpy.data.objects['P3_Continuous_StandCollar'];inv=collar.matrix_world.inverted();moved=0
for v in collar.data.vertices:
 p=collar.matrix_world@v.co
 if p.y<=.045 or p.z<=1.515:continue
 hit=hb.ray_cast(Vector((p.x,.35,p.z)),Vector((0,-1,0)))
 if hit[0]:
  target=hit[0].y+.006
  if p.y<target:p.y=target;v.co=inv@p;moved+=1
collar.data.update()
for o in bpy.data.objects:
 if o.type!='MESH' or not o.name.startswith('P4_') or 'Zip' not in o.name:continue
 inv=o.matrix_world.inverted()
 for v in o.data.vertices:
  p=o.matrix_world@v.co;hit=hb.ray_cast(Vector((p.x,.35,p.z)),Vector((0,-1,0)))
  if hit[0] and p.y<hit[0].y+.009:p.y=hit[0].y+.009;v.co=inv@p
 o.data.update()
bpy.ops.wm.save_as_mainfile(filepath=str(O/'reference_operator_pass5.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(O/'reference_operator_pass5_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
rep={'collar_vertices_moved_to_head_clearance':moved,'minimum_target_clearance_m':.006,'zipper_target_clearance_m':.009};(Q/'pass5-collar-clearance-fix.json').write_text(json.dumps(rep,indent=2));print(rep)
