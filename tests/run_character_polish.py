#!/usr/bin/env python3
"""P0–P3 real-engine gates. Offline fixed-step is NOT a hardware benchmark."""
import argparse, hashlib, json, os, re, shutil, subprocess, time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SPECS=[('hitbox_sync','HITBOX-SYNC',33,60),('truck_support','TRUCK-SUPPORT',2,30),('pickup_balance','PICKUP-BALANCE',5,60),('pickup_environment','PICKUP-ENVIRONMENT',41,150),('transition_matrix','TRANSITION-MATRIX',27,90)]
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot',default=os.getenv('GODOT','godot'));p.add_argument('--output',required=True,type=Path);a=p.parse_args()
    godot=shutil.which(a.godot)
    if not godot:p.error('Godot executable not found')
    version=subprocess.check_output([godot,'--version'],text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable'):p.error('Requires official Godot 4.7.2 stable')
    out=a.output.resolve()
    if out.is_relative_to(ROOT) or (out.exists() and any(out.iterdir())):p.error('Output must be empty and outside project; never erase reds')
    out.mkdir(parents=True,exist_ok=True)
    report=dict(engine=version,timing='offline fixed-fps60, NOT realtime',suites=[],source_sha256={str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest() for f in (ROOT/'scripts').rglob('*.gd')})
    for name,marker,minimum,budget in SPECS:
        log=out/(name+'.log');began=time.monotonic();code=124
        with log.open('w') as stream:
            try:code=subprocess.run([godot,'--headless','--fixed-fps','60','--path',str(ROOT),'res://tests/character_polish/'+name+'.tscn'],stdout=stream,stderr=subprocess.STDOUT,env=dict(os.environ,XDG_DATA_HOME=str(out/'profiles'/name)),timeout=budget).returncode
            except subprocess.TimeoutExpired:pass
        text=log.read_text(encoding="utf-8");matches=re.findall(r'\['+re.escape(marker)+r'\] checks=(\d+) failed=(\d+)',text)
        checks,failed=map(int,matches[-1]) if matches else (0,-1)
        errors=len(re.findall(r'(?m)^(?:ERROR:|SCRIPT ERROR:)',text));warnings=len(re.findall(r'(?m)^WARNING:',text))
        row=dict(suite=name,passed=code==0 and checks>=minimum and failed==0 and errors==0 and warnings==0,checks=checks,failed=failed,engine_errors=errors,warnings=warnings,exit_code=code,seconds=round(time.monotonic()-began,2),log=log.name,sha256=hashlib.sha256(log.read_bytes()).hexdigest())
        report['suites'].append(row);(out/'summary.json').write_text(json.dumps(report,indent=2));print(json.dumps(row),flush=True)
    success=all(row['passed'] for row in report['suites']);print('PASS' if success else 'FAIL',out);return 0 if success else 1
if __name__=='__main__':raise SystemExit(main())
