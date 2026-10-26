#!/usr/bin/env python3
"""Official Godot: actual controller/transport/serializer; fixture EventBus/UI only.
No claim of mission/font/art/audio/hardware acceptance. All output outside source.
"""
import argparse, hashlib, json, os, re, shutil, subprocess, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
ERROR = re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|Unicode parsing error|(?m:^ERROR:)')
SUITES = [('controls','tests/replay_live/verify_controls.gd','REPLAY-CONTROLS',104),
          ('core','tests/replay/verify_core.gd','REPLAY-CORE',10153),
          ('precision','tests/replay/verify_precision.gd','REPLAY-PRECISION',39),
          ('capture','tests/replay/verify_capture_contract.gd','REPLAY-CAPTURE-CONTRACT',289)]
MODULES = ['live_replay','live_visual_track','replay_camera','replay_player','replay_recorder','replay_format','replay_file','replay_puppet','replay_session','replay_session_player','replay_visual_archive','tactical_track']
def assess(code,text,marker,expected):
    found = re.findall(r'(?m)^'+re.escape(marker)+r' checks=(\d+) failed=(\d+)$',text)
    checks,failed = map(int,found[-1]) if found else (0,0)
    return dict(exit_code=code,checks=checks,failed=failed,engine_errors=len(ERROR.findall(text)),
                warnings=len(re.findall(r'(?m)^WARNING:',text)),passed=code==0 and len(found)==1 and checks==expected and failed==0 and not ERROR.search(text) and '[FAIL]' not in text)
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot',required=True);p.add_argument('--output',required=True,type=Path)
    p.add_argument('--baseline-player',type=Path,help='Red counterexample: substitute only original transport')
    p.add_argument('--baseline-controller',type=Path,help='Red counterexample: substitute controller')
    a=p.parse_args();out=a.output.resolve()
    if out.is_relative_to(ROOT) or (out.exists() and any(out.iterdir())):p.error('Fresh output directory outside source required')
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
    if not version.startswith('4.7.2.stable.official.'):p.error('Official Godot 4.7.2 required')
    out.mkdir(parents=True,exist_ok=True)
    report=dict(engine=version,scope='production_replay_controller_native_synthetic_world_with_fixture_eventbus_and_ui_not_whole_game',baseline_player=bool(a.baseline_player),source_sha256={},suites=[],passed=False)
    env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'),CQB_REPLAY_QA=str(out))
    def run(command,log):
        try:
            result=subprocess.run(command,env=env,capture_output=True,text=True, encoding="utf-8",timeout=120)
            code,text=result.returncode,result.stdout+result.stderr
        except subprocess.TimeoutExpired as error:
            def dec(v):return v.decode(errors='replace') if isinstance(v,bytes) else (v or '')
            code,text=124,dec(error.stdout)+dec(error.stderr)+'\nTIMEOUT\n'
        (out/log).write_text(text);return code,text
    with tempfile.TemporaryDirectory(prefix='cqb-controls-') as directory:
        root=Path(directory)
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Replay Controls Isolation"\n[autoload]\nEventBus="*res://tests/replay_live/control_fixtures/event_bus.gd"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        paths=['scripts/replay/'+s+'.gd' for s in MODULES]+[s[1] for s in SUITES]+['tests/replay_live/verify_controls.tscn','tests/replay_live/control_fixtures/event_bus.gd','tests/replay_live/control_fixtures/ui_kit.gd']
        for rel in paths:
            source=ROOT/rel;target=root/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target)
            report['source_sha256'][rel]=hashlib.sha256(source.read_bytes()).hexdigest()
            uid=source.with_suffix(source.suffix+'.uid')
            if uid.is_file():shutil.copyfile(uid,target.with_suffix(target.suffix+'.uid'))
        # Explicit seam, NOT a replacement replay implementation.
        (root/'scripts/ui').mkdir(parents=True)
        shutil.copyfile(root/'tests/replay_live/control_fixtures/ui_kit.gd',root/'scripts/ui/ui_kit.gd')
        # The recorder type-checks global gameplay classes (and preloads the tactical
        # proxy, which branches on them); the real ones drag the whole combat stack, so
        # the sandbox synthesizes body-only stubs. They live here, not in fixtures/,
        # because their class_name declarations would collide in the main tree.
        # Enemy/Hostage also need their State enums: tactical_track references them
        # as class constants, which must resolve at parse time.
        (root/'scripts/weapons').mkdir(parents=True,exist_ok=True)
        seams = {'Throwable':'', 'Player':'', 'Buddy':'', 'Door':'', 'Weapon':'',
                 'Enemy':'enum State { DEAD, SURRENDER, ARRESTED }\n',
                 'Hostage':'enum State { DEAD, TIED }\n'}
        for name,extra in seams.items():
            (root/('scripts/weapons/seam_%s.gd'%name.lower())).write_text('class_name %s\nextends Node3D\n%s# Test-only seam for the isolated replay sandbox.\n'%(name,extra))
        if a.baseline_player:
            shutil.copyfile(a.baseline_player,root/'scripts/replay/replay_player.gd')
            report['baseline_player_sha256']=hashlib.sha256(a.baseline_player.read_bytes()).hexdigest()
        if a.baseline_controller:
            shutil.copyfile(a.baseline_controller,root/'scripts/replay/live_replay.gd')
            report['baseline_controller_sha256']=hashlib.sha256(a.baseline_controller.read_bytes()).hexdigest()
        base=[a.godot,'--headless','--path',str(root)]
        code,text=run(base+['--editor','--import','--quit'],'import.log')
        report['suites'].append(dict(suite='import',exit_code=code,engine_errors=len(ERROR.findall(text)),passed=code==0 and not ERROR.search(text)))
        if report['suites'][-1]['passed']:
            for uid in root.rglob('*.gd.uid'):
                target=out/'uids'/uid.relative_to(root);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(uid,target)
            for name,rel,marker,expected in SUITES:
                args=['res://tests/replay_live/verify_controls.tscn'] if name=='controls' else ['--script','res://'+rel]
                code,text=run(base+args,name+'.log')
                report['suites'].append(dict(suite=name,**assess(code,text,marker,expected)))
    report['source_sha256'][str(Path(__file__).resolve().relative_to(ROOT))]=hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    report['passed']=len(report['suites'])==5 and all(s['passed'] for s in report['suites'])
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({k:v for k,v in report.items() if k!='source_sha256'}));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())