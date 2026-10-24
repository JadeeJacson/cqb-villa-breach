"""Make a non-overlapping real-actor lab copy; never mutate the source project.
Preflight checks known runtime resources, not a substitute for engine import/smoke.
Usage: python tools/depot_reset/production_fixture.py --output /outside/project/lab
Then: python tools/depot_reset/run_production_check.py --project /outside/project/lab --godot /path/to/godot --output /outside/project/report
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import shutil

LAB_DIR = 'VillaBreachDepotResetLab'
SCENE = 'res://scenes/dev/depot_reset_production_lab.tscn'
REQUIRED = (
    'project.godot', 'scenes/dev/depot_reset_production_lab.tscn',
    'scenes/dev/depot_reset_mission.tscn',
    'scripts/world/depot_reset/mission.gd',
    'scripts/world/depot_reset/mission_rules.gd',
    'scripts/world/depot_reset/mission_manager.gd',
    'scripts/world/depot_reset/mission_hud.gd',
    'scripts/world/depot_reset/combat_contract.gd',
    'scripts/world/depot_reset/mission_director.gd',
    'scripts/world/depot_reset/mission_contract.gd',
    'scripts/world/depot_reset/flow_contract.gd',
    'scripts/world/depot_reset/player_contract.gd',
    'scripts/world/depot_reset/buddy_contract.gd',
    'scripts/world/depot_reset/surface.gdshader',
    'scripts/core/game_manager.gd', 'scripts/ui/hud.gd',
    'scripts/ui/results.gd', 'scripts/ui/pause_menu.gd',
    'scripts/world/depot_reset/production_builder.gd',
    'scripts/world/depot_reset/geometry.gd', 'scripts/world/door.gd',
    'scripts/player/player.gd', 'scripts/ai/enemy.gd', 'scripts/ai/buddy.gd',
    'scripts/ai/hostage.gd', 'scripts/world/evidence.gd',
    'scripts/fps/fps_director.gd', 'scripts/fps/ak/fps_ak_v4_view.gd',
    'scripts/characters/locomotion/gameplay_rig.gd',
    'assets/fps/ak/hands_v4/arms_ads.gltf',
    'assets/fps/ak/hands_v3/grip_shapes.json',
    'assets/fps/ak/hands_v3/support_grip.json',
    'assets/characters/hold/prop-contract.json',
    'assets/models/weapons/realism_v1/ak/interface.json',
    'assets/models/weapons/realism_v1/ak/core.gltf',
    'assets/models/weapons/realism_v1/ak/magazine.gltf',
    'assets/models/weapons/realism_v1/ak/furniture.gltf',
    'assets/models/weapons/realism_v1/ak/foreend.gltf',
    'assets/models/weapons/realism_v1/ak/optic.gltf',
    'assets/fps/ak/hands_v4/grip_shapes.json',
    'assets/fps/ak/hands_v4/support_grip.json',
    'data/levels/depot_reset.json', 'data/art/depot_reset_recipes.json',
    'fonts/NotoSansSC-Regular.ttf', 'fonts/NotoSansSC-Bold.ttf',
)


def configure(text):
    """Edit application section only, replacing keys rather than duplicating them."""
    sections = list(re.finditer(r'^\[([^\]\r\n]+)\][ \t]*\r?$', text, re.M))
    current = next((x for x in sections if x[1] == 'application'), None)
    if current is None:
        raise ValueError('project.godot has no [application] section')
    following = next((x.start() for x in sections if x.start() > current.start()), len(text))
    body = text[current.end():following]
    keys = ('run/main_scene', 'config/use_custom_user_dir',
            'config/custom_user_dir_name', 'config/custom_user_dir')
    for key in keys:
        body = re.sub(r'^' + re.escape(key) + r'[ \t]*=.*(?:\n|$)', '', body, flags=re.M)
    settings = ('\nrun/main_scene="' + SCENE + '"\n'
                'config/use_custom_user_dir=true\n'
                'config/custom_user_dir_name="' + LAB_DIR + '"\n')
    return text[:current.end()] + settings + body.lstrip("\r\n") + text[following:]


def preflight(root):
    """Check known resources + authored hold manifests before copying anything."""
    root = Path(root).resolve()
    failures = ['missing ' + rel for rel in REQUIRED if not (root / rel).is_file()]
    manifests = [('assets/characters/hold/manifest.json', 'modules'),
                 ('assets/characters/hold/animations.json', 'clips')]
    for rel, key in manifests:
        path = root / rel
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            entries = data[key]
            entries = list(entries.values()) if isinstance(entries, dict) else entries
            if not isinstance(entries, list) or not entries:
                raise ValueError('empty/invalid ' + key)
            for entry in entries:
                resource = (path.parent / entry['path']).resolve()
                if not resource.is_relative_to(root):
                    failures.append('outside source tree: ' + rel)
                    continue
                if not resource.is_file():
                    failures.append('missing ' + str(resource.relative_to(root)))
                elif entry.get('sha256') and hashlib.sha256(resource.read_bytes()).hexdigest() != entry['sha256']:
                    failures.append('changed authored resource: ' + str(resource.relative_to(root)))
        except (OSError, ValueError, TypeError, KeyError) as exc:
            failures.append('invalid ' + rel + ': ' + str(exc))
    return failures


def make_fixture(root, out):
    root, out = Path(root).resolve(), Path(out).resolve()
    if out == root or root in out.parents or out in root.parents:
        raise ValueError('output must not overlap source tree')
    if out.exists():
        raise ValueError('output must be a new directory')
    failures = preflight(root)
    if failures:
        raise ValueError('runtime resource preflight failed:\n' + '\n'.join(failures))
    configured = configure((root / 'project.godot').read_text(encoding="utf-8"))
    shutil.copytree(root, out, ignore=shutil.ignore_patterns(
        '.git', '.godot', '__pycache__', 'builds', 'exports', '*.pyc'))
    (out / 'project.godot').write_text(configured)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True)
    args = parser.parse_args()
    try:
        out = make_fixture(Path(__file__).resolve().parents[2], args.output)
    except (OSError, ValueError) as exc:
        parser.exit(2, str(exc) + '\n')
    print('Experimental lab copy:', out)
    print('Preflight is NOT engine acceptance. Original project and career are unchanged.')


if __name__ == '__main__':
    main()
