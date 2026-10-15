"""Native full-body FK, individual digit curl/splay and ankle articulation.
Run after add_authoring_rig.py. Controls never alter the 164 deform rest bones.
"""
import bpy, hashlib, json, math, pathlib
from mathutils import Matrix,Vector
ROOT=pathlib.Path(__file__).resolve().parents[1]
SOURCE=ROOT/'source/buddy_v2.authoring.generated.blend'
OUTPUT=ROOT/'source/buddy_v2.animation-authoring.generated.blend'
if bpy.app.version[:3]!=(4,5,4):raise RuntimeError('Blender 4.5.4 required')
bpy.ops.wm.open_mainfile(filepath=str(SOURCE));a=next(o for o in bpy.data.objects if o.type=='ARMATURE')
bpy.context.view_layer.objects.active=a
if a.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
a['Limb_IK']=0.;a.update_tag();bpy.context.view_layer.update()
names=[b.name for b in a.data.bones if b.use_deform];rest={n:a.data.bones[n].matrix_local.copy() for n in names};ref={n:a.pose.bones[n].matrix.copy() for n in names}
if len(names)!=164:raise RuntimeError('Expected stable 164-bone deform rig')
ordered=sorted(names,key=lambda n:len(a.data.bones[n].parent_recursive))
digits=[n for n in names if n.startswith('finger') and '-' in n]
bpy.ops.object.mode_set(mode='EDIT');eb=a.data.edit_bones
for n in ordered:
 b=eb.new('CTRL_FK_'+n);b.head=eb[n].head.copy();b.tail=eb[n].tail.copy();b.roll=eb[n].roll;b.use_deform=False
for n in digits:
 b=eb.new('MCH_digit_'+n);b.head=eb[n].head.copy();b.tail=eb[n].tail.copy();b.roll=eb[n].roll;b.use_deform=False;b.parent=eb['CTRL_FK_'+n]
for n in ordered:
 parent=eb[n].parent
 if parent:
  if parent.name not in names:raise RuntimeError('Unexpected deform parent '+parent.name)
  # Hands/toes follow the solved anatomical endpoint in BOTH FK and IK.
  # Parenting them to the unused FK wrist would detach fingers during IK.
  eb['CTRL_FK_'+n].parent=eb[parent.name] if parent.name.startswith(('wrist.','foot.')) else eb[('MCH_digit_' if parent.name in digits else 'CTRL_FK_')+parent.name]
  eb['CTRL_FK_'+n].use_connect=eb[n].use_connect
for side in ['L','R']:
 parent=eb['CTRL_foot_ik.'+side];b=eb.new('CTRL_ankle_articulation.'+side);b.head=parent.head.copy();b.tail=parent.tail.copy();b.roll=parent.roll;b.parent=parent;b.use_deform=False
bpy.ops.object.mode_set(mode='OBJECT')
for n in ordered:a.pose.bones['CTRL_FK_'+n].matrix=ref[n];bpy.context.view_layer.update()
a['Body_FK']=1.;a.id_properties_ui('Body_FK').update(min=0,max=1,default=1,description='Native FK controls. Set Body_FK=0 and Limb_IK=0 to play original baked actions.')
for n in names:
 pb=a.pose.bones[n];c=pb.constraints.new('COPY_TRANSFORMS');c.name='Animation authoring / Body_FK';c.target=a;c.subtarget=('MCH_digit_' if n in digits else 'CTRL_FK_')+n;c.owner_space='POSE';c.target_space='POSE'
 pb.constraints.move(len(pb.constraints)-1,0)
 d=c.driver_add('influence').driver;v=d.variables.new();v.name='enabled';v.type='SINGLE_PROP';v.targets[0].id=a;v.targets[0].data_path='["Body_FK"]';d.expression='enabled'
# Anatomical nail normals establish flex axes, not left/right Euler guesses.
human=bpy.data.objects['AnatomyReference'];nail=human.vertex_groups['fingernails'].index
normals={}
for side in ['L','R']:
 normal=Vector();sign=1 if side=='L' else -1
 for v in human.data.vertices:
  if v.co.x*sign<0:continue
  for g in v.groups:
   if g.group==nail:normal+=v.normal*g.weight
 normals[side]=normal.normalized()
 palm=a.pose.bones['CTRL_FK_wrist.'+side]
 for digit in range(1,6):
  for role,limit in [('Curl',1.),('Splay',1.)]:
   key=f'{role}_{digit}';palm[key]=0.;palm.id_properties_ui(key).update(min=-limit,max=limit,default=0,description='Additional digit '+role.lower()+'; zero preserves snapped pose. Individual FK controls remain editable.')
for n in digits:
 side=n[-1];digit=int(n[6]);segment=int(n.split('-')[1].split('.')[0]);b=a.data.bones[n]
 forward=(b.tail_local-b.head_local).normalized();axis=forward.cross(-normals[side])
 if axis.length<.01:raise RuntimeError('Degenerate digit flex axis '+n)
 axis=(b.matrix_local.to_3x3().inverted()@axis.normalized()).normalized();ax,ay,az=axis
 amount=[.45,.70,.55][segment-1]*(.65 if digit==1 else 1)
 cu=f'cos(curl*{amount/2:.12g})';su=f'sin(curl*{amount/2:.12g})'
 cv='cos(splay*.1)' if segment==1 else '1';sv='sin(splay*.1)' if segment==1 else '0'
 expressions=[f'{cu}*{cv}-({az})*{su}*{sv}',f'({ax})*{su}*{cv}+({ay})*{su}*{sv}',f'({ay})*{su}*{cv}-({ax})*{su}*{sv}',f'({az})*{su}*{cv}+{cu}*{sv}']
 pb=a.pose.bones['MCH_digit_'+n];pb.rotation_mode='QUATERNION';pb.matrix_basis=Matrix.Identity(4)
 for i,expression in enumerate(expressions):
  d=pb.driver_add('rotation_quaternion',i).driver
  for variable,role in [('curl','Curl'),('splay','Splay')]:
   v=d.variables.new();v.name=variable;v.type='SINGLE_PROP';v.targets[0].id=a;v.targets[0].data_path=f'pose.bones["CTRL_FK_wrist.{side}"]["{role}_{digit}"]'
  d.expression=expression
