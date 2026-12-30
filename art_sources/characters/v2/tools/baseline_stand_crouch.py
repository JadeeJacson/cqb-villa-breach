import bpy,sys,pathlib,json,hashlib
r=pathlib.Path(__file__).resolve().parents[4];sys.path.insert(0,str(r/'art_sources/characters/v2/tools'))
from foot_contact_contract import sample
p=r/'art_sources/characters/v2/source/buddy_v2.animation-authoring.generated.blend';bpy.ops.wm.open_mainfile(filepath=str(p));a=next(o for o in bpy.data.objects if o.type=='ARMATURE');a['Body_FK']=0.;a['Limb_IK']=0.
report={'source_sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'existing_transition':'absent: original ready/crouch are independent loops, not authored transition','clips':{}}
for name in ['ready_idle','crouch_ready']:
 a.animation_data.action=bpy.data.actions[name];report['clips'][name]=sample(a,[i/2 for i in range(49)])
report['ready_to_crouch_pelvis_delta_m']=[report['clips']['crouch_ready']['rows'][0]['pelvis'][i]-report['clips']['ready_idle']['rows'][0]['pelvis'][i] for i in range(3)]
(r/'docs/qa/character-v2-stand-crouch/reports/baseline.json').write_text(json.dumps(report,indent=2)+'\n')
print('STAND_CROUCH_BASELINE_DONE',json.dumps({'delta':report['ready_to_crouch_pelvis_delta_m'],'clips':{k:{'failures':v['failures'],'metrics':v['metrics']} for k,v in report['clips'].items()}}),flush=True)
