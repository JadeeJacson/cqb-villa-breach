#!/usr/bin/env python3
"""Godot 4.7.2 native character/pickup gates; offline timing, not a benchmark."""
import argparse, hashlib, json, os, re, shutil, subprocess, time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SPECS=[('compile',66),('action_refinement',87),('stage6_feedback',212),('restraint_timeline',37),('restraint_integration',36),('cues_vision',17),('lean_linkage',50),('pose_feedback',68),('verify',124),('weapon_pickup',47),('foundation',109),('real_toss',0)]
def real_toss_completed(text: str) -> bool:
    # Completion is one exact log line, not necessarily the last line: Godot
    # may print an ObjectDB warning afterward. Warnings remain counted/reported.
    return bool(re.search(r"(?m)^\[PICKUP-PREVIEW\] complete state=3 reason=[ \t]*$", text))

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',default=os.getenv('GODOT','godot'));p.add_argument('--output',type=Path,required=True);a=p.parse_args()
    godot=shutil.which(a.godot)
    if not godot:p.error('Godot executable not found')
    version=subprocess.check_output([godot,'--version'],text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable'):p.error('Requires official Godot 4.7.2 stable')
    out=a.output.resolve()
    if out.is_relative_to(ROOT):p.error('Output must be outside project')
    if out.exists() and any(out.iterdir()):p.error('Output must be empty; never erase an earlier failure')
    out.mkdir(parents=True,exist_ok=True);report={'engine':version,'timing':'offline fixed-fps60; not realtime','suites':[]}
    report['source_sha256']={str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest() for f in (ROOT/'scripts').rglob('*.gd')}
    for name,minimum in SPECS:
        target=['--script','res://tests/compile_probe.gd'] if name=='compile' else ['res://tests/verify_foundation.tscn'] if name=='foundation' else ['res://tests/character_gameplay/'+('weapon_pickup_preview' if name=='real_toss' else name)+'.tscn']
        began=time.monotonic();log=out/(name+'.log');code=124
        env=dict(os.environ,XDG_DATA_HOME=str(out/'profiles'/name))
        with log.open('w') as f:
            try:code=subprocess.run([godot,'--headless','--fixed-fps','60','--path',str(ROOT),*target],stdout=f,stderr=subprocess.STDOUT,env=env,timeout=180).returncode
            except subprocess.TimeoutExpired:pass
        text=log.read_text(encoding="utf-8");errors=len(re.findall(r'(?m)^(?:SCRIPT ERROR:|ERROR:)',text));warnings=len(re.findall(r'(?m)^WARNING:',text));checks=failed=0
        if name=='compile':checks=len(re.findall(r'(?m)^PROBE res://[^\n]+ -> OK$',text));marker=checks>=minimum
        elif name=='real_toss':marker=real_toss_completed(text)
        else:
            matches=re.findall(r'\[[A-Z0-9_-]+\] checks=(\d+) failed=(\d+)',text)
            checks,failed=map(int,matches[-1]) if matches else (0,-1);marker=checks>=minimum and failed==0
        passed=code==0 and errors==0 and marker
        row=dict(suite=name,passed=passed,checks=checks,failed=failed,engine_errors=errors,warnings=warnings,exit_code=code,seconds=round(time.monotonic()-began,2),log=log.name,sha256=hashlib.sha256(log.read_bytes()).hexdigest())
        report['suites'].append(row);(out/'summary.json').write_text(json.dumps(report,indent=2));print(json.dumps(row),flush=True)
        if name=='compile' and not passed:break
    complete=len(report['suites'])==len(SPECS) and all(s['passed'] for s in report['suites']);print('PASS' if complete else 'FAIL',out)
    return 0 if complete else 1
if __name__=='__main__':raise SystemExit(main())
