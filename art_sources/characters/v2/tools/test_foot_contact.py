"""Reopen baked source; evaluate real shoes. Baseline is expected to fail.
--baseline checks the previous body/ankle exercise without altering its source.
"""
import bpy, pathlib, sys, json, hashlib
ROOT=pathlib.Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'tools'))
from foot_contact_contract import sample
baseline='--baseline' in sys.argv
source=ROOT/'source'/('authoring_probes.generated.blend' if baseline else 'foot_contact.generated.blend')
if bpy.app.version[:3] != (4,5,4): raise RuntimeError('Blender 4.5.4 required')
bpy.ops.wm.open_mainfile(filepath=str(source));arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
clip='authoring_body_foot_probe' if baseline else 'standing_weight_shift'
arm.animation_data.action=bpy.data.actions[clip];arm['Body_FK']=0.;arm['Limb_IK']=0.
last=48 if baseline else 96
report=sample(arm,[i/2 for i in range(last*2+1)])
report.update({'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'clip':clip,
 'scope':'standing two-foot contact only; not gait, transitions or production integration'})
if not baseline:
 # Adversarial edits happen after frame evaluation, then evaluated geometry is
 # measured. Never perturb only a target or a report constant.
 from mathutils import Matrix
 def penetration(a,f):
  p=a.pose.bones['root'];p.matrix = Matrix.Translation((0,0,-.010)) @ p.matrix;a.update_tag();bpy.context.view_layer.update()
 def slide(a,f):
  if f>=48:
   p=a.pose.bones['root'];p.matrix = Matrix.Translation((.010,0,0)) @ p.matrix;a.update_tag();bpy.context.view_layer.update()
 negatives={}
 for name,fn in [('penetrating_root',penetration),('sliding_root',slide)]:
  negatives[name]=sample(arm,[0,24,48,72,96],fn)
 if 'minimum_footwear_height_m' not in negatives['penetrating_root']['failures']:report['failures'].append('penetration_negative_not_rejected')
 if 'maximum_support_horizontal_drift_m' not in negatives['sliding_root']['failures']:report['failures'].append('slide_negative_not_rejected')
 report['negative_fixtures']=negatives
report_path=ROOT/'diagnostics'/('foot_contact_baseline.json' if baseline else 'foot_contact_test.json')
report_path.write_text(json.dumps(report,indent=2)+'\n')
print('FOOT_CONTACT_BASELINE_DONE' if baseline else 'FOOT_CONTACT_TEST_DONE',json.dumps({k:v for k,v in report.items() if k not in ('rows','negative_fixtures')}),flush=True)
if not baseline and report['failures']:raise RuntimeError(str(report['failures']))
if baseline and not report['failures']:raise RuntimeError('Expected old exercise to fail contact gate')
