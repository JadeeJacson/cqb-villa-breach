"""Reopen native control source and separate bake; compare actual deformation.
Also reject a stripped-driver editor source and check the untouched rest contract.
"""
import bpy, pathlib,sys,json,hashlib
ROOT=pathlib.Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'tools'))
from foot_contact_contract import sample
checks=[]
def check(label,value,measurement=None):checks.append({'label':label,'passed':bool(value),'measurement':measurement})
def arm():return next(o for o in bpy.data.objects if o.type=='ARMATURE')
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/buddy_v2.animation-authoring.generated.blend'));a=arm()
rest={b.name:b.matrix_local.copy() for b in a.data.bones if b.use_deform};driver_count=len(a.animation_data.drivers)
source=ROOT/'source/foot_contact.authoring.generated.blend';bpy.ops.wm.open_mainfile(filepath=str(source));a=arm()
check('native control drivers preserved',len(a.animation_data.drivers)==driver_count,{'before':driver_count,'after':len(a.animation_data.drivers)})
check('four IK chains retained',sum(c.type=='IK' for p in a.pose.bones for c in p.constraints)==4)
check('no frame callback',not bpy.app.handlers.frame_change_post)
check('164 deform rest matrices unchanged',max(abs(rest[n][i][j]-a.data.bones[n].matrix_local[i][j]) for n in rest for i in range(4) for j in range(4))<1e-6)
a.animation_data.action=bpy.data.actions['EDIT_standing_weight_shift'];a['Body_FK']=1.;a['Limb_IK']=1.
report=sample(a,[i/2 for i in range(193)]);check('native evaluated shoe contact',not report['failures'],report['metrics'])
frames=[i/2 for i in range(193)];snap=[]
for f in frames:
 bpy.context.scene.frame_set(int(f),subframe=f%1);a.update_tag();bpy.context.view_layer.update();snap.append({n:a.pose.bones[n].matrix.copy() for n in rest})
# Both gates off, original action: authoring additions must not change playback.
a['Body_FK']=0.;a['Limb_IK']=0.;a.animation_data.action=bpy.data.actions['ready_idle'];bpy.context.scene.frame_set(1);a.update_tag();bpy.context.view_layer.update();recovered={n:a.pose.bones[n].matrix.copy() for n in rest}
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/buddy_v2.generated.blend'));a=arm();a.animation_data.action=bpy.data.actions['ready_idle'];bpy.context.scene.frame_set(1);bpy.context.view_layer.update()
restore_error=max(abs(recovered[n][i][j]-a.pose.bones[n].matrix[i][j]) for n in rest for i in range(4) for j in range(4));check('both gates off restore original ready playback',restore_error<1e-5,restore_error)
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'source/foot_contact.generated.blend'));a=arm();a.animation_data.action=bpy.data.actions['standing_weight_shift'];errors=[]
for f,pose in zip(frames,snap):
 bpy.context.scene.frame_set(int(f),subframe=f%1);bpy.context.view_layer.update();errors.append(max(abs(a.pose.bones[n].matrix[i][j]-pose[n][i][j]) for n in rest for i in range(4) for j in range(4)))
# Native IK and linear baked interpolation differ slightly between keys;
# independently gate matrix components (translation metres, rotation unitless),
# not a claimed 0.5 mm skinned-surface bound or exact key identity.
check('integer bake matches native',max(errors[::2])<5e-5,max(errors[::2]))
check('half-frame native/bake continuity',max(errors)<.0005,max(errors))
result={'checks':len(checks),'failures':sum(not c['passed'] for c in checks),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'results':checks,'native_contact':report}
(ROOT/'diagnostics/foot_contact_native.json').write_text(json.dumps(result,indent=2)+'\n');print('FOOT_CONTACT_NATIVE_DONE',json.dumps({'checks':result['checks'],'failures':result['failures'],'results':checks}),flush=True)
if result['failures']:raise RuntimeError('Native source gate failed')
