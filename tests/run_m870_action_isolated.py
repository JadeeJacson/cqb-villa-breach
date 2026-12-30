#!/usr/bin/env python3
"""Run the actual asset-independent M870 machine, NOT full-project acceptance."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from run_regression import assess

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', required=True)
    args = parser.parse_args()
    engine = shutil.which(args.godot)
    if not engine:
        parser.error('Godot executable not found')
    version = subprocess.check_output([engine, '--version'], text=True, encoding="utf-8", timeout=15).strip()
    if not version.startswith('4.7.2.stable'):
        parser.error('Expected Godot 4.7.2 stable; got ' + version)
    with tempfile.TemporaryDirectory(prefix='m870-action-contract-') as directory:
        project = Path(directory)
        (project / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="M870 action contract only"\n')
        for relative in ['scripts/fps/shotgun/m870_action_machine.gd', 'tests/verify_m870_action_machine.gd']:
            destination = project / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, destination)
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING='1', XDG_DATA_HOME=str(project / 'user'))
        try:
            run = subprocess.run([engine, '--headless', '--path', str(project), '--script',
                                  'res://tests/verify_m870_action_machine.gd'],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 text=True, encoding="utf-8", timeout=30, env=env)
            print(run.stdout, end='')
            result = assess('m870_action_machine', run.returncode, run.stdout)
        except subprocess.TimeoutExpired:
            result = assess('m870_action_machine', 124, '', timed_out=True)
        result.update(engine=version, scope='isolated_actual_action_machine_only')
        print(json.dumps(result, ensure_ascii=False))
        return int(not result['passed'])

if __name__ == '__main__':
    raise SystemExit(main())
