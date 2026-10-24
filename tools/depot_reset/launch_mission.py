"""Build a non-overlapping isolated copy and launch the complete depot mission.
Never changes source project.godot or the default warehouse selection.
"""
from pathlib import Path
import argparse
import subprocess
import tempfile
from production_fixture import make_fixture

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument('--output', type=Path)
    parser.add_argument('--godot', required=True)
    args = parser.parse_args()
    def launch(output):
        root = make_fixture(args.source, output)
        return subprocess.call([args.godot, '--path', str(root),
            'res://scenes/dev/depot_reset_mission.tscn'])
    if args.output:
        return launch(args.output)
    with tempfile.TemporaryDirectory(prefix='depot-mission-') as temp:
        return launch(Path(temp) / 'project')

if __name__ == '__main__':
    raise SystemExit(main())
