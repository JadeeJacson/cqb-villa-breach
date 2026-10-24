#!/usr/bin/env python3
"""Actual GameManager/EventBus lifecycle test; surrounding game dependencies are
explicit fixtures. Does NOT certify main game compile/verify/UI/ops/buddy."""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|Unicode parsing error|(?m:^ERROR:)')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--manager',type=Path,default=ROOT/'scripts/core/game_manager.gd');a=p.parse_args();out=a.output.resolve()
    if out.is_relative_to(ROOT) or out.exists():p.error('Output must be new and outside source')
    out.mkdir(parents=True);env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'))
    engine=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
    if not engine.startswith('4.7.2.stable.official.'):p.error('official Godot 4.7.2 required')
    report=dict(engine=engine,scope='actual_game_manager_and_event_bus_with_explicit_dependency_fixtures',passed=False,source_sha256={},suites=[])
    with tempfile.TemporaryDirectory(prefix='cqb-run-lifecycle-') as td:
        root=Path(td)
        paths={'scripts/core/game_manager.gd':a.manager,'scripts/core/event_bus.gd':ROOT/'scripts/core/event_bus.gd'}
        for source in (ROOT/'tests/run_lifecycle').glob('*'):
            if source.suffix in ('.gd','.tscn') or source.name.endswith('.gd.uid'):paths[str(source.relative_to(ROOT))]=source
        paths['tests/run_lifecycle/enemy_fixture.gd']=ROOT/'tests/run_lifecycle/enemy_fixture.gd.fixture'
        for dest,source in paths.items():
            target=root/dest;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target);report['source_sha256'][dest]=hashlib.sha256(source.read_bytes()).hexdigest()
        (root/'scripts/world').mkdir(parents=True)
        (root/'scripts/world/missions.gd').write_text('extends RefCounted\n')
        shutil.copyfile(root/'tests/run_lifecycle/scenarios_fixture.gd',root/'scripts/world/scenarios.gd')
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Run Lifecycle Isolation"\n[autoload]\nEventBus="*res://scripts/core/event_bus.gd"\nGameState="*res://tests/run_lifecycle/game_state_fixture.gd"\nAudioManager="*res://tests/run_lifecycle/audio_fixture.gd"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        for name,args in [('import',['--editor','--import','--quit']),('lifecycle',['res://tests/run_lifecycle/verify.tscn'])]:
            try:
                proc=subprocess.run([a.godot,'--headless','--path',str(root)]+args,env=env,text=True, encoding="utf-8",capture_output=True,timeout=40);code=proc.returncode;text=proc.stdout+proc.stderr
            except subprocess.TimeoutExpired as exc:
                code=124;text='TIMEOUT\n'+str(exc.stdout or '')+str(exc.stderr or '')
            (out/(name+'.log')).write_text(text);item=dict(suite=name,exit_code=code,engine_errors=len(ERROR.findall(text)))
            if name=='lifecycle':
                markers=re.findall(r'RUN-LIFECYCLE checks=(\d+) failed=(\d+)',text);n,f=map(int,markers[-1]) if markers else (0,0);item.update(checks=n,failed=f);item['passed']=code==0 and len(markers)==1 and n==14 and f==0 and item['engine_errors']==0 and '[FAIL]' not in text
            else:item['passed']=code==0 and item['engine_errors']==0
            report['suites'].append(item)
            if name=='import':
                for source in root.rglob('*.gd.uid'):
                    target=out/'uids'/source.relative_to(root);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target)
                if not item['passed']:break
    report['passed']=all(s['passed'] for s in report['suites']) and len(report['suites'])==2
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())