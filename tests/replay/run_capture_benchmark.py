#!/usr/bin/env python3
"""Alternating native A/B capture benchmark, never a hardware acceptance gate.
--before must be a preserved genuine replay source DIRECTORY, not an emulated algorithm.
Each fresh Godot process warms up 600 samples/case then records 1800/case.
No thresholds, samples, warnings or runs are silently dropped. Raw CSVs are immutable.
"""
import argparse,hashlib,json,os,re,shutil,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|Unicode parsing error|(?m:^ERROR:)')
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--before',required=True,type=Path);p.add_argument('--output',required=True,type=Path);p.add_argument('--repeats',type=int,default=5);a=p.parse_args()
    out=a.output.resolve()
    if out.is_relative_to(ROOT) or (out.exists() and any(out.iterdir())):p.error('Use fresh output outside project')
    if a.repeats<2 or a.repeats>10:p.error('Use 2..10 paired repeats')
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
    if not version.startswith('4.7.2.stable.official.'):p.error('Official Godot 4.7.2 required')
    out.mkdir(parents=True,exist_ok=True)
    sources={'before':a.before,'after':ROOT/'scripts/replay'}
    if not all((directory/'replay_recorder.gd').is_file() and (directory/'replay_format.gd').is_file() for directory in sources.values()):p.error('Provide full replay source directories')
    report=dict(engine=version,scope='synthetic_capture_only_no_game_or_hardware_acceptance',repeats=a.repeats,source_sha256={k:{name:hashlib.sha256((v/name).read_bytes()).hexdigest() for name in ['replay_recorder.gd','replay_format.gd']} for k,v in sources.items()},runs=[])
    for repeat in range(a.repeats):
        order=['before','after'] if repeat%2==0 else ['after','before']
        for variant in order:
            directory=out/f'{repeat:02d}-{variant}';directory.mkdir()
            with tempfile.TemporaryDirectory(prefix='cqb-capture-bench-') as tmp:
                root=Path(tmp);(root/'scripts/replay').mkdir(parents=True);(root/'tests').mkdir()
                (root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB Capture Benchmark"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
                for source in sources[variant].glob('*.gd'):shutil.copyfile(source,root/'scripts/replay'/source.name)
                shutil.copyfile(ROOT/'tests/replay/benchmark_capture.gd',root/'tests/benchmark.gd')
                env=dict(os.environ,GODOT_SILENCE_ROOT_WARNING='1',XDG_DATA_HOME=str(directory/'user'),CQB_BENCH_OUTPUT=str(directory),CQB_BENCH_VARIANT=variant,CQB_BENCH_REPEAT=str(repeat))
                try:
                    r=subprocess.run([a.godot,'--headless','--path',str(root),'--script','res://tests/benchmark.gd'],capture_output=True,text=True, encoding="utf-8",timeout=60,env=env);code=r.returncode;text=r.stdout+r.stderr
                except subprocess.TimeoutExpired:code=124;text='TIMEOUT\n'
                (directory/'engine.log').write_text(text)
                result=dict(variant=variant,repeat=repeat,exit_code=code,engine_errors=len(ERROR.findall(text)),passed=code==0 and not ERROR.search(text) and text.count('REPLAY-CAPTURE-BENCH measured=3600 failed=0')==1)
                report['runs'].append(result)
                (out/'manifest.json').write_text(json.dumps(report,indent=2)+'\n')
                if not result['passed']:print(json.dumps(result));return 1
    print(json.dumps(dict(runs=len(report['runs']),all_completed=True,output=str(out))));return 0
if __name__=='__main__':raise SystemExit(main())