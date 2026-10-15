"""Reopen native rig; move actual control/bone/weighted surfaces, not names."""
import bpy,json,pathlib,hashlib,math
from mathutils import Matrix,Vector,Quaternion
ROOT=pathlib.Path(__file__).resolve().parents[1];source=ROOT/'source/buddy_v2.animation-authoring.generated.blend'
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/buddy_v2.generated.blend'))
base=next(o for o in bpy.data.objects if o.type=='ARMATURE');base.animation_data.action=bpy.data.actions['ready_idle'];bpy.context.scene.frame_set(1);bpy.context.view_layer.update();base_rest={b.name:b.matrix_local.copy() for b in base.data.bones if b.use_deform};base_pose={n:base.pose.bones[n].matrix.copy() for n in base_rest}
bpy.ops.wm.open_mainfile(filepath=str(source));a=next(o for o in bpy.data.objects if o.type=='ARMATURE')
if a.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
checks=[]
def check(label,okay,measurement=None):checks.append({'label':label,'passed':bool(okay),'measurement':measurement})
def update():a.update_tag();bpy.context.view_layer.update()
def points(o,ids):
 e=o.evaluated_get(bpy.context.evaluated_depsgraph_get());m=e.to_mesh();p=[v.co.copy() for v in m.vertices] if ids is None else [m.vertices[i].co.copy() for i in ids];e.to_mesh_clear();return p
def ids_for(o,bone):
 subtree={b.name for b in a.data.bones if b.name==bone or any(p.name==bone for p in b.parent_recursive)};groups={g.index for g in o.vertex_groups if g.name in subtree}
 return [v.index for v in o.data.vertices if sum(g.weight for g in v.groups if g.group in groups)>.95]
def matrix_error(m,n):return max(abs(m[i][j]-n[i][j]) for i in range(4) for j in range(4))
a['Body_FK']=1.;a['Limb_IK']=0.;update()
check('164 original deform bones',sum(b.use_deform for b in a.data.bones)==164)
check('all deform rest matrices unchanged',max(matrix_error(a.data.bones[n].matrix_local,m) for n,m in base_rest.items())<1e-6)
check('four native IK chains remain',sum(c.type=='IK' for p in a.pose.bones for c in p.constraints)==4)
check('no Python frame callback',not bpy.app.handlers.frame_change_post)
for b in [b for b in a.data.bones if b.use_deform]:
 pb=a.pose.bones['CTRL_FK_'+b.name];saved=pb.matrix_basis.copy();before=a.pose.bones[b.name].matrix.to_quaternion();pb.rotation_quaternion=pb.rotation_quaternion@Quaternion(Vector((.8,.2,.3)).normalized(),math.radians(3));update()
 target=a.pose.bones[('MCH_digit_' if b.name.startswith('finger') else 'CTRL_FK_')+b.name].matrix
 actual=a.pose.bones[b.name].matrix
 check('FK actuates '+b.name,matrix_error(actual,target)<5e-5 and actual.to_quaternion().rotation_difference(before).angle>.03,matrix_error(actual,target))
 pb.matrix_basis=saved;update()
# All visible skin/cloth/shoes must follow root movement.
meshes=[bpy.data.objects[n] for n in ['Skin_HeadNeck','Combat_Shirt','Combat_Trousers','Articulated_Gloves','Equipment_BoneBound']]
root=a.pose.bones['CTRL_FK_root'];saved=root.matrix.copy();before=[points(o,None) for o in meshes];delta=Vector((0,0,.04));root.matrix=Matrix.Translation(delta)@saved;update()
for o,old in zip(meshes,before):
 new=points(o,None);error=max((v-u-delta).length for u,v in zip(old,new));check(o.name+' follows full body root',error<.003,{'vertices':len(old),'max_error_m':error})
root.matrix=saved;update()
for control,obj_name,angle in [('spine01','Combat_Shirt',10),('upperleg01.L','Combat_Trousers',15),('lowerarm02.L','Combat_Shirt',15)]:
 pb=a.pose.bones['CTRL_FK_'+control];saved=pb.matrix_basis.copy();o=bpy.data.objects[obj_name];before=points(o,None);pb.rotation_quaternion=pb.rotation_quaternion@Quaternion((0,1,0),math.radians(angle));update();after=points(o,None);moved=max((v-u).length for u,v in zip(before,after));check(control+' moves actual '+obj_name,moved>.003,moved);pb.matrix_basis=saved;update()
