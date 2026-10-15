"""Author an isolated standing/crouching transition pair; preserve previous clips/assets.
Native control action -> independent generated edit source -> 164-bone bake.
"""
import bpy, pathlib, json, math, hashlib
from mathutils import Matrix, Vector
ROOT=pathlib.Path(__file__).resolve().parents[1]
SOURCE=ROOT/'source/buddy_v2.animation-authoring.generated.blend'
if bpy.app.version[:3]!=(4,5,4):raise RuntimeError('Blender 4.5.4 required')
bpy.ops.wm.open_mainfile(filepath=str(SOURCE));a=next(o for o in bpy.data.objects if o.type=='ARMATURE')
if a.mode!='OBJECT':bpy.context.view_layer.objects.active=a;bpy.ops.object.mode_set(mode='OBJECT')
a.animation_data.action=None
names=[b.name for b in a.data.bones if b.use_deform]
if len(names)!=164:raise RuntimeError('Expected original 164 deform bones')
rest={n:a.data.bones[n].matrix_local.copy() for n in names}
controls={p.name:p.matrix_basis.copy() for p in a.pose.bones if p.name.startswith('CTRL_')}
base_pelvis=a.pose.bones['CTRL_FK_pelvis'].matrix.copy()
base_root=a.pose.bones['CTRL_FK_root'].matrix.copy()
clip='stand_crouch_cycle';last=96;poses=[]
base_spine=a.pose.bones['CTRL_FK_spine03'].matrix.copy()
base_targets={n:a.pose.bones[n].matrix.copy() for n in controls if n.startswith(('CTRL_hand_ik.','CTRL_elbow_pole.'))}
def update():a.update_tag();bpy.context.view_layer.update()
# Keep all limb targets at their ready reference. This action never lifts a foot;
# ankle-to-shin angle changes through native leg IK, not a shoe-sinking pitch.
a['Body_FK']=1.;a['Limb_IK']=1.
for side in ('L','R'):
 for prop in ('Ankle_pitch','Ankle_bank'):a.pose.bones['CTRL_foot_ik.'+side][prop]=0.
 for digit in range(1,6):
  for role in ('Curl','Splay'):a.pose.bones['CTRL_FK_wrist.'+side][f'{role}_{digit}']=0.
# A fixed 1.5 mm root offset places the actual 2 mm source sole at 0.5 mm.
# It is constant across this clip, not a per-frame floor/floating actor fix.
control_action=bpy.data.actions.new('EDIT_'+clip);a.animation_data_create();a.animation_data.action=control_action
for frame in range(last+1):
 bpy.context.scene.frame_set(frame)
 for n,m in controls.items():a.pose.bones[n].matrix_basis=m
 a.pose.bones['CTRL_FK_root'].matrix=Matrix.Translation((0,0,-.0015))@base_root;update()
 u=frame/48 if frame<=48 else (96-frame)/48
 # Quintic ease gives zero velocity and acceleration at both join endpoints.
 q=u*u*u*(10+u*(-15+6*u));drop=.28*q;back=.12*q
 translation=Matrix.Translation((0,back,-drop-.0015))
 a.pose.bones['CTRL_FK_pelvis'].matrix=translation@base_pelvis;update()
 pivot=base_spine.translation
 upper=translation@Matrix.Translation(pivot)@Matrix.Rotation(math.radians(16)*q,4,'X')@Matrix.Translation(-pivot)
 a.pose.bones['CTRL_FK_spine03'].matrix=upper@base_spine;update()
 for n,m in base_targets.items():a.pose.bones[n].matrix=upper@m
 update()
 poses.append({n:a.pose.bones[n].matrix.copy() for n in names})
 for n in controls:
  p=a.pose.bones[n];p.rotation_mode='QUATERNION'
  for prop in ('location','rotation_quaternion','scale'):p.keyframe_insert(data_path=prop,frame=frame,group=n)
for fc in control_action.fcurves:
 for key in fc.keyframe_points:key.interpolation='LINEAR'
