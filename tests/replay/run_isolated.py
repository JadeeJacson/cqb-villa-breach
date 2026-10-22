#!/usr/bin/env python3
"""Run REAL replay modules in a fresh Godot 4.7.2 project (no mocked modules).
No production autoload/main/assets. This certifies the replay core, not game integration.
Logs, generated files and user saves stay outside the source project.
"""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
EXPECTED_CHECKS=10153
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|(?m:^ERROR:)')
def assess(code,text):
    markers=re.findall(r'REPLAY-CORE checks=(\d+) failed=(\d+)',text)
    checks,failed=map(int,markers[-1]) if markers else (0,0)
    errors=len(ERROR.findall(text))
    return dict(exit_code=code,checks=checks,failed=failed,engine_errors=errors,
                passed=code==0 and len(markers)==1 and checks==EXPECTED_CHECKS and failed==0 and errors==0 and '[FAIL]' not in text)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--output',required=True,type=Path);a=p.parse_args()
    out=a.output.resolve()
    if out.is_relative_to(ROOT):p.error('Output/logs/user data must be outside source')
    if out.exists() and any(out.iterdir()):p.error('Use fresh output')
    out.mkdir(parents=True,exist_ok=True)
    env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(out/'user'),CQB_REPLAY_QA=str(out))
    report=dict(scope='native_replay_core_no_game_integration',passed=False,source_sha256={})
    version=subprocess.check_output([a.godot,'--version'],text=True,timeout=15).strip();report['engine']=version
    if not version.startswith('4.7.2.stable.official.'):p.error('Official Godot 4.7.2 required')
    with tempfile.TemporaryDirectory(prefix='cqb-replay-') as tmp:
        root=Path(tmp);(root/'scripts/replay').mkdir(parents=True);(root/'tests/replay').mkdir(parents=True)
        (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB Replay Core Isolation"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        paths=list((ROOT/'scripts/replay').glob('*.gd'))+[ROOT/'tests/replay/verify_core.gd']
        for source in paths:
            rel=source.relative_to(ROOT);shutil.copyfile(source,root/rel);report['source_sha256'][str(rel)]=hashlib.sha256(source.read_bytes()).hexdigest()
        for step,args in [('import',['--editor','--import','--quit']),('core',['--script','res://tests/replay/verify_core.gd'])]:
            try:
                r=subprocess.run([a.godot,'--headless','--path',str(root)]+args,capture_output=True,text=True,timeout=90,env=env);code=r.returncode;text=r.stdout+r.stderr
            except subprocess.TimeoutExpired:
                code=124;text='TIMEOUT\n'
            (out/(step+'.log')).write_text(text)
            if step=='import':
                report['import_exit_code']=code
                if code or ERROR.search(text):report['error']='import failed';break
                # Preserve native-generated UIDs separately, never invent them.
                uid_dir=out/'uids'
                for file in root.rglob('*.gd.uid'):
                    target=uid_dir/file.relative_to(root);target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(file,target)
            else:
                report.update(assess(code,text))
                metrics=re.search(r'REPLAY-METRICS samples=(\d+) actors=(\d+) mean_capture_us=([\d.]+) max_capture_us=(\d+) retained_frames=(\d+) encoded_bytes=(\d+)',text)
                if metrics:
                    report['recording_metrics']=dict(zip(['samples','actors','mean_capture_us','max_capture_us','retained_frames','encoded_bytes'],[int(metrics[1]),int(metrics[2]),float(metrics[3]),int(metrics[4]),int(metrics[5]),int(metrics[6])]))
                size=re.search(r'REPLAY-FILE ring_seconds=8 bytes=(\d+)',text)
                if size:report['saved_ring_bytes']=int(size[1])
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));return int(not report['passed'])
if __name__=='__main__':raise SystemExit(main())
