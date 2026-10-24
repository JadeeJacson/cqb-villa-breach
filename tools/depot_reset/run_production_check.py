"""Run 4.7.2 import + real-actor smoke, retaining failure logs and exit status.
Never treats an exit-0/printed STARTED marker as sufficient acceptance.
The project must be an isolated production_fixture copy; not the main project.
"""
from pathlib import Path
import argparse
import json
import os
import re
import subprocess
import sys
import time

VERSION = '4.7.2.stable.official.ed1daf0bf'
START = 'DEPOT_PRODUCTION_LAB_STARTED '
END = 'DEPOT_PRODUCTION_LAB_SMOKE_END '


def evaluate(code, log, smoke=False):
    failures = []
    if code != 0:
        failures.append('process_exit=' + str(code))
    if re.search(r'(?m)^\s*(?:SCRIPT ERROR:|ERROR:|USER ERROR:|SHADER ERROR:|Fatal:)', log):
        failures.append('engine_error_in_log')
    if smoke and (START not in log or END not in log):
        failures.append('missing_smoke_markers')
    return failures


def run_stage(command, path, timeout, env):
    started = time.monotonic()
    with path.open('w') as stream:
        proc = subprocess.Popen(command, stdout=stream, stderr=subprocess.STDOUT, env=env)
        try:
            code = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            stream.write('\nHARNESS_TIMEOUT\n')
            code = 124
    return code, round(time.monotonic() - started, 3), path.read_text(errors='replace')


def main():
    from production_fixture import configure
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', required=True)
    parser.add_argument('--godot', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--timeout', type=int, default=180)
    args = parser.parse_args()
    root = Path(args.project).resolve()
    output = Path(args.output).resolve()
    if output == root or root in output.parents or output in root.parents or output.exists():
        parser.error('output must be new and outside the project tree')
    text = (root / 'project.godot').read_text(encoding="utf-8")
    # Exact effective configuration, not merely matching a comment/string.
    if text != configure(text):
        parser.error('project must be configured by production_fixture.py')
    version = subprocess.run([args.godot, '--version'], capture_output=True, text=True, encoding="utf-8", timeout=15)
    if version.returncode != 0 or version.stdout.strip() != VERSION:
        parser.error('requires official ' + VERSION + '; got ' + version.stdout.strip())
    output.mkdir(parents=True)
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING='1', NO_COLOR='1')
    # Additional containment for all autoloads, before the scene guard can run.
    env['XDG_DATA_HOME'] = str(output / 'user-data')
    env['APPDATA'] = str(output / 'user-data')
    env['LOCALAPPDATA'] = str(output / 'user-data-local')
    base = [args.godot, '--headless', '--rendering-method', 'gl_compatibility', '--path', str(root)]
    report = {'engine': version.stdout.strip(), 'project': str(root), 'stages': [],
              'scope': 'Import and idle real-actor startup only. NOT gameplay, mission or GPU acceptance.'}
    for name, suffix in [('import', ['--editor', '--import']),
                         ('smoke', ['--', '--depot-smoke'])]:
        code, elapsed, log = run_stage(base + suffix, output / (name + '.log'), args.timeout, env)
        failures = evaluate(code, log, name == 'smoke')
        report['stages'].append({'name': name, 'exit': code, 'seconds': elapsed, 'failures': failures})
        if failures:
            break
    report['ok'] = len(report['stages']) == 2 and all(not s['failures'] for s in report['stages'])
    (output / 'report.json').write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
    return 0 if report['ok'] else 1


if __name__ == '__main__':
    sys.exit(main())
