"""Official-engine clean import, startup, objectives/escort, flow, Player routes,
Buddy follow and combat-chain contracts, plus the separate proxy geometry suite.
Scripted actions are not human blind-play, balance or target-GPU acceptance.
"""
from pathlib import Path
import argparse
import json
import os
import subprocess
from production_fixture import configure
from run_production_check import VERSION, evaluate, run_stage

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', type=Path, required=True)
    parser.add_argument('--godot', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    root, out = args.project.resolve(), args.output.resolve()
    if out.exists() or out == root or root in out.parents or out in root.parents:
        parser.error('output must be new and non-overlapping')
    text = (root / 'project.godot').read_text(encoding="utf-8")
    if configure(text) != text:
        parser.error('requires isolated production_fixture project')
    v = subprocess.run([args.godot, '--version'], capture_output=True, text=True, encoding="utf-8", timeout=15)
    if v.returncode or v.stdout.strip() != VERSION:
        parser.error('requires official ' + VERSION)
    out.mkdir(parents=True)
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING='1', NO_COLOR='1',
        XDG_DATA_HOME=str(out / 'user-data'), APPDATA=str(out / 'user-data'),
        LOCALAPPDATA=str(out / 'user-data-local'))
    base = [args.godot, '--headless', '--rendering-method', 'gl_compatibility', '--path', str(root)]
    scene = 'res://scenes/dev/depot_reset_mission.tscn'
    report = {'engine':VERSION, 'scope':__doc__, 'stages':[]}
    stages = [('import',['--editor','--import'],120,''),
        ('smoke',[scene,'--','--depot-mission-smoke'],120,'DEPOT_MISSION_SMOKE_END'),
        ('contract',[scene,'--','--depot-mission-contract'],260,'DEPOT_MISSION_CONTRACT checks='),
        ('flow',[scene,'--','--depot-flow-contract'],120,'DEPOT_FLOW_CONTRACT checks='),
        ('player',['--fixed-fps','60',scene,'--','--depot-player-contract'],360,'DEPOT_PLAYER_CONTRACT checks='),
        ('buddy',['--fixed-fps','60',scene,'--','--depot-buddy-contract'],360,'DEPOT_BUDDY_CONTRACT checks='),
        ('combat',['--fixed-fps','60',scene,'--','--depot-combat-contract'],120,'DEPOT_COMBAT_CONTRACT checks='),
        ('space',['--fixed-fps','60','res://scenes/dev/depot_reset_verify.tscn'],120,'DEPOT_RESET_VERIFY checks=')]

    for name, suffix, timeout, marker in stages:
        code, seconds, log = run_stage(base + suffix, out / (name + '.log'), timeout, env)
        failures = evaluate(code, log)
        if marker and marker not in log:
            failures.append('missing stage marker')
        report['stages'].append(dict(name=name, exit=code, seconds=seconds, failures=failures))
        if failures:
            break
    report['ok'] = len(report['stages']) == len(stages) and all(not s['failures'] for s in report['stages'])
    (out / 'report.json').write_text(json.dumps(report, indent=2)+'\n')
    print(json.dumps(report, indent=2))
    return 0 if report['ok'] else 1

if __name__ == '__main__':
    raise SystemExit(main())
