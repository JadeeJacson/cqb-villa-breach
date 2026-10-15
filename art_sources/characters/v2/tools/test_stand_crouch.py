"""Reopen native and baked transitions; evaluate real footwear and body paths."""
import bpy,pathlib,sys,json,math,hashlib
from mathutils import Matrix
ROOT=pathlib.Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'tools'))
from foot_contact_contract import sample
if bpy.app.version[:3]!=(4,5,4):raise RuntimeError('Blender4.5.4 required')
checks=[]
def check(n,v,x=None):checks.append({'label':n,'passed':bool(v),'measurement':x})
def arm():return next(o for o in bpy.data.objects if o.type=='ARMATURE')
def update(a,f):bpy.context.scene.frame_set(int(f),subframe=f%1);a.update_tag();bpy.context.view_layer.update()
def matrices(a):return {b.name:a.pose.bones[b.name].matrix.copy() for b in a.data.bones if b.use_deform}
def qdist(a,b):
 q=a.to_quaternion().normalized();r=b.to_quaternion().normalized();ch=min(sum((x-y)**2 for x,y in zip(q,r)),sum((x+y)**2 for x,y in zip(q,r)))**.5
 return 4*math.asin(min(1,ch/2))
frames=[i/2 for i in range(193)]
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/buddy_v2.animation-authoring.generated.blend'));a=arm();rest={b.name:b.matrix_local.copy() for b in a.data.bones if b.use_deform};drivers=len(a.animation_data.drivers)
source=ROOT/'source/stand_crouch.authoring.generated.blend';bpy.ops.wm.open_mainfile(filepath=str(source));a=arm();a['Body_FK']=1.;a['Limb_IK']=1.;a.animation_data.action=bpy.data.actions['EDIT_stand_crouch_cycle']
check('native drivers preserved',len(a.animation_data.drivers)==drivers,drivers);check('four native IK',sum(c.type=='IK' for p in a.pose.bones for c in p.constraints)==4);check('no frame callbacks',not bpy.app.handlers.frame_change_post)
check('164 deform rest preserved',len(rest)==164 and max(abs(rest[n][i][j]-a.data.bones[n].matrix_local[i][j]) for n in rest for i in range(4) for j in range(4))<1e-6)
native_contact=sample(a,frames);check('native actual footwear contact',not native_contact['failures'],native_contact['metrics']);native=[]
for f in frames:update(a,f);native.append(matrices(a))
a['Body_FK']=0.;a['Limb_IK']=0.;a.animation_data.action=bpy.data.actions['ready_idle'];update(a,1);recovered=matrices(a)
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/buddy_v2.generated.blend'));a=arm();a.animation_data.action=bpy.data.actions['ready_idle'];update(a,1);original=matrices(a)
restore_error=max(abs(recovered[n][i][j]-original[n][i][j]) for n in rest for i in range(4) for j in range(4));check('original playback both gates off preserved',restore_error<1e-5,restore_error)
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/stand_crouch.generated.blend'));a=arm();snap=[];reports={};body_rows=[];max_hand_step=0.;max_bone_step=0.;prev=None
for name,offset in [('stand_to_crouch',0),('crouch_to_stand',48)]:
 a.animation_data.action=bpy.data.actions[name];rep=sample(a,[i/2 for i in range(97)]);reports[name]=rep;check(name+' actual shoe surfaces',not rep['failures'],rep['metrics'])
 for i in range(97):
  f=i/2;update(a,f);m=matrices(a);snap.append((name,f,m))
  knees={}
  for s in ('L','R'):
   hip=a.pose.bones['upperleg01.'+s].head;knee=a.pose.bones['lowerleg01.'+s].head;ankle=a.pose.bones['foot.'+s].head
   knees[s]={'bend_degrees':math.degrees((knee-hip).angle(ankle-knee)),'height_m':knee.z}
  if prev:
   max_hand_step=max(max_hand_step,max((m['wrist.'+s].translation-prev['wrist.'+s].translation).length for s in ('L','R')))
   max_bone_step=max(max_bone_step,max((m[n].translation-prev[n].translation).length for n in rest))
  body_rows.append({'clip':name,'frame':f,'pelvis':list(m['pelvis'].translation),'wrists':{s:list(m['wrist.'+s].translation) for s in ('L','R')},'knees':knees});prev=m
start=snap[0][2];bottom=snap[96][2];end=snap[-1][2]
drop=start['pelvis'].translation.z-bottom['pelvis'].translation.z;check('pelvis drop 25-32cm',.25<=drop<=.32,drop)
check('both low knees flex45-130deg',all(45<=body_rows[96]['knees'][s]['bend_degrees']<=130 for s in ('L','R')),body_rows[96]['knees'])
check('knees above ground',min(v['height_m'] for x in body_rows for v in x['knees'].values())>.15)
check('actual wrists continuous <=30mm/half-frame',max_hand_step<=.03,max_hand_step);check('all bonepoints continuous <=30mm/half-frame',max_bone_step<=.03,max_bone_step)
joins=[]
for label,x,y in [('crouch join',bottom,snap[97][2]),('standing loop join',start,end)]:
 pos=max((x[n].translation-y[n].translation).length for n in rest);angle=max(qdist(x[n],y[n]) for n in rest);joins.append({'label':label,'max_position_m':pos,'max_angle_rad':angle});check(label,pos<=.0001 and angle<=.0001,joins[-1])
errors=[]
for name,f,m in snap:
 offset=0 if name=='stand_to_crouch' else 96
 ref=native[int(f*2)+offset];errors.append(max(abs(m[n][i][j]-ref[n][i][j]) for n in rest for i in range(4) for j in range(4)))
integer_error=max(e for (_,f,_),e in zip(snap,errors) if f%1==0)
# Each clip has97 samples: parity of the second clip starts odd in a concatenation.
check('integer baked matches native',integer_error<5e-5,integer_error)
# Real world-space deformation adversaries, same fixed original thresholds.
a.animation_data.action=bpy.data.actions['stand_to_crouch']
def penetrate(a,f):a.pose.bones['root'].matrix=Matrix.Translation((0,0,-.01))@a.pose.bones['root'].matrix;a.update_tag();bpy.context.view_layer.update()
def slide(a,f):
 if f>=24:a.pose.bones['root'].matrix=Matrix.Translation((.01,0,0))@a.pose.bones['root'].matrix;a.update_tag();bpy.context.view_layer.update()
negative={n:sample(a,[0,12,24,36,48],fn) for n,fn in [('penetrate',penetrate),('slide',slide)]}
check('penetration adversary rejected','minimum_footwear_height_m' in negative['penetrate']['failures']);check('slide adversary rejected','maximum_support_horizontal_drift_m' in negative['slide']['failures'])
result={'checks':len(checks),'failures':sum(not x['passed'] for x in checks),'results':checks,'native_source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'native_contact':native_contact,'baked_contact':reports,'body_rows':body_rows,'max_half_frame_native_bake_matrix_component_error':max(errors),'negative_fixtures':negative}
(ROOT/'diagnostics/stand_crouch_test.json').write_text(json.dumps(result,indent=2)+'\n');print('STAND_CROUCH_TEST_DONE',json.dumps({k:v for k,v in result.items() if k in ('checks','failures','results','max_half_frame_native_bake_matrix_component_error')}),flush=True)
if result['failures']:raise RuntimeError('Stand crouch gate failed')
