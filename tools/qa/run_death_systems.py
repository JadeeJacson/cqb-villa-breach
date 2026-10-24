#!/usr/bin/env python3
"""Scoped standalone death systems suites, not the production all-game regression."""
from pathlib import Path
import argparse,json,os,re,subprocess,time
p=argparse.ArgumentParser();p.add_argument('--godot',default=os.environ.get('GODOT','godot'));p.add_argument('--project',type=Path,default=Path(__file__).resolve().parents[2]);p.add_argument('--out',type=Path,required=True);p.add_argument('--suites',help='Optional comma-separated scoped rerun; default all');a=p.parse_args();a.out.mkdir(parents=True,exist_ok=True)
suites=['verify_death_stress','verify_death_tuning','verify_death_feedback','verify_death_field','verify_death_impacts','verify_equipment_arms','verify_death_lifecycle','verify_death_environment','verify_self_contact_guard','verify_release_staging','verify_death_release','verify_death_bindings','verify_death_registry','verify_bone_hit_zones','verify_death_pose_track','verify_supported_hit_reaction','verify_death_showcase','verify_death_presenter','verify_death_bridge_integration','verify_aftermath','verify_arm_filters','verify_weapon_drop','verify_leg_clearance']
if a.suites:
 requested=a.suites.split(',')
 if any(s not in suites for s in requested):raise SystemExit('Unknown suite')
 suites=requested
results=[]
for suite in suites:
 start=time.monotonic();file=a.out/(suite+'.log')
 try:
  scene=a.project/'tests/ragdoll'/(suite+'.tscn')
  entry=['res://tests/ragdoll/'+suite+'.tscn'] if scene.exists() else ['--script','res://tests/ragdoll/'+suite+'.gd']
  with file.open('w') as f:r=subprocess.run([a.godot,'--headless','--path',str(a.project)]+entry,env=os.environ|{'GODOT_SILENCE_ROOT_WARNING':'1'},stdout=f,stderr=subprocess.STDOUT,timeout=180)
  text=file.read_text(encoding="utf-8");matches=re.findall(r'(\d+) checks / (\d+) failures',text) or re.findall(r'checks=(\d+) failures=(\d+)',text)
  passed=r.returncode==0 and bool(matches) and int(matches[-1][1])==0 and 'SCRIPT ERROR:' not in text and not re.search(r'^ERROR:',text,re.M)
  result={'suite':suite,'passed':passed,'exit':r.returncode,'checks':int(matches[-1][0]) if matches else None,'failures':int(matches[-1][1]) if matches else None,'seconds':round(time.monotonic()-start,2)}
 except subprocess.TimeoutExpired:result={'suite':suite,'passed':False,'timeout':True}
 results.append(result);print(json.dumps(result),flush=True)
summary={'scope':'death systems, isolated V2 laboratory','production_all_game':False,'results':results,'passed':all(x['passed'] for x in results)}
(a.out/'summary.json').write_text(json.dumps(summary,indent=2));raise SystemExit(0 if summary['passed'] else 1)
