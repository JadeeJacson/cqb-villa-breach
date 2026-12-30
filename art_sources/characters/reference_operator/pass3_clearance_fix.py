import bpy,ast
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
import argparse
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve();O=R/'output/pass2';bpy.ops.wm.open_mainfile(filepath=str(O/'reference_operator_pass3.blend'));scene=bpy.context.scene;rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');ASSETS=[];groups={}
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category'):ASSETS.append(o);groups.setdefault(o['category'],[]).append(o)
mod=ast.parse(Path(__file__).with_name('build_reference_character.py').read_text(encoding="utf-8"))
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in ['tag','apply','mesh','weight_from']:exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
mask=bpy.data.objects['P3_Removable_ClothFaceCover'];inv=mask.matrix_world.inverted()
for v in mask.data.vertices:
 p=mask.matrix_world@v.co
 if False:p.y+=0
 v.co=inv@p
mask.data.update()
for o in list(bpy.data.objects):
 if o.name.startswith('P3_Conforming_ShoulderPad'):
  if o in ASSETS:ASSETS.remove(o)
  for a in groups.values():
   if o in a:a.remove(o)
  bpy.data.objects.remove(o,do_unlink=True)
shirt=bpy.data.objects['P2_Continuous_Combat_Shirt'];mw=shirt.matrix_world;world=[mw@v.co for v in shirt.data.vertices];bvh=BVHTree.FromPolygons(world,[tuple(p.vertices) for p in shirt.data.polygons]);ny=26;nx=7
for side in [-1,1]:
 rows=[]
 for j in range(ny):
  y=.120+(-.170)*j/(ny-1);xc=side*(.14+.012*(1-(2*j/(ny-1)-1)**2));row=[]
  for i in range(nx):
   x=xc+(i-3)*.0055;hit=bvh.ray_cast(Vector((x,y,2)),Vector((0,0,-1)))
   if not hit[0]:row=[];break
   row.append((x,y,hit[0].z+.0035))
  if row:rows.append(row)
 vv=[p for row in rows for p in row];ff=[]
 for j in range(len(rows)-1):
  for i in range(nx-1):k=j*nx+i;ff.append((k,k+1,k+nx+1,k+nx))
 o=mesh('P3_Conforming_ShoulderPad_'+str(side),vv,ff,bpy.data.materials['R26_Charcoal_Cordura'],'carrier');weight_from(o,[shirt]);m=o.modifiers.new('Shoulder_Padding','SOLIDIFY');m.thickness=.0045;apply(o,m)
bpy.ops.wm.save_as_mainfile(filepath=str(O/'reference_operator_pass3.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(O/'reference_operator_pass3_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
print('PASS3_CLEARANCE_FIXED',len(rows))
