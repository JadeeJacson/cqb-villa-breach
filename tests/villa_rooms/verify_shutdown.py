"""Repeat actual room routes; require clean process exit, not just GDScript counts.
Use an already imported full project or the explicit minimal fixture. No production edits.
Never replace an earlier run directory: failures and verbose logs are preserved.
"""
import argparse, hashlib, json, pathlib, subprocess, sys, time
p=argparse.ArgumentParser();p.add_argument('--godot',required=True);p.add_argument('--project',required=True);p.add_argument('--output',required=True);a=p.parse_args()
out=pathlib.Path(a.output).resolve();out.mkdir(parents=True,exist_ok=False)
version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8").strip();rows=[]
for i,quality in enumerate(['Balanced','Low']*3,1):
 name=f'{i:02d}-{quality.lower()}';cmd=[a.godot,'--headless','--verbose','--path',str(pathlib.Path(a.project).resolve()),'--fixed-fps','60','tests/villa_rooms/verify_batch1.tscn']+(['--','--low'] if quality=='Low' else [])
 start=time.time();log=out/(name+'.log')
 with log.open('w') as f:
  try:rc=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,timeout=180).returncode
  except subprocess.TimeoutExpired:rc=124
 text=log.read_text(encoding="utf-8");summaries=[l for l in text.splitlines() if l.startswith('ROOM_VERIFY ')]
 try:report=json.loads(summaries[-1].split(' ',1)[1]) if summaries else {}
 except ValueError:report={}
 diagnostics=[l for l in text.splitlines() if any(k in l for k in ['WARNING:','ERROR:','SCRIPT ERROR:','Leaked instance:','Orphan StringName:'])]
 ok=rc==0 and report.get('passed')==31 and report.get('failed')==0 and report.get('quality')==quality and not diagnostics
 rows.append({'name':name,'command':cmd,'exit_code':rc,'elapsed_seconds':round(time.time()-start,3),'log':log.name,'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest(),'report':report,'diagnostics':diagnostics,'ok':ok})
 (out/'results.json').write_text(json.dumps({'version':version,'scope':'Six isolated actual Player/Buddy route runs + QA audio drain; not full-game audio output certification.','runs':rows,'ok':len(rows)==6 and all(r['ok'] for r in rows)},indent=2))
 print(name,'exit',rc,'checks',report.get('passed'),'/',report.get('failed'),'diagnostics',len(diagnostics),'OK' if ok else 'FAIL',flush=True)
 # Continue even on failure: preserve all six independent observations.
sys.exit(0 if all(r['ok'] for r in rows) else 1)
