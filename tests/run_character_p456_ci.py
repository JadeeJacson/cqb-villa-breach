#!/usr/bin/env python3
from __future__ import annotations
import argparse, json, os, re, shutil, subprocess, sys, time
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
ERROR_RE=re.compile(r'(?m)^(?:SCRIPT ERROR:|ERROR:|WARNING:)')
CHAR_SPECS=[
 ('compile','res://tests/compile_probe.gd',66,90,True),
 ('action_refinement','res://tests/character_gameplay/action_refinement.tscn',87,90,False),
 ('stage6_feedback','res://tests/character_gameplay/stage6_feedback.tscn',212,90,False),
 ('restraint_timeline','res://tests/character_gameplay/restraint_timeline.tscn',37,90,False),
 ('restraint_integration','res://tests/character_gameplay/restraint_integration.tscn',36,120,False),
 ('cues_vision','res://tests/character_gameplay/cues_vision.tscn',17,90,False),
 ('lean_linkage','res://tests/character_gameplay/lean_linkage.tscn',50,90,False),
 ('pose_feedback','res://tests/character_gameplay/pose_feedback.tscn',68,90,False),
 ('verify','res://tests/character_gameplay/verify.tscn',124,90,False),
 ('weapon_pickup','res://tests/character_gameplay/weapon_pickup.tscn',47,120,False),
 ('foundation','res://tests/verify_foundation.tscn',110,90,False),
]
ISO_SPECS=[
 ('tactical_action','res://tests/character_gameplay/tactical_action.gd',20,60),
 ('death_handoff','res://tests/character_gameplay/death_handoff.gd',14,60),
 ('action_runtime_budget','res://tests/character_gameplay/action_runtime_budget.gd',1008,120),
]

def parse_checks(text:str)->tuple[int,int]:
    pats=[
      r'(?i)(?:checks|assertions?)\s*[=: ]\s*(\d+).*?(?:failed|failures)\s*[=: /]+\s*(\d+)',
      r'断言\s*(\d+)\s*项[，, ]+失败\s*(\d+)\s*项',
      r'通过\s*\d+\s*/\s*共\s*(\d+)[，, ]+失败\s*(\d+)',
      r'(?i)(\d+)\s+checks\s*/\s*(\d+)\s+failures',
    ]
    found=[]
    for pat in pats:
        found += [(int(a),int(b)) for a,b in re.findall(pat,text,re.S)]
    return max(found,key=lambda x:x[0]) if found else (0,-1)

def run_cmd(name:str,cmd:list[str],out:Path,timeout:int,env:dict|None=None)->dict:
    log=out/(name+'.log'); began=time.monotonic(); timed=False
    merged=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',M3_GAME_SOFTWARE_SAFE='1',XDG_DATA_HOME=str(out/'profiles'/name))
    if env: merged.update(env)
    with log.open('wb') as stream:
        try: code=subprocess.run(cmd,cwd=ROOT,stdout=stream,stderr=subprocess.STDOUT,env=merged,timeout=timeout).returncode
        except subprocess.TimeoutExpired: code=124; timed=True
    text=log.read_bytes().decode('utf-8','replace')
    errors=len(ERROR_RE.findall(text))
    return dict(name=name,exit_code=code,timeout=timed,errors_or_warnings=errors,seconds=round(time.monotonic()-began,2),log=log.name,text=text)

def compact(row:dict)->dict:
    return {k:v for k,v in row.items() if k!='text'}

