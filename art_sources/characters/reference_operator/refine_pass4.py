"""Pass 4: fitted helmet, no straps/mask, collar zipper, short boots, detail polish."""
import bpy,ast,json,math,argparse
from pathlib import Path
from mathutils import Vector
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve();O=R/'output/pass2';Q=R/'qa/pass2'
bpy.ops.wm.open_mainfile(filepath=str(O/'reference_operator_pass3.blend'))
scene=bpy.context.scene;rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');rig.data.pose_position='REST'
contract={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
ASSETS=[];groups={}
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category'):ASSETS.append(o);groups.setdefault(o['category'],[]).append(o)
mod=ast.parse(Path(__file__).with_name('build_reference_character.py').read_text(encoding="utf-8"))
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in ['tag','apply','mesh','box','sphere','tube','ring','weight_from']:
  exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
mat=bpy.data.materials;cloth=mat['R26_OliveGrey_Ripstop'];reinforce=mat['R26_ReinforcedPanels'];nylon=mat['R26_Charcoal_Cordura'];webbing=mat['R26_Woven_Webbing'];metal=mat['R26_BlackenedMetal'];polymer=mat['R26_Matte_Polymer'];rubber=mat['R26_Rubber_Soles'];leather=mat['R26_Leather_Gloves_Boots'];stitch=mat['R26_SeamThread']
def remove(o):
 if o in ASSETS:ASSETS.remove(o)
 for a in groups.values():
  if o in a:a.remove(o)
 bpy.data.objects.remove(o,do_unlink=True)
# Remove the face covering completely and all helmet retention/chin straps.
for o in list(bpy.data.objects):
 if o.type=='MESH' and (o.get('category')=='mask' or o.name.startswith(('P2_Helmet_Retention','P2_Chin_Buckle','ChinStrap','P3_Removable_ClothFaceCover','P3_FaceCover_Edge'))):remove(o)
# Fit retained helmet shell and its rigid trim/mounting blanks closer to the head.
helmet_center=Vector((0,.040,1.715));scale=Vector((.925,.915,.925));helmet_names=[]
for o in list(bpy.data.objects):
 if o.type!='MESH' or o.get('category')!='helmet':continue
 inv=o.matrix_world.inverted();helmet_names.append(o.name)
 for v in o.data.vertices:
  p=o.matrix_world@v.co;p=helmet_center+Vector(((p.x-helmet_center.x)*scale.x,(p.y-helmet_center.y)*scale.y,(p.z-helmet_center.z)*scale.z));p.z-=.006;v.co=inv@p
 o.data.update()
# Add a restrained soft inner brow pad following the now-fitted shell.
pts=[(-.078,.154,1.708),(-.040,.172,1.700),(0,.177,1.697),(.040,.172,1.700),(.078,.154,1.708)]
tube('P4_Helmet_Inner_BrowPad',pts,.0038,rubber,'helmet','head')
# Functional-looking short collar zipper: two tapes, teeth, stop, and pull.
for x in [-.0042,.0042]:
 tube('P4_Collar_ZipTape_'+str(x),[(x,.096,1.505),(x,.094,1.548),(x,.092,1.576)],.00125,reinforce,'garment_detail','neck01')
for i,z in enumerate([1.514,1.520,1.526,1.532,1.538,1.544,1.550,1.556,1.562,1.568]):
 x=(-.0014 if i%2 else .0014);box('P4_ZipTooth_'+str(i),(x,.095,z),(.0048,.0022,.0025),metal,'garment_detail','neck01',.0005)
box('P4_ZipTopStop',(0,.094,1.574),(.010,.0028,.0032),metal,'garment_detail','neck01',.0007)
box('P4_ZipSlider',(0,.098,1.559),(.010,.0045,.012),metal,'garment_detail','neck01',.0015)
tube('P4_ZipPull',[(0,.101,1.557),(0,.105,1.547),(0,.105,1.539)],.00085,metal,'garment_detail','neck01')
# Convert all existing tall boot geometry and detailing into short ankle boots.
boot_objects=[]
for o in bpy.data.objects:
 if o.type!='MESH' or o.get('category')!='boots':continue
 boot_objects.append(o.name);inv=o.matrix_world.inverted()
 for v in o.data.vertices:
  p=o.matrix_world@v.co
  if p.z>.128:p.z=.128+(p.z-.128)*.28
  v.co=inv@p
 o.data.update()
for side,label in [(-1,'L'),(1,'R')]:
 cx=side*.205
 ring('P4_ShortBoot_AnkleCollar_'+label,(cx,.014,.153),.059,.071,.014,leather,'boots','lowerleg02.'+label,64)
 tube('P4_ShortBoot_TopStitch_'+label,[(cx+.059*math.cos(a),.014+.071*math.sin(a),.160) for a in [i*math.tau/72 for i in range(73)]],.0007,stitch,'boots','lowerleg02.'+label,True)
# Material polish: separate hard shell, webbing, cloth, and leather response.
for material,rough,spec in [(polymer,.57,.27),(nylon,.83,.22),(webbing,.88,.20),(cloth,.89,.22),(reinforce,.91,.20),(leather,.63,.29),(rubber,.92,.18),(metal,.38,.30)]:
 bs=material.node_tree.nodes.get('Principled BSDF');bs.inputs['Roughness'].default_value=rough;bs.inputs['Specular IOR Level'].default_value=spec
# Add restrained seam definition to the carrier lower edge.
for y in [.199,-.151]:
 tube('P4_Carrier_EdgeSeam_'+str(y),[(-.145,y,1.118),(-.08,y,1.108),(0,y,1.105),(.08,y,1.108),(.145,y,1.118)],.00065,stitch,'carrier','spine02')
# Audit weights and unchanged armature matrices.
unweighted=[]
for o in bpy.data.objects:
 if o.type!='MESH' or not o.get('category'):continue
 if o.vertex_groups and not any(m.type=='ARMATURE' for m in o.modifiers):m=o.modifiers.new('P4_Current164Skin','ARMATURE');m.object=rig
 for v in o.data.vertices:
  total=sum(g.weight for g in v.groups if o.vertex_groups[g.group].name in rig.data.bones)
  if total<1e-7:unweighted.append((o.name,v.index))
assert not unweighted,unweighted[:10]
assert contract=={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
scene['candidate_status']='P4 fitted helmet, no straps/mask, collar zipper, short boots; gameplay acceptance pending'
bpy.ops.wm.save_as_mainfile(filepath=str(O/'reference_operator_pass4.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(O/'reference_operator_pass4_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
report={'stage':'pass4 requested detail revision','bones':len(rig.data.bones),'authoring_bone_matrices_unchanged':True,'unweighted_vertices':0,'helmet_scale_xyz':list(scale),'helmet_vertical_offset_m':-.006,'helmet_straps_removed':True,'face_cover_removed':True,'collar_zipper_added':True,'boots_shortened':True,'boot_source_objects_modified':len(boot_objects),'helmet_source_objects_modified':len(helmet_names),'not_verified':['Godot ragdoll clipping','gameplay actions and weapon alignment','target hardware performance','final visual acceptance'],'visible_triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.data.objects if o.type=='MESH' and o.get('category') and not o.hide_render)}
(Q/'pass4-report.json').write_text(json.dumps(report,indent=2));print('PASS4_CREATED',json.dumps(report))
