#!/usr/bin/env python3
import argparse, json, pathlib, re, subprocess, sys
p=argparse.ArgumentParser();p.add_argument('--godot',default='godot');p.add_argument('--output',type=pathlib.Path,default=pathlib.Path('docs/qa/villa-context/latest'));a=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[2];a.output.mkdir(parents=True,exist_ok=True)
results=[]
for scene,tag,minimum in [('verify_city_context','CITY',103),('verify_site_context','SITE',97),('verify_formal_context','FORMAL',21)]:
    command=[a.godot,'--headless','--path',str(root),'res://tests/villa_context/'+scene+'.tscn']
    try:
        run=subprocess.run(command,capture_output=True,text=True, encoding="utf-8",timeout=120)
        log=run.stdout+run.stderr
        markers=re.findall(r'\['+tag+r' COMPLETE\] checks=(\d+) failures=(\d+)',log)
        errors=re.findall(r'^(?:SCRIPT ERROR:|ERROR:).*$',log,re.M)
        ok=run.returncode==0 and len(markers)==1 and int(markers[0][0])>=minimum and int(markers[0][1])==0 and not errors
        record={'suite':scene,'ok':ok,'exit':run.returncode,'markers':markers,'engine_errors':errors,'warnings':re.findall(r'^WARNING:.*$',log,re.M)}
    except subprocess.TimeoutExpired as e:
        def text(v):return v.decode(errors='replace') if isinstance(v,bytes) else (v or '')
        log=text(e.stdout)+text(e.stderr);record={'suite':scene,'ok':False,'timeout':True}
    (a.output/(scene+'.log')).write_text(log)
    results.append(record);print('[GATE]',scene,'PASS' if record['ok'] else 'FAIL')
(a.output/'results.json').write_text(json.dumps(results,ensure_ascii=False,indent=2)+'\n')
sys.exit(0 if all(r['ok'] for r in results) else 1)