control_action.use_fake_user=True;bpy.context.scene.render.fps=24
bpy.context.scene.frame_start=0;bpy.context.scene.frame_end=last
bpy.context.scene.frame_set(0);update()
edit_path=ROOT/'source/stand_crouch.authoring.generated.blend'
bpy.ops.wm.save_as_mainfile(filepath=str(edit_path),compress=True)
# Original source is untouched; this second generated file contains only this bake.
a['Body_FK']=0.;a['Limb_IK']=0.;update();a.animation_data_clear()
# The native editable source above retains all drivers/constraints.
# The separate bake has one writer: remove constraints before creating curves;
# animation_data_clear removes drivers and must not leave frozen FK influences.
for pb in a.pose.bones:
 for constraint in list(pb.constraints):pb.constraints.remove(constraint)
for action in list(bpy.data.actions):bpy.data.actions.remove(action)
a.animation_data_create();errors=[]
for clip,offset in [('stand_to_crouch',0),('crouch_to_stand',48)]:
 action=bpy.data.actions.new(clip);a.animation_data.action=action
 for frame in range(49):
  pose=poses[frame+offset];bpy.context.scene.frame_set(frame)
  for n in names:
   b=a.data.bones[n];kwargs={}
   if b.parent:kwargs={'parent_matrix':pose[b.parent.name],'parent_matrix_local':b.parent.matrix_local}
   pb=a.pose.bones[n];pb.rotation_mode='QUATERNION';pb.matrix_basis=b.convert_local_to_pose(pose[n],b.matrix_local,invert=True,**kwargs)
   for prop in ('location','rotation_quaternion','scale'):pb.keyframe_insert(data_path=prop,frame=frame,group=n)
  update();errors.append(max(abs(a.pose.bones[n].matrix[i][j]-pose[n][i][j]) for n in names for i in range(4) for j in range(4)))
 for fc in action.fcurves:
  for key in fc.keyframe_points:key.interpolation='LINEAR'
 action.use_fake_user=True
if max(errors)>5e-5:raise RuntimeError('Control/deform bake diverges: '+str(max(errors)))
bpy.context.scene.frame_end=48
rest_error=max(abs(rest[n][i][j]-a.data.bones[n].matrix_local[i][j]) for n in names for i in range(4) for j in range(4))
if rest_error>1e-6:raise RuntimeError('Rest contract changed')
a.animation_data.action=bpy.data.actions['stand_to_crouch'];bpy.context.scene.frame_set(0);update()
output=ROOT/'source/stand_crouch.generated.blend';bpy.ops.wm.save_as_mainfile(filepath=str(output),compress=True)
bpy.ops.object.select_all(action='DESELECT');a.select_set(True)
for n in ('Skin_HeadNeck','Combat_Shirt','Combat_Trousers','Articulated_Gloves','Equipment_BoneBound'):bpy.data.objects[n].select_set(True)
bpy.context.view_layer.objects.active=a
runtime=ROOT/'runtime/stand_crouch.glb'
bpy.ops.export_scene.gltf(filepath=str(runtime),export_format='GLB',use_selection=True,export_yup=True,export_skins=True,export_animations=True,export_def_bones=True,export_animation_mode='ACTIONS',export_optimize_animation_size=True)
report={'clips':['stand_to_crouch','crouch_to_stand'],'frames_per_clip':49,'duration_s_per_clip':2.0,'deform_bones':len(names),'rest_matrix_error':rest_error,'maximum_bake_matrix_error':max(errors),'source_sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),'edit_source_sha256':hashlib.sha256(edit_path.read_bytes()).hexdigest(),'baked_source_sha256':hashlib.sha256(output.read_bytes()).hexdigest(),'runtime_glb_sha256':hashlib.sha256(runtime.read_bytes()).hexdigest(),'scope':'Isolated planted standing/crouching pair; not production state logic, gait or kneeling'}
(ROOT/'diagnostics/stand_crouch_bake.json').write_text(json.dumps(report,indent=2)+'\n');print('STAND_CROUCH_BAKE_DONE',json.dumps(report),flush=True)
