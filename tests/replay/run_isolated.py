#!/usr/bin/env python3
"""Run REAL replay modules and actual lab scene in fresh official Godot 4.7.2.
No production autoload/main/assets. Certifies this core/lab, NOT game integration.
--render adds native X11/llvmpipe screenshot; requires xvfb-run and GL/Xcursor.
All generated files/logs/user saves stay outside source. No mocked replay modules.
"""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
EXPECTED_CHECKS=10153
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|Unicode parsing error|(?m:^ERROR:)')
def assess(code,text,marker='REPLAY-CORE',expected=EXPECTED_CHECKS):
    markers=re.findall(re.escape(marker)+r' checks=(\d+) failed=(\d+)',text)
    checks,failed=map(int,markers[-1]) if markers else (0,0)
    errors=len(ERROR.findall(text))
    return dict(exit_code=code,checks=checks,failed=failed,engine_errors=errors,
                warnings=len(re.findall(r'(?m)^WARNING:',text)),
                passed=code==0 and len(markers)==1 and checks==expected and failed==0 and errors==0 and '[FAIL]' not in text)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--output',required=True,type=Path);p.add_argument('--render',action='store_true');a=p.parse_args()
    out=a.output.resolve()
    if out.is_relative_to(ROOT):p.error('Output/logs/user data must be outside source')
    if out.exists() and any(out.iterdir()):p.error('Use fresh output')
    if a.render and not shutil.which('xvfb-run'):p.error('--render requires the official system xvfb-run package')
    out.mkdir(parents=True,exist_ok=True)
    env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'),CQB_REPLAY_QA=str(out),LIBGL_ALWAYS_SOFTWARE='1')
    env.pop('CQB_REPLAY_CAPTURE',None)
    report=dict(scope='native_replay_core_and_lab_no_game_integration',passed=False,source_sha256={},suites=[])
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip();report['engine']=version
    if not version.startswith('4.7.2.stable.official.'):p.error('Official Godot 4.7.2 required')
    with tempfile.TemporaryDirectory(prefix='cqb-replay-') as tmp:
        root=Path(tmp)
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB Replay Core Isolation"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        paths=list((ROOT/'scripts/replay').glob('*.gd'))+list((ROOT/'tests/replay').glob('*.gd'))+list((ROOT/'tests/replay').glob('*.tscn'))+[ROOT/'scenes/labs/replay_core_lab.tscn']
        for source in paths:
            rel=source.relative_to(ROOT);(root/rel).parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,root/rel);report['source_sha256'][str(rel)]=hashlib.sha256(source.read_bytes()).hexdigest()
            uid=source.with_suffix(source.suffix+'.uid')
            if uid.is_file():shutil.copyfile(uid,root/uid.relative_to(ROOT))
        steps=[('import',['--headless','--editor','--import','--quit'],None,0),('core',['--headless','--script','res://tests/replay/verify_core.gd'],'REPLAY-CORE',EXPECTED_CHECKS),('capture_contract',['--headless','--script','res://tests/replay/verify_capture_contract.gd'],'REPLAY-CAPTURE-CONTRACT',289),('precision',['--headless','--script','res://tests/replay/verify_precision.gd'],'REPLAY-PRECISION',39),('recovery',['--headless','--script','res://tests/replay/verify_recovery.gd'],'REPLAY-RECOVERY',17),('shortcuts',['--headless','res://tests/replay/verify_shortcuts.tscn'],'REPLAY-SHORTCUTS',10),('lab',['--headless','res://tests/replay/verify_lab.tscn'],'REPLAY-LAB',46)]
        if a.render:steps.append(('render',['--display-driver','x11','--audio-driver','Dummy','--rendering-method','gl_compatibility','res://tests/replay/verify_lab.tscn'],'REPLAY-LAB',48))
        for step,args,marker,expected in steps:
            step_env=dict(env)
            if step in ('lab','render'):
                directory=out/step;directory.mkdir();step_env['CQB_REPLAY_QA']=str(directory)
                if step=='render':step_env['CQB_REPLAY_CAPTURE']=str(directory/'native-lab.png')
            command=[a.godot,'--path',str(root)]+args
            if step=='render':command=['xvfb-run','-a','-s','-screen 0 1280x800x24']+command
            try:
                r=subprocess.run(command,capture_output=True,text=True, encoding="utf-8",timeout=90,env=step_env);code=r.returncode;text=r.stdout+r.stderr
            except subprocess.TimeoutExpired:
                code=124;text='TIMEOUT\n'
            (out/(step+'.log')).write_text(text)
            if step=='import':
                result=dict(suite=step,exit_code=code,engine_errors=len(ERROR.findall(text)),passed=code==0 and not ERROR.search(text))
                report['suites'].append(result)
                if not result['passed']:break
                for file in root.rglob('*.gd.uid'):
                    target=out/'uids'/file.relative_to(root);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(file,target)
            else:
                result=dict(suite=step,**assess(code,text,marker,expected));report['suites'].append(result)
                if step=='core':
                    metrics=re.search(r'REPLAY-METRICS samples=(\d+) actors=(\d+) mean_capture_us=([\d.]+) max_capture_us=(\d+) retained_frames=(\d+) encoded_bytes=(\d+)',text)
                    if metrics:report['recording_metrics']=dict(zip(['samples','actors','mean_capture_us','max_capture_us','retained_frames','encoded_bytes'],[int(metrics[1]),int(metrics[2]),float(metrics[3]),int(metrics[4]),int(metrics[5]),int(metrics[6])]))
                    size=re.search(r'REPLAY-FILE ring_seconds=8 bytes=(\d+)',text)
                    if size:report['saved_ring_bytes']=int(size[1])
    report['passed']=bool(report['suites']) and all(item['passed'] for item in report['suites'])
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())