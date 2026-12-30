#!/usr/bin/env python3
"""Cold isolated FPS bake/contact + square-reflex CPU gates. Actual graphics separate.
Includes a real wrong-distance code mutant that must fail the frozen distance gate.
"""
import argparse,pathlib,shutil,json,os,subprocess,re,hashlib,sys
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|^ERROR:',re.M)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--project',type=pathlib.Path,default=pathlib.Path('.'));p.add_argument('--godot',required=True);p.add_argument('--output',type=pathlib.Path,required=True);a=p.parse_args();src=a.project.resolve();out=a.output.resolve()
 if out.is_relative_to(src) or out.exists():p.error('use a fresh output outside project')
 out.mkdir(parents=True);isol=out/'isolated';isol.mkdir();inputs={}
 groups=[('assets/models/weapons/realism_v1/ak',('.gltf','.json')),('assets/models/optics/square_reflex_v1',('.gltf','.json','.tscn')),('assets/fps/ak',('.gltf','.json','.gltf.import')),('scripts/fps/ak',('.gd','.gdshader')),('scripts/optics',('.gd','.gdshader')),('tests',('.gd','.tscn')),('scenes/labs',('.tscn',))]
 for folder,suffixes in groups:
  for source in (src/folder).rglob('*'):
   if source.is_file() and source.name.endswith(suffixes) and (folder!='tests' or source.stem.startswith('verify_fps_')) and (folder!='scenes/labs' or source.name=='fps_ak_reddot_lab.tscn'):
    rel=source.relative_to(src);target=isol/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target);inputs[rel.as_posix()]=hashlib.sha256(source.read_bytes()).hexdigest()
 for rel in ['scripts/weapons/labs/realistic_weapon_asset.gd','scripts/characters/ak_integration/ak_contact_ik.gd']:
  source=src/rel;target=isol/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target);inputs[rel]=hashlib.sha256(source.read_bytes()).hexdigest()
 (isol/'project.godot').write_text('config_version=5\n[application]\nconfig/name="FPS AK square close ADS cold acceptance"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
 if version!='4.7.2.stable.official.ed1daf0bf':p.error('pinned official Godot4.7.2 required')
 report={'engine':version,'scope':'cold isolated baked FPS/contact, square optical CPU, motion and near-plane only; graphical/production separate','input_sha256':inputs,'runs':[]};env=os.environ.copy();env.update(CQB_FPS_REPORT=str(out/'behavior.json'),CQB_FPS_SQUARE_REPORT=str(out/'square.json'),XDG_DATA_HOME=str(out/'user'))
 for name,args,marker in [('import',['--editor','--import','--quit'],None),('behavior',['res://tests/verify_fps_ak.tscn'],'FPS_AK_DONE'),('square',['--script','res://tests/verify_fps_square.gd'],'FPS_SQUARE_DONE')]:
  log=out/(name+'.log');command=[a.godot,'--headless','--audio-driver','Dummy','--path',str(isol)]+args
  try:
   with log.open('wb') as f:code=subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,env=env,timeout=180).returncode
  except subprocess.TimeoutExpired:code=124
  text=log.read_text(errors='replace');result={'name':name,'exit':code,'errors':len(ERROR.findall(text)),'warnings':len(re.findall(r'^WARNING:',text,re.M)),'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest(),'passed':code==0 and not ERROR.search(text)}
  if marker:
   lines=re.findall(r'^'+marker+r' (.+)$',text,re.M)
   try:payload=json.loads(lines[0]) if len(lines)==1 else {};result['passed'] &= payload.get('failed',1)==0 and payload.get('checks',0)>=(81127 if name=='behavior' else 1915) and not payload.get('solver_failures',['missing']);result['checks']=payload.get('checks',0)
   except ValueError:result['passed']=False
  report['runs'].append(result)
  if not result['passed']:break
 report['passed']=len(report['runs'])==3 and all(x['passed'] for x in report['runs'])
 if report['passed']:
  path=isol/'scripts/fps/ak/fps_ak_view.gd';original=path.read_text(encoding="utf-8");assert original.count('const TARGET_EYE_DISTANCE=0.127')==1
  log=out/'negative-distance.log'
  try:
   path.write_text(original.replace('const TARGET_EYE_DISTANCE=0.127','const TARGET_EYE_DISTANCE=0.150'))
   with log.open('wb') as f:code=subprocess.run([a.godot,'--headless','--audio-driver','Dummy','--path',str(isol),'--script','res://tests/verify_fps_square.gd'],stdout=f,stderr=subprocess.STDOUT,env=env,timeout=180).returncode
  finally:path.write_text(original)
  text=log.read_text(encoding="utf-8");lines=re.findall(r'^FPS_SQUARE_DONE (.+)$',text,re.M);payload=json.loads(lines[0]) if len(lines)==1 else {}
  rejected=code==1 and not ERROR.search(text) and payload.get('failed')==2 and all('frozen 127mm ADS distance' in f for f in payload.get('failures',[]))
  report['negative_distance']={'exit':code,'failed_checks':payload.get('failed'),'ads_eye_distances_m':payload.get('ads_eye_distances_m'),'rejected_for_expected_reason':rejected,'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest()}
  report['passed'] &= rejected
  assert hashlib.sha256(path.read_bytes()).hexdigest()==inputs['scripts/fps/ak/fps_ak_view.gd']
  # Restore the positive report, not the expected-failure mutation's payload.
  (out/'square.json').write_text(json.dumps(json.loads(re.search(r'^FPS_SQUARE_DONE (.+)$',(out/'square.log').read_text(encoding="utf-8"),re.M)[1]),indent=2))
 (out/'summary.json').write_text(json.dumps(report,indent=2));print(json.dumps({k:v for k,v in report.items() if k!='input_sha256'}));return int(not report['passed'])
if __name__=='__main__':sys.exit(main())