def main()->int:
    ap=argparse.ArgumentParser();ap.add_argument('--godot',required=True);ap.add_argument('--output',required=True,type=Path);a=ap.parse_args()
    godot=str(Path(a.godot).resolve()); out=a.output.resolve()
    if out.is_relative_to(ROOT):ap.error('output must be outside project')
    out.mkdir(parents=True,exist_ok=True)
    report={'engine':subprocess.check_output([godot,'--version'],text=True, encoding="utf-8").strip(),'commit':os.getenv('GITHUB_SHA','local'),'sections':{}}
    if not report['engine'].startswith('4.7.2.stable'):ap.error('official Godot 4.7.2 stable required')

    imported=run_cmd('import',[godot,'--headless','--editor','--import','--quit','--path',str(ROOT)],out,240)
    imported['passed']=imported['exit_code']==0 and imported['errors_or_warnings']==0
    report['sections']['import']=[compact(imported)]

    isolated=[]
    for name,target,minimum,budget in ISO_SPECS:
        row=run_cmd('isolated-'+name,[godot,'--headless','--path',str(ROOT),'--script',target],out,budget)
        checks,failed=parse_checks(row['text']);row.update(checks=checks,failed=failed)
        row['passed']=row['exit_code']==0 and checks>=minimum and failed==0 and row['errors_or_warnings']==0
        isolated.append(compact(row))
    report['sections']['p4_p6_isolated']=isolated

    chars=[]
    for name,target,minimum,budget,is_script in CHAR_SPECS:
        cmd=[godot,'--headless','--fixed-fps','60','--path',str(ROOT)]
        if is_script:cmd.append('--script')
        cmd.append(target)
        row=run_cmd('character-'+name,cmd,out,budget)
        if name=='compile':
            checks=len(re.findall(r'(?m)^PROBE res://[^\n]+ -> OK$',row['text']));failed=int(' -> FAIL' in row['text'])
        else:checks,failed=parse_checks(row['text'])
        row.update(checks=checks,failed=failed)
        row['passed']=row['exit_code']==0 and checks>=minimum and failed==0 and row['errors_or_warnings']==0 and '[FAIL]' not in row['text'] and ' -> FAIL' not in row['text']
        chars.append(compact(row))
    report['sections']['character_regression']=chars

    polish_out=out/'polish'; polish_out.mkdir()
    polish=run_cmd('polish-runner',[sys.executable,str(ROOT/'tests/run_character_polish.py'),'--godot',godot,'--output',str(polish_out)],out,600)
    polish_summary=json.loads((polish_out/'summary.json').read_text(encoding="utf-8")) if (polish_out/'summary.json').exists() else {'suites':[]}
    polish['checks']=sum(int(x.get('checks',0)) for x in polish_summary['suites']);polish['failed']=sum(int(x.get('failed',1)) for x in polish_summary['suites'])
    polish['passed']=polish['exit_code']==0 and len(polish_summary['suites'])==5 and all(x.get('passed') for x in polish_summary['suites'])
    report['sections']['polish_108']=[compact(polish)]

    repeats=[]
    for i in (1,2):
        target=out/f'verify-repeat-{i}';target.mkdir()
        row=run_cmd(f'verify-repeat-{i}',[sys.executable,str(ROOT/'tests/run_regression.py'),'--godot',godot,'--suites','verify','--output',str(target)],out,1200)
        summary=json.loads((target/'summary.json').read_text(encoding="utf-8")) if (target/'summary.json').exists() else {'suites':[]}
        verify=[x for x in summary['suites'] if x.get('suite')=='verify']
        row['checks']=verify[-1].get('checks',0) if verify else 0;row['failed']=verify[-1].get('failed',-1) if verify else -1
        row['passed']=row['exit_code']==0 and bool(verify) and verify[-1].get('passed') and row['checks']>=804
        repeats.append(compact(row))
    report['sections']['legacy_verify_twice']=repeats

    villa_out=out/'formal-villa';villa_out.mkdir()
    villa=run_cmd('formal-villa-runner',[sys.executable,str(ROOT/'tests/run_villa_round2.py'),'--godot',godot,'--output',str(villa_out)],out,1800)
    villa_summary=json.loads((villa_out/'summary.json').read_text(encoding="utf-8")) if (villa_out/'summary.json').exists() else {'suites':[]}
    villa['checks']=sum(int(x.get('checks',0)) for x in villa_summary['suites']);villa['failed']=sum(int(x.get('failures',1)) for x in villa_summary['suites'])
    villa['passed']=villa['exit_code']==0 and len(villa_summary['suites'])==11 and all(x.get('passed') for x in villa_summary['suites']) and villa['checks']>=626
    report['sections']['formal_villa']=[compact(villa)]

    all_rows=[r for rows in report['sections'].values() for r in rows]
    report['passed']=all(bool(r.get('passed')) for r in all_rows)
    (out/'summary.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
    lines=['# P4–P6 final CI validation','',f"- Engine: `{report['engine']}`",f"- Commit: `{report['commit']}`",f"- Overall: **{'PASS' if report['passed'] else 'FAIL'}**",'']
    for section,rows in report['sections'].items():
        lines += [f'## {section}','', '| Suite | Result | Checks | Failed | Errors/warnings | Seconds |','|---|---:|---:|---:|---:|---:|']
        for r in rows:lines.append(f"| {r['name']} | {'PASS' if r.get('passed') else 'FAIL'} | {r.get('checks','—')} | {r.get('failed','—')} | {r.get('errors_or_warnings',0)} | {r.get('seconds','—')} |")
        lines.append('')
    lines += ['## Interpretation','', '- Fixed-step CI is a deterministic correctness gate, not target-hardware realtime profiling.', '- P5 validates the one-shot animation-to-physics handoff contract; the independent ragdoll presenter branch remains outside this PR.', '- Red logs are retained beside this report and are never overwritten or counted as green.','']
    (out/'STATUS.md').write_text('\n'.join(lines))
    print('PASS' if report['passed'] else 'FAIL',out)
    return 0 if report['passed'] else 1
if __name__=='__main__':raise SystemExit(main())
