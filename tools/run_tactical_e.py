#!/usr/bin/env python3
"""Production actors and real physics, NOT whole-villa or graphical acceptance."""
import argparse, hashlib, json, os, pathlib, re, subprocess, time
ROOT = pathlib.Path(__file__).resolve().parents[1]
SPECS = {"effects": ("production_effects", "TACTICAL-E-PRODUCTION-DONE", 20), "buddy": ("buddy_lifecycle", "TACTICAL-E-BUDDY-DONE", 22), "vision": ("vision_contract", "TACTICAL-E-VISION-DONE", 28), "throw": ("throw_lifecycle", "TACTICAL-E-THROW-DONE", 19)}
def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot', required=True); p.add_argument('--output', required=True)
    p.add_argument('--suites', nargs='+', choices=SPECS, default=list(SPECS))
    a = p.parse_args(); out = pathlib.Path(a.output).resolve()
    if out == ROOT or ROOT in out.parents: p.error('output must be outside project')
    out.mkdir(parents=True, exist_ok=True)
    version = subprocess.check_output([a.godot, '--version'], text=True, encoding="utf-8").strip()
    if version != '4.7.2.stable.official.ed1daf0bf': p.error('requires pinned official Godot 4.7.2')
    report = {'engine': version, 'scope': __doc__, 'suites': [], 'source_sha256': {str(f.relative_to(ROOT)): hashlib.sha256(f.read_bytes()).hexdigest() for d in ['scripts','tests/tactics'] for f in (ROOT/d).rglob('*.gd')}}
    for name in a.suites:
        scene, marker, expected = SPECS[name]; began=time.monotonic()
        env = dict(os.environ, XDG_DATA_HOME=str(out/name/'user'), XDG_CONFIG_HOME=str(out/name/'config'))
        try:
            r = subprocess.run([a.godot,'--headless','--path',str(ROOT),'res://tests/tactics/'+scene+'.tscn'], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", timeout=100)
            text, code = r.stdout, r.returncode
        except subprocess.TimeoutExpired as e:
            text=(e.stdout or b'').decode(errors='replace');code=124
        (out/(name+'.log')).write_text(text)
        markers=re.findall(r'\['+re.escape(marker)+r'\] checks=(\d+) failures=(\d+)',text)
        errors=len(re.findall(r'(?m)^(?:SCRIPT ERROR|ERROR):',text));warnings=len(re.findall(r'(?m)^WARNING:',text))
        passed=code==0 and errors==0 and warnings==0 and markers==[(str(expected),'0')]
        row=dict(suite=name,passed=passed,exit_code=code,errors=errors,warnings=warnings,completion=markers,seconds=round(time.monotonic()-began,2))
        report['suites'].append(row);print(json.dumps(row),flush=True)
    report['passed']=all(x['passed'] for x in report['suites'])
    (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n')
    return 0 if report['passed'] else 1
if __name__=='__main__':raise SystemExit(main())
