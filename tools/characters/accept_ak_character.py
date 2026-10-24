#!/usr/bin/env python3
"""Cold isolated V2/AK contact gate; never labels the production game accepted."""
import argparse,hashlib,json,os,pathlib,re,shutil,subprocess,sys
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|^ERROR:',re.M)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--project',type=pathlib.Path,default=pathlib.Path('.'));p.add_argument('--output',type=pathlib.Path,required=True);p.add_argument('--geometry',action='store_true');a=p.parse_args()
 root=a.project.resolve();out=a.output.resolve()
 if out.is_relative_to(root):p.error('output must be outside source project')
 out.mkdir(parents=True,exist_ok=True);isol=out/'isolated'
 if isol.exists():p.error('use a fresh output; no cached acceptance')
 isol.mkdir();paths=[]
 for directory in ['assets/characters/v2/parts','assets/models/weapons/realism_v1/ak']:
  paths += [x.relative_to(root).as_posix() for x in (root/directory).glob('*.gltf')]
 paths += ['assets/characters/v2/manifest.json','assets/models/weapons/realism_v1/ak/interface.json','scripts/characters/v2/character_v2.gd','scripts/weapons/labs/realistic_weapon_asset.gd']
 paths += [x.relative_to(root).as_posix() for x in (root/'scripts/characters/ak_integration').glob('*.gd')]
 paths += ['tests/verify_ak_character.gd','tests/verify_ak_character.tscn','tests/probe_ak_integration.gd','tests/probe_ak_integration.tscn','scenes/labs/character_ak_integration_lab.tscn']
 inputs={}
 for rel in paths:
  src=root/rel;dst=isol/rel;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(src,dst);inputs[rel]=hashlib.sha256(src.read_bytes()).hexdigest()
 (isol/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Cold AK joint acceptance"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
 if version!='4.7.2.stable.official.ed1daf0bf':p.error('exact pinned official engine required')
 report={'engine':version,'scope':'cold isolated contact/action and inventory demo; no production autoload, full-game/Windows/CI acceptance','input_sha256':inputs,'runs':[]}
 def run(name,args,env=None,budget=180,expected=0):
  e=os.environ.copy();e.update(XDG_DATA_HOME=str(out/'user'/name),GODOT_SILENCE_ROOT_WARNING='1');e.update(env or {})
  log=out/(name+'.log');code=124
  with log.open('wb') as f:
   try:code=subprocess.run(args,stdout=f,stderr=subprocess.STDOUT,env=e,timeout=budget).returncode
   except subprocess.TimeoutExpired:pass
  text=log.read_text(errors='replace');result={'name':name,'exit':code,'errors':len(ERROR.findall(text)),'warnings':len(re.findall(r'^WARNING:',text,re.M)),'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest(),'passed':code==expected and not ERROR.search(text)}
  report['runs'].append(result);return result,text
 r,_=run('import',[a.godot,'--headless','--path',str(isol),'--editor','--import','--quit'])
 if r['passed']:
  r,text=run('behavior',[a.godot,'--headless','--path',str(isol),'res://tests/verify_ak_character.tscn'],{'CQB_AK_REPORT':str(out/'behavior.json')})
  matches=re.findall(r'^AK_CHARACTER_DONE (.+)$',text,re.M)
  try:
   payload=json.loads(matches[0]) if len(matches)==1 else {};r['passed'] &= payload.get('checks',0)>=4521 and payload.get('failed',1)==0;r['checks']=payload.get('checks',0)
  except ValueError:r['passed']=False
  if r['passed'] and a.geometry:
   r,text=run('motion',[a.godot,'--headless','--path',str(isol),'res://tests/probe_ak_integration.tscn'],{'CQB_AK_MOTION_REPORT':str(out/'motion.json')})
   r['passed'] &= text.count('AK_MOTION_EXPORT_DONE SOLVER_FAILURES 0')==1
   if r['passed']:
    script=root/'tools/characters/audit_ak_magazine_path.py'
    run('geometry',[sys.executable,str(script),str(isol),str(out/'motion.json'),str(out/'geometry.json')])
    rows=[];example=json.load(open(out/'motion.json'))['magazine_transforms'][0]
    for y in [.04,.08,.12]:row=dict(example);row['origin']=[0,y,-.12];rows.append(row)
    (out/'negative-poses.json').write_text(json.dumps({'magazine_transforms':rows}))
    r,_=run('geometry-negative',[sys.executable,str(script),str(isol),str(out/'negative-poses.json'),str(out/'geometry-negative.json')],expected=1)
    if (out/'geometry-negative.json').exists():r['passed'] &= bool(json.load(open(out/'geometry-negative.json'))['penetration_candidates'])
    else:r['passed']=False
 report['passed']=all(x['passed'] for x in report['runs']);(out/'summary.json').write_text(json.dumps(report,indent=2));print(json.dumps({'passed':report['passed'],'runs':report['runs']}));return int(not report['passed'])
if __name__=='__main__':sys.exit(main())