# Native IK hand targets must carry all finger surfaces, not leave FK fingers behind.
a['Limb_IK']=1.;update()
for side in ['L','R']:
 for limb,mesh,bone in [('hand','Articulated_Gloves','wrist.'+side),('foot','Equipment_BoneBound','foot.'+side)]:
  o=bpy.data.objects[mesh];ids=ids_for(o,bone);check(limb+'.'+side+' has weighted real surface',len(ids)>20,len(ids))
  if len(ids)<=20:continue
  p=a.pose.bones['CTRL_'+limb+'_ik.'+side];saved=p.matrix.copy();before=points(o,ids);d=Vector((.014,-.012,.016));p.matrix=Matrix.Translation(d)@saved;update();after=points(o,ids);error=max((v-u-d).length for u,v in zip(before,after));check(limb+'.'+side+' IK carries complete hand/foot skin',error<.003,error);p.matrix=saved;update()
 foot=a.pose.bones['CTRL_foot_ik.'+side];o=bpy.data.objects['Equipment_BoneBound'];ids=ids_for(o,'foot.'+side);before=points(o,ids);pose0=a.pose.bones['foot.'+side].matrix.copy();foot['Ankle_pitch']=20.;foot['Ankle_bank']=10.;update();transform=a.pose.bones['foot.'+side].matrix@pose0.inverted();after=points(o,ids);error=max((v-transform@u).length for u,v in zip(before,after));check('ankle.'+side+' moves actual shoe skin',error<.003 and transform.to_quaternion().angle>.1,error);foot['Ankle_pitch']=0.;foot['Ankle_bank']=0.;update()
 palm=a.pose.bones['CTRL_FK_wrist.'+side];o=bpy.data.objects['Articulated_Gloves']
 for digit in range(1,6):
  bone=f'finger{digit}-1.{side}';ids=ids_for(o,bone);before=points(o,ids);palm[f'Curl_{digit}']=.8;update();after=points(o,ids);moved=max(((v-u).length for u,v in zip(before,after)),default=0);check(f'{side} digit{digit} curl moves actual glove',len(ids)>5 and moved>.002,{'vertices':len(ids),'max_displacement_m':moved});palm[f'Curl_{digit}']=0.;update()
  before=points(o,ids);palm[f'Splay_{digit}']=.8;update();after=points(o,ids);moved=max(((v-u).length for u,v in zip(before,after)),default=0);check(f'{side} digit{digit} splay moves actual glove',len(ids)>5 and moved>.001,moved);palm[f'Splay_{digit}']=0.;update()
 # A boot should have a coherent forefoot bend, not five visible toe wiggles.
 a['Limb_IK']=0.;update();o=bpy.data.objects['Equipment_BoneBound'];group=o.vertex_groups.get('toe3-1.'+side);ids=[v.index for v in o.data.vertices if group and any(g.group==group.index and g.weight>.6 for g in v.groups)]
 check('shoe.'+side+' has forefoot weights',len(ids)>20,len(ids))
 if len(ids)>20:
  p=a.pose.bones['CTRL_FK_toe3-1.'+side];saved=p.matrix_basis.copy();before=points(o,ids);p.rotation_quaternion=p.rotation_quaternion@Quaternion((1,0,0),math.radians(20));update();after=points(o,ids);moved=max((v-u).length for u,v in zip(before,after));check('shoe.'+side+' real forefoot bends',moved>.004,moved);p.matrix_basis=saved;update()
 a['Limb_IK']=1.;update()
# Both gates off must recover original baked clip matrices exactly.
a['Limb_IK']=0.;a['Body_FK']=0.;update();a.animation_data.action=bpy.data.actions['ready_idle'];bpy.context.scene.frame_set(1);update()
restore_error=max(matrix_error(a.pose.bones[n].matrix,m) for n,m in base_pose.items())
check('both gates off restore original baked pose',restore_error<1e-5,restore_error)
report={'checks':len(checks),'failures':sum(not c['passed'] for c in checks),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'results':checks}
(ROOT/'diagnostics/animation_authoring_test.json').write_text(json.dumps(report,indent=2)+'\n')
for c in checks:
 if not c['passed']:print('ANIMATION_AUTHORING_FAIL',json.dumps(c))
print('ANIMATION_AUTHORING_TEST_DONE',json.dumps({'checks':report['checks'],'failures':report['failures']}),flush=True)
if report['failures']:raise SystemExit(1)
