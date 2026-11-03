#!/usr/bin/env python3
"""Actual training progress/adapter with explicit actor/GameState/Ui test seams.
Not production Player mechanisms, art/fonts, full gameplay or hardware acceptance.
"""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|Unicode parsing error|(?m:^ERROR:)')
SUITES=[('progress',['--script','res://tests/training/verify_tactics.gd'],'TRAINING-TACTICS',78),('adapter',['res://tests/training/verify_tactics_adapter.tscn'],'TRAINING-TACTICS-ADAPTER',25)]
def assess(code,text,marker,expected):
    markers=re.findall(r'(?m)^'+re.escape(marker)+r' checks=(\d+) failed=(\d+)$',text)
    checks,failed=map(int,markers[-1]) if markers else (0,0)
    return dict(exit_code=code,checks=checks,failed=failed,engine_errors=len(ERROR.findall(text)),warnings=len(re.findall(r'(?m)^WARNING:',text)),passed=code==0 and len(markers)==1 and checks==expected and failed==0 and not ERROR.search(text) and '[FAIL]' not in text)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--output',type=Path,required=True);a=p.parse_args();out=a.output.resolve()
    if out.is_relative_to(ROOT) or (out.exists() and any(out.iterdir())):p.error('Fresh output outside source required')
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
    if not version.startswith('4.7.2.stable.official.'):p.error('Official Godot 4.7.2 required')
    out.mkdir(parents=True,exist_ok=True)
    report=dict(engine=version,scope='training_progress_and_real_adapter_explicit_fixture_actors_ui_state_not_production_mechanisms',source_sha256={},suites=[],passed=False)
    env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'))
    def run(command,log):
        try:
            r=subprocess.run(command,env=env,text=True, encoding="utf-8",capture_output=True,timeout=90);code,text=r.returncode,r.stdout+r.stderr
        except subprocess.TimeoutExpired as error:
            def dec(v):return v.decode(errors='replace') if isinstance(v,bytes) else (v or '')
            code,text=124,dec(error.stdout)+dec(error.stderr)+'\nTIMEOUT\n'
        (out/log).write_text(text);return code,text
    with tempfile.TemporaryDirectory(prefix='cqb-tactics-') as tmp:
        root=Path(tmp)
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Training Tactics Isolation"\n[autoload]\nGameState="*res://tests/training/fixtures/game_state.gd"\nEventBus="*res://tests/training/fixtures/event_bus.gd"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        paths=[ROOT/x for x in ['scripts/flow/training_flow.gd','scripts/flow/training_tactics.gd','scripts/flow/training_throwing.gd','scripts/flow/training_briefing.gd','scripts/flow/training_progress.gd','scripts/flow/training_ghost_shots.gd','scripts/world/missions.gd','scripts/world/scenarios.gd','scripts/world/objectives.gd','scripts/world/floors.gd','scripts/world/villa_mission_brief.gd','tests/training/fixtures/throwable.gd']]+list((ROOT/'tests/training').glob('*.gd'))+list((ROOT/'tests/training').glob('*.tscn'))+list((ROOT/'tests/training/fixtures').glob('*.gd'))
        for source in paths:
            rel=source.relative_to(ROOT);target=root/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target);report['source_sha256'][str(rel)]=hashlib.sha256(source.read_bytes()).hexdigest()
            uid=source.with_suffix(source.suffix+'.uid')
            if uid.is_file():shutil.copyfile(uid,target.with_suffix(target.suffix+'.uid'))
        (root/'scripts/ui').mkdir(parents=True)
        shutil.copyfile(root/'tests/training/fixtures/ui_kit.gd',root/'scripts/ui/ui_kit.gd')
        base=[a.godot,'--headless','--path',str(root)]
        code,text=run(base+['--editor','--import','--quit'],'import.log')
        report['suites'].append(dict(suite='import',exit_code=code,engine_errors=len(ERROR.findall(text)),passed=code==0 and not ERROR.search(text)))
        if report['suites'][-1]['passed']:
            for uid in root.rglob('*.gd.uid'):
                target=out/'uids'/uid.relative_to(root);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(uid,target)
            for name,args,marker,expected in SUITES:
                code,text=run(base+args,name+'.log');report['suites'].append(dict(suite=name,**assess(code,text,marker,expected)))
    report['source_sha256'][str(Path(__file__).resolve().relative_to(ROOT))]=hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    report['passed']=len(report['suites'])==3 and all(s['passed'] for s in report['suites'])
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({k:v for k,v in report.items() if k!='source_sha256'}));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())