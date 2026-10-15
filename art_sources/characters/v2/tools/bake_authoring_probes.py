"""Bake three authoring exercises to deform bones, not finished reload/gameplay."""
import bpy,pathlib,json,math,hashlib
from mathutils import Matrix,Vector,Quaternion
ROOT=pathlib.Path(__file__).resolve().parents[1];SOURCE=ROOT/'source/buddy_v2.animation-authoring.generated.blend'
bpy.ops.wm.open_mainfile(filepath=str(SOURCE));a=next(o for o in bpy.data.objects if o.type=='ARMATURE')
if a.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
a.animation_data.action=None
names=[b.name for b in a.data.bones if b.use_deform];controls={p.name:p.matrix_basis.copy() for p in a.pose.bones if p.name.startswith('CTRL_')}
frames=49;clips=['authoring_hand_probe','authoring_reach_probe','authoring_body_foot_probe'];snapshots={};seams=[]
def update():a.update_tag();bpy.context.view_layer.update()
def reset():
 a['Body_FK']=1.;a['Limb_IK']=1.
 for n,m in controls.items():a.pose.bones[n].matrix_basis=m
 for side in ['L','R']:
  for digit in range(1,6):
   for role in ['Curl','Splay']:a.pose.bones['CTRL_FK_wrist.'+side][f'{role}_{digit}']=0.
  for prop in ['Ankle_pitch','Ankle_bank']:a.pose.bones['CTRL_foot_ik.'+side][prop]=0.
 update()
for clip in clips:
 poses=[]
 for frame in range(frames):
  bpy.context.scene.frame_set(frame+1);reset();amount=.5-.5*math.cos(math.tau*frame/(frames-1))
  if clip=='authoring_hand_probe':
   for side in ['L','R']:
    palm=a.pose.bones['CTRL_FK_wrist.'+side]
    for digit in range(1,6):
     palm[f'Curl_{digit}']=(.8 if digit==2 and side=='R' else -.8)*amount;palm[f'Splay_{digit}']=.6*amount
    p=a.pose.bones['CTRL_hand_ik.'+side];p.matrix=Matrix.Translation(p.matrix.translation)@Quaternion((0,1,0),(.18 if side=='L' else -.18)*amount).to_matrix().to_4x4()@p.matrix.to_3x3().to_4x4()
  elif clip=='authoring_reach_probe':
   p=a.pose.bones['CTRL_hand_ik.L'];p.matrix=Matrix.Translation(Vector((.05,.10,-.20))*amount)@p.matrix
   for digit in range(1,6):a.pose.bones['CTRL_FK_wrist.L'][f'Curl_{digit}']=-.7*amount
  else:
   p=a.pose.bones['CTRL_FK_pelvis'];p.matrix=Matrix.Translation(Vector((0,0,-.035))*amount)@p.matrix
   p=a.pose.bones['CTRL_FK_spine01'];p.rotation_quaternion=p.rotation_quaternion@Quaternion((0,1,0),.12*amount)
   for side in ['L','R']:
    a.pose.bones['CTRL_foot_ik.'+side]['Ankle_pitch']=15*amount;a.pose.bones['CTRL_foot_ik.'+side]['Ankle_bank']=(5 if side=='L' else -5)*amount
    p=a.pose.bones['CTRL_FK_toe3-1.'+side];p.rotation_quaternion=p.rotation_quaternion@Quaternion((1,0,0),.25*amount)
  update();poses.append({n:a.pose.bones[n].matrix.copy() for n in names})
  for side in ['L','R']:
   for upper,lower,end in [('upperarm','lowerarm','wrist'),('upperleg','lowerleg','foot')]:
    joint=(a.pose.bones[lower+'02.'+side].tail-a.pose.bones[end+'.'+side].head).length;seams.append(joint)
 snapshots[clip]=poses
if max(seams)>.006:raise RuntimeError('Probe limb chain disconnects by '+str(max(seams)))
# Original source is already saved. This independent generated baking source
# contains only the exercises; old production clips are not replaced.
a['Body_FK']=0.;a['Limb_IK']=0.;update();a.animation_data_clear()
for action in list(bpy.data.actions):bpy.data.actions.remove(action)
errors=[];bpy.context.scene.render.fps=24
for clip,poses in snapshots.items():
 action=bpy.data.actions.new(clip);a.animation_data_create();a.animation_data.action=action
 for frame,pose in enumerate(poses,1):
  bpy.context.scene.frame_set(frame)
  for n in names:
   bone=a.data.bones[n];kwargs={}
   if bone.parent:kwargs={'parent_matrix':pose[bone.parent.name],'parent_matrix_local':bone.parent.matrix_local}
   pb=a.pose.bones[n];pb.rotation_mode='QUATERNION';pb.matrix_basis=bone.convert_local_to_pose(pose[n],bone.matrix_local,invert=True,**kwargs)
   for prop in ['location','rotation_quaternion','scale']:pb.keyframe_insert(data_path=prop,frame=frame,group=n)
  update();errors.append(max(abs(a.pose.bones[n].matrix[i][j]-pose[n][i][j]) for n in names for i in range(4) for j in range(4)))
 action.use_fake_user=True
if max(errors)>5e-5:raise RuntimeError('Deform bake diverges from controls: '+str(max(errors)))
a.animation_data.action=bpy.data.actions[clips[0]];bpy.context.scene.frame_set(1);bpy.context.scene.frame_start=1;bpy.context.scene.frame_end=frames
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'source/authoring_probes.generated.blend'),compress=True)
bpy.ops.object.select_all(action='DESELECT');a.select_set(True)
for name in ['Skin_HeadNeck','Combat_Shirt','Combat_Trousers','Articulated_Gloves','Equipment_BoneBound']:bpy.data.objects[name].select_set(True)
bpy.context.view_layer.objects.active=a
bpy.ops.export_scene.gltf(filepath=str(ROOT/'runtime/authoring_probes.glb'),export_format='GLB',use_selection=True,export_yup=True,export_skins=True,export_animations=True,export_def_bones=True,export_animation_mode='ACTIONS',export_optimize_animation_size=True)
report={'source_sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),'clips':clips,'samples':frames*len(clips),'maximum_bake_matrix_error':max(errors),'maximum_limb_endpoint_seam_m':max(seams),'deform_bones':164,'runtime_glb_sha256':hashlib.sha256((ROOT/'runtime/authoring_probes.glb').read_bytes()).hexdigest(),'scope':'Authoring motion/skin exercises, not reload timing, events, ammo or ground-contact acceptance'}
(ROOT/'diagnostics/authoring_bake_report.json').write_text(json.dumps(report,indent=2)+'\n');print('AUTHORING_BAKE_DONE',json.dumps(report),flush=True)
