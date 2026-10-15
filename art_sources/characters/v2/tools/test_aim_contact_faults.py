"""Verify explicit aim-gate fault classification, even on an unaccepted candidate.
A negative fixture pass never grants the original source acceptance.
"""
import argparse, hashlib, json, pathlib, subprocess, tempfile
p=argparse.ArgumentParser();p.add_argument('--blender',required=True);p.add_argument('--source',type=pathlib.Path,required=True);p.add_argument('--evidence',type=pathlib.Path,required=True);args=p.parse_args();args.evidence.mkdir(parents=True,exist_ok=True)
gate=pathlib.Path(__file__).with_name('test_aim_contact.py');results=[]
for kind in ['missing_axis','missing_aim','displaced_pupil']:
 with tempfile.TemporaryDirectory(prefix='cqb-aim-negative-') as temporary:
  source=pathlib.Path(temporary)/'fault.generated.blend';report=args.evidence/(kind+'.json')
  expression="import bpy; bpy.ops.wm.open_mainfile(filepath="+repr(str(args.source.resolve()))+"); "
  if kind=='missing_axis':expression+="del bpy.data.objects['TrainingRifle']['optic_axis_bind']; "
  elif kind=='missing_aim':expression+="bpy.data.actions.remove(bpy.data.actions['aim_idle']); "
  else:
   expression+="g=bpy.data.objects['Equipment_BoneBound']; group=g.vertex_groups['eye.R'].index; ids={i for f in g.data.polygons if g.data.materials[f.material_index].name=='Eye_Pupil' for i in f.vertices if any(w.group==group and w.weight>.95 for w in g.data.vertices[i].groups)}; [setattr(g.data.vertices[i].co,'x',g.data.vertices[i].co.x+.025) for i in ids]; "
  expression+='bpy.ops.wm.save_as_mainfile(filepath='+repr(str(source))+',compress=True)'
  creation=subprocess.run([args.blender,'-b','--python-exit-code','1','--python-expr',expression],capture_output=True,text=True,timeout=120)
  (args.evidence/(kind+'-creation.log')).write_text(creation.stdout+'\n'+creation.stderr)
  if creation.returncode:raise SystemExit('Fault fixture creation failed: '+kind)
  execution=subprocess.run([args.blender,'-b','--python-exit-code','1','--python',str(gate),'--','--source',str(source),'--report',str(report)],capture_output=True,text=True,timeout=180)
  text=execution.stdout+'\n'+execution.stderr;(args.evidence/(kind+'-gate.log')).write_text(text)
  if kind=='missing_axis':specific='Missing optic bind axis' in text
  elif kind=='missing_aim':specific='KeyError:' in text and 'aim_idle' in text
  else:
   data=json.loads(report.read_text()) if report.exists() else {};records=data.get('records',[])
   specific=len(records)==97 and all('pupil outside optic centerline by >3mm' in r['reasons'] for r in records)
  okay=execution.returncode!=0 and specific
  results.append({'fixture':kind,'expected_specific_rejection':okay,'exit_code':execution.returncode})
  if not okay:raise SystemExit('Fault not specifically rejected: '+kind)
result={'source_sha256':hashlib.sha256(args.source.read_bytes()).hexdigest(),'negative_fixtures':results,'original_source_acceptance':False,'scope':'Fault classification only; original shoulder/visual acceptance must be independently passed'}
(args.evidence/'result.json').write_text(json.dumps(result,indent=2)+'\n');print('AIM_CONTACT_FAULTS_DONE',json.dumps(result))
