#!/usr/bin/env python3
"""Cold isolated stage-one FPS rig/optical axis acceptance; no production autoload.
The graphical shader/GIF audit is separate; this runner never labels it passed.
"""
import argparse,pathlib,shutil,json,os,subprocess,re,hashlib,sys
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|^ERROR:',re.M)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--project',type=pathlib.Path,default=pathlib.Path('.'));p.add_argument('--godot',required=True);p.add_argument('--output',type=pathlib.Path,required=True);a=p.parse_args();src=a.project.resolve();out=a.output.resolve()
 if out.is_relative_to(src) or out.exists():p.error('use a fresh output outside project')
 out.mkdir(parents=True);isol=out/'isolated';isol.mkdir();inputs={}
 for folder,suffixes in [('assets/models/weapons/realism_v1/ak',('.gltf','.json')),('assets/fps/ak',('.gltf','.json','.import')),('scripts/fps/ak',('.gd','.gdshader')),('tests',('.gd','.tscn'))]:
  for source in (src/folder).glob('*'):
   if source.is_file() and source.name.endswith(suffixes) and (source.suffix!='.import' or source.name.endswith('.gltf.import')) and (folder!='tests' or source.stem.startswith('verify_fps_ak')):
    rel=source.relative_to(src);target=isol/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target);inputs[rel.as_posix()]=hashlib.sha256(source.read_bytes()).hexdigest()
 for rel in ['scripts/weapons/labs/realistic_weapon_asset.gd','scripts/characters/ak_integration/ak_contact_ik.gd']:
  source=src/rel;target=isol/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target);inputs[rel]=hashlib.sha256(source.read_bytes()).hexdigest()
 (isol/'project.godot').write_text('config_version=5\n[application]\nconfig/name="FPS AK cold acceptance"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 version=subprocess.check_output([a.godot,'--version'],text=True,timeout=15).strip()
 if version!='4.7.2.stable.official.ed1daf0bf':p.error('pinned official Godot4.7.2 required')
 report={'engine':version,'scope':'cold isolated baked rig/contact and CPU optical axis only; no graphical shader/production acceptance','input_sha256':inputs,'runs':[]};env=os.environ.copy();env.update(CQB_FPS_REPORT=str(out/'behavior.json'),XDG_DATA_HOME=str(out/'user'),GODOT_SILENCE_ROOT_WARNING='1')
 for name,args in [('import',['--editor','--import','--quit']),('behavior',['res://tests/verify_fps_ak.tscn'])]:
  command=[a.godot,'--headless','--audio-driver','Dummy','--path',str(isol)]+args;log=out/(name+'.log')
  try:
   with log.open('wb') as f:code=subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,env=env,timeout=180).returncode
  except subprocess.TimeoutExpired:code=124
  text=log.read_text(errors='replace');result={'name':name,'exit':code,'errors':len(ERROR.findall(text)),'warnings':len(re.findall(r'^WARNING:',text,re.M)),'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest(),'passed':code==0 and not ERROR.search(text)}
  if name=='behavior':
   lines=re.findall(r'^FPS_AK_DONE (.+)$',text,re.M)
   try:payload=json.loads(lines[0]) if len(lines)==1 else {};result['passed'] &= payload.get('failed',1)==0 and payload.get('checks',0)>=80969 and not payload.get('solver_failures',['missing']);result['checks']=payload.get('checks',0)
   except ValueError:result['passed']=False
  report['runs'].append(result)
  if not result['passed']:break
 report['passed']=len(report['runs'])==2 and all(x['passed'] for x in report['runs']);(out/'summary.json').write_text(json.dumps(report,indent=2));print(json.dumps({k:v for k,v in report.items() if k!='input_sha256'}));return int(not report['passed'])
if __name__=='__main__':sys.exit(main())