for side in ['L','R']:
 foot=a.pose.bones['CTRL_foot_ik.'+side];child=a.pose.bones['CTRL_ankle_articulation.'+side];child.rotation_mode='XYZ';child.matrix_basis=Matrix.Identity(4)
 for component,key in [(0,'Ankle_pitch'),(1,'Ankle_bank')]:
  foot[key]=0.;foot.id_properties_ui(key).update(min=-35,max=35,default=0,description='Ankle rotation in degrees, not automatic heel/toe pivot or ground locking.')
  d=child.driver_add('rotation_euler',component).driver;v=d.variables.new();v.name='angle';v.type='SINGLE_PROP';v.targets[0].id=a;v.targets[0].data_path=f'pose.bones["CTRL_foot_ik.{side}"]["{key}"]';d.expression='angle*pi/180'
 for pb in a.pose.bones:
  for c in pb.constraints:
   if c.target==a and c.subtarget=='CTRL_foot_ik.'+side:c.subtarget=child.name
# Focus collections: whole body, digits and toes; mechanisms stay hidden.
body=a.data.collections.new('04 · Body FK (Body_FK)');hands=a.data.collections.new('05 · Fingers and thumb FK');feet=a.data.collections.new('06 · Foot and toes FK')
widget=bpy.data.objects.get('WGT_target')
for n in names:
 b=a.data.bones['CTRL_FK_'+n]
 for col in list(b.collections):col.unassign(b)
 (hands if n in digits or n.startswith('metacarpal') else feet if n.startswith(('foot','toe')) else body).assign(b)
 b.hide=False;b.color.palette='THEME04';pb=a.pose.bones[b.name];pb.custom_shape=widget;pb.use_custom_shape_bone_size=False;pb.custom_shape_scale_xyz=(.012,)*3 if n in digits or n.startswith('toe') else (.04,)*3
for n in digits:
 b=a.data.bones['MCH_digit_'+n]
 for col in list(b.collections):col.unassign(b)
 a.data.collections['03 · Mechanisms (do not animate)'].assign(b)
for side in ['L','R']:a.data.collections['01 · IK targets & poles'].assign(a.data.bones['CTRL_ankle_articulation.'+side])
a['Limb_IK']=1.;a['Rig_version']='animation-authoring-v2';a['Rig_scope']='164-bone full FK + 4 limb IK + 10 digit curl/splay pairs + ankle pitch/bank. No facial performance rig, IK/FK auto-match, foot locking or reload events.';a.update_tag();bpy.context.view_layer.update()
print('ANKLE_DEBUG', [(n,list(a.data.bones[n].matrix_local.to_quaternion()),list(a.pose.bones[n].matrix_basis.to_quaternion()),list(a.pose.bones[n].rotation_euler)) for n in ['CTRL_foot_ik.L','CTRL_ankle_articulation.L']],flush=True)
print('FOOT_MATRICES',[(n,list(a.pose.bones[n].head),list(a.pose.bones[n].matrix.to_quaternion())) for n in ['foot.L','CTRL_FK_foot.L','CTRL_foot_ik.L','CTRL_ankle_articulation.L','CTRL_FK_toe3-1.L']],list(ref['foot.L'].to_quaternion()),flush=True)
error=max((a.pose.bones[n].head-ref[n].translation).length for n in names)
rest_error=max(abs(rest[n][i][j]-a.data.bones[n].matrix_local[i][j]) for n in names for i in range(4) for j in range(4))
report={'deform_bones':164,'fk_controls':len(names),'digit_mechanisms':len(digits),'ankle_controls':2,'rest_matrix_error':rest_error,'initial_head_error_m':error,'source_sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),'scope':'Native animation authoring, not finished gameplay animation'}
(ROOT/'diagnostics/animation_authoring_build.json').write_text(json.dumps(report,indent=2)+'\n')
print('LARGEST_ERRORS',sorted([(n,(a.pose.bones[n].head-ref[n].translation).length,list(a.pose.bones['CTRL_FK_'+n].head),list(ref[n].translation)) for n in names],key=lambda x:-x[1])[:5],flush=True)
if rest_error>1e-6 or error>.001:raise RuntimeError('Authoring controls changed original ready anatomy: '+str(report))
bpy.data.texts.new('ANIMATION AUTHORING — start here').write('Body_FK=1 enables CTRL_FK body/digits. Limb_IK=1 overrides limbs with targets/poles.\nWrist FK properties Curl_1..5 / Splay_1..5 are additive; zero preserves snapped pose, manual FK remains available.\nFoot IK properties Ankle_pitch / Ankle_bank are ankle rotations, not foot roll pivots or automatic contact.\nShow collections 04/05/06 for body, fingers and toes. Controls are native constraints and drivers; no Python callback.\nFor original clips turn BOTH Body_FK and Limb_IK off. Targets start at ready frame 1; no auto match.\nSave manual work under a NEW non-generated filename.\n')
bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT),compress=True);print('ANIMATION_AUTHORING_DONE',json.dumps(report),flush=True)
