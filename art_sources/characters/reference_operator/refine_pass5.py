"""Pass 5: remove brow line, clear collar from neck, close trouser/boot gaps."""
import bpy,ast,json,math,argparse
from pathlib import Path
from mathutils import Vector
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve();O=R/'output/pass2';Q=R/'qa/pass2'
bpy.ops.wm.open_mainfile(filepath=str(O/'reference_operator_pass4.blend'))
scene=bpy.context.scene;rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');rig.data.pose_position='REST'
contract={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
ASSETS=[];groups={}
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category'):ASSETS.append(o);groups.setdefault(o['category'],[]).append(o)
mod=ast.parse(Path(__file__).with_name('build_reference_character.py').read_text(encoding="utf-8"))
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in ['tag','apply','mesh','tube','weight_from']:
  exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
mat=bpy.data.materials;cloth=mat['R26_OliveGrey_Ripstop'];reinforce=mat['R26_ReinforcedPanels'];stitch=mat['R26_SeamThread']
def remove(o):
 if o in ASSETS:ASSETS.remove(o)
 for a in groups.values():
  if o in a:a.remove(o)
 bpy.data.objects.remove(o,do_unlink=True)
# The horizontal black line was the added inner brow pad; remove it completely.
for o in list(bpy.data.objects):
 if o.name.startswith('P4_Helmet_Inner_BrowPad'):remove(o)
# Flare the upper front collar away from the neck while keeping its base welded to the shirt boundary.
collar=bpy.data.objects['P3_Continuous_StandCollar'];inv=collar.matrix_world.inverted();moved=0
for v in collar.data.vertices:
 p=collar.matrix_world@v.co;t=max(0,min(1,(p.z-1.545)/.034));a=math.atan2(p.y-.025,p.x);front=max(0,math.sin(a))
 if t>0:
  p.y+=.014*t*front**1.5;p.x+=math.copysign(.0032*t*(1-front*.45),p.x);v.co=inv@p;moved+=1
collar.data.update()
# Move zipper hardware with the flared front panel.
for o in bpy.data.objects:
 if not o.name.startswith('P4_') or 'Zip' not in o.name or o.type!='MESH':continue
 inv=o.matrix_world.inverted()
 for v in o.data.vertices:
  p=o.matrix_world@v.co;t=max(0,min(1,(p.z-1.505)/.070));p.y+=.010*t;v.co=inv@p
 o.data.update()
# Add cloth ankle transitions tucked into both short boots and trouser legs.
for side,label in [(-1,'L'),(1,'R')]:
 cx=side*.205;N=80;verts=[];faces=[]
 levels=[(.145,.057,.071,.014),(.170,.060,.073,.014),(.205,.063,.071,.013),(.238,.065,.069,.012)]
 for z,rx,ry,cy in levels:
  for i in range(N):
   a=math.tau*i/N;verts.append((cx+rx*math.cos(a),cy+ry*math.sin(a),z))
 for r in range(len(levels)-1):
  for i in range(N):faces.append((r*N+i,r*N+(i+1)%N,(r+1)*N+(i+1)%N,(r+1)*N+i))
 cuff=mesh('P5_Tucked_AnkleCuff_'+label,verts,faces,cloth,'garment_detail','lowerleg02.'+label);sol=cuff.modifiers.new('Cuff_Fabric_Thickness','SOLIDIFY');sol.thickness=.0018;apply(cuff,sol)
 tube('P5_AnkleCuff_TopSeam_'+label,verts[-N:],.0007,stitch,'garment_detail','lowerleg02.'+label,True)
 tube('P5_AnkleCuff_BootSeam_'+label,verts[:N],.00065,reinforce,'garment_detail','lowerleg02.'+label,True)
# Preserve skin and armature contract.
unweighted=[]
for o in bpy.data.objects:
 if o.type!='MESH' or not o.get('category'):continue
 if o.vertex_groups and not any(m.type=='ARMATURE' for m in o.modifiers):m=o.modifiers.new('P5_Current164Skin','ARMATURE');m.object=rig
 for v in o.data.vertices:
  total=sum(g.weight for g in v.groups if o.vertex_groups[g.group].name in rig.data.bones)
  if total<1e-7:unweighted.append((o.name,v.index))
assert not unweighted,unweighted[:10]
assert contract=={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
scene['candidate_status']='P5 brow line removed, collar clearance corrected, ankle gaps closed; gameplay acceptance pending'
bpy.ops.wm.save_as_mainfile(filepath=str(O/'reference_operator_pass5.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(O/'reference_operator_pass5_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
report={'stage':'pass5 requested visible defect corrections','bones':len(rig.data.bones),'authoring_bone_matrices_unchanged':True,'unweighted_vertices':0,'horizontal_brow_pad_removed':True,'collar_vertices_flared':moved,'zipper_moved_with_collar':True,'ankle_transition_cuffs_added':2,'not_verified':['Godot ragdoll clipping','gameplay actions and weapon alignment','target hardware performance','final visual acceptance'],'visible_triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.data.objects if o.type=='MESH' and o.get('category') and not o.hide_render)}
(Q/'pass5-report.json').write_text(json.dumps(report,indent=2));print('PASS5_CREATED',json.dumps(report))
