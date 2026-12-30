#!/usr/bin/env python3
"""Scoped production stair recovery tests, not full-module/GPU acceptance."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
SPECS = {
    'stair_stall_hop': ('character_gameplay', 'STAIR-STALL-HOP', 31),
    'stair_continuous_hop': ('character_gameplay', 'STAIR-CONTINUOUS-HOP', 14),
    'operator_stair_jump_input': ('character_gameplay', 'OPERATOR-STAIR-INPUT', 10),
    'stair_hop_death_handoff': ('character_gameplay', 'STAIR-HOP-DEATH', 22),
    'stair_hop_downed': ('character_gameplay', 'STAIR-HOP-DOWNED', 11),
    'door_turn_recovery': ('character_gameplay', 'DOOR-TURN-RECOVERY', 11),
    'all_bots_doors': ('character_gameplay', 'ALL-BOTS-DOORS', 57),
    'verify_operator_door_recovery': ('villa_round2', 'OPERATOR_DOOR_DONE', 9),
}
ENGINE_DIAGNOSTIC = re.compile(r'(?m)^(?:SCRIPT ERROR|Parse Error|Compile Error|ERROR|WARNING):.*$')

def assess(code, text, marker, expected):
    prefix = re.escape(marker) if marker == 'OPERATOR_DOOR_DONE' else r'\[' + re.escape(marker) + r'\]'
    matches = re.findall(r'(?m)^' + prefix + r' checks=(\d+) (?:failed|failures)=(\d+)\s*$', text)
    diagnostics = ENGINE_DIAGNOSTIC.findall(text)
    passed = code == 0 and not diagnostics and len(matches) == 1 and tuple(map(int, matches[0])) == (expected, 0)
    return {'passed': passed, 'exit': code, 'counts': matches, 'expected_checks': expected, 'diagnostics': diagnostics}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', required=True)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--no-import', action='store_true', help='Only after successful editor import')
    args = parser.parse_args()
    version = subprocess.check_output([args.godot, '--version'], text=True, encoding="utf-8").strip()
    if not version.startswith('4.7.2.stable.official.'):
        raise SystemExit('Requires official Godot4.7.2.stable; got ' + version)
    out = args.output.resolve()
    if out == ROOT or ROOT in out.parents:
        raise SystemExit('Output/profile must be outside the project')
    out.mkdir(parents=True, exist_ok=True)
    env = os.environ | {'GODOT_SILENCE_ROOT_WARNING': '1', 'XDG_DATA_HOME': str(out/'profile/data'),
                        'XDG_CONFIG_HOME': str(out/'profile/config'), 'XDG_CACHE_HOME': str(out/'profile/cache')}
    inputs = ['scripts/ai/stair_stall_hop.gd', 'scripts/ai/enemy.gd', 'scripts/ai/buddy.gd',
              'tests/villa_round2/play_full_mission.gd'] + ['tests/'+folder+'/'+name+'.gd' for name,(folder,_,_) in SPECS.items()]
    fingerprint = lambda: {p: hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in inputs}
    before = fingerprint()
    results = []
    def execute(name, entry, timeout):
        start = time.monotonic()
        path = out/(name+'.log')
        with path.open('w') as f:
            try:
                code = subprocess.run([args.godot, '--headless', '--fixed-fps', '60', '--path', str(ROOT)] + entry,
                                      env=env, stdout=f, stderr=subprocess.STDOUT, timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = 124
        return code, path.read_text(encoding="utf-8"), round(time.monotonic()-start, 2)
    if not args.no_import:
        code, text, seconds = execute('import', ['--editor', '--import'], 120)
        diagnostics = ENGINE_DIAGNOSTIC.findall(text)
        row = {'name': 'import', 'exit': code, 'seconds': seconds, 'diagnostics': diagnostics,
               'passed': code == 0 and not diagnostics}
        results.append(row)
        print(json.dumps(row), flush=True)
    if all(r['passed'] for r in results):
        for name, (folder, marker, expected) in SPECS.items():
            code, text, seconds = execute(name, ['res://tests/'+folder+'/'+name+'.tscn'], 120)
            row = {'name': name, 'seconds': seconds} | assess(code, text, marker, expected)
            results.append(row)
            print(json.dumps(row), flush=True)
    unchanged = before == fingerprint()
    summary = {'scope': 'bounded stair recovery, production actors/operator input', 'engine': version,
               'source_sha256': before, 'source_unchanged': unchanged, 'results': results,
               'passed': unchanged and all(r['passed'] for r in results) and len(results) == len(SPECS)+(not args.no_import)}
    (out/'summary.json').write_text(json.dumps(summary, indent=2))
    raise SystemExit(0 if summary['passed'] else 1)

if __name__ == '__main__':
    main()
