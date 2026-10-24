#!/usr/bin/env python3
"""Selected motel production gates, with original project/autoloads and isolated saves.
Scripted runtime/rules/escort/reinforcement gates; not human combat balance, final art or Windows performance approval.
"""
import argparse,hashlib,json,os,pathlib,re,subprocess,time
ROOT=pathlib.Path(__file__).resolve().parents[1]
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:')
LEAK=re.compile(r'ObjectDB instances were leaked|resources still in use')
CASES=[('runtime',13,'MOTEL-MISSION',180),('flow',27,'MOTEL-FLOW',300),('traversal',10,'MOTEL-TRAVERSAL',180),('escort',6,'MOTEL-ESCORT',240),('completion',46,'MOTEL-COMPLETION',240),('pressure',23,'MOTEL-PRESSURE',180),('release',35,'MOTEL-RELEASE',240),('combat',14,'MOTEL-COMBAT',180),('selection',22,'MOTEL-SELECTION',90),('squad',10,'MOTEL-SQUAD',240),('loadout',34,'MOTEL-LOADOUT',120)]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--output',type=pathlib.Path,required=True);p.add_argument('--with-ui',action='store_true');p.add_argument('--with-regression',action='store_true',help='Run original compile/foundation/ops/ui suites, not whole repository regression');a=p.parse_args()
 out=a.output.resolve()
 if out==ROOT or ROOT in out.parents:raise SystemExit('Reports/user data must be outside project')
 out.mkdir(parents=True,exist_ok=True)
 engine=str(pathlib.Path(a.godot).resolve());version=subprocess.check_output([engine,'--version'],text=True, encoding="utf-8").strip()
 if not version.startswith('4.7.2.stable.official.ed1daf0bf'):raise SystemExit('Expected pinned official Godot 4.7.2, got '+version)
 report={'engine':version,'scope':__doc__.strip(),'suites':[],'not_run':['human full-combat playthrough and balance','all repository suites','Windows RTX4060','final art/performance approval']}
 def run(name,args,budget,marker=None,minimum=0):
  log=out/(name+'.log');env=os.environ.copy();env['XDG_DATA_HOME']=str(out/'user'/name);started=time.monotonic();timeout=False
  with log.open('w') as f:
   try:code=subprocess.run([engine,'--headless','--path',str(ROOT),*args],stdout=f,stderr=subprocess.STDOUT,env=env,timeout=budget).returncode
   except subprocess.TimeoutExpired:code=124;timeout=True
  text=log.read_text(encoding="utf-8");errors=len(ERROR.findall(text));leaks=len(LEAK.findall(text));markers=re.findall(r'\['+re.escape(marker or '')+r'-COMPLETE\] checks=(\d+) failures=(\d+)',text) if marker else []
  checks,failed=(map(int,markers[0]) if len(markers)==1 else (0,0))
  passed=code==0 and not timeout and not errors and not leaks and (marker is None or len(markers)==1 and checks>=minimum and failed==0)
  row={'suite':name,'passed':passed,'checks':checks,'failed':failed,'exit_code':code,'engine_errors':errors,'leaks':leaks,'warnings':len(re.findall('(?m)^WARNING:',text)),'seconds':round(time.monotonic()-started,2),'log':log.name,'sha256':hashlib.sha256(log.read_bytes()).hexdigest()}
  report['suites'].append(row);(out/'summary.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps(row),flush=True);return passed
 if run('import',['--editor','--import'],180):
  for name,minimum,marker,budget in CASES:run(name,['res://tests/motel_ring/mission_'+name+'.tscn'],budget,marker,minimum)
 if a.with_ui or a.with_regression:
  suites=['compile','foundation','ops','ui'] if a.with_regression else ['ui']
  code=subprocess.run(['python3',str(ROOT/'tests/run_regression.py'),'--godot',engine,'--suites',*suites,'--no-import','--output',str(out/'official-regression')],timeout=1500).returncode
  official=json.loads((out/'official-regression/summary.json').read_text(encoding="utf-8"));report['official_regression']=official;report['official_regression_passed']=code==0
 passed=all(r['passed'] for r in report['suites']) and len(report['suites'])==1+len(CASES) and (not (a.with_ui or a.with_regression) or report.get('official_regression_passed',False))
 report['passed']=passed;(out/'summary.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('MOTEL SELECTED GATES: '+('PASS' if passed else 'FAIL'));return 0 if passed else 1
if __name__=='__main__':raise SystemExit(main())
