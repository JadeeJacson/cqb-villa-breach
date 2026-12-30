"""Restore a deliberately minimal QA project, never rewrite production project.godot.
Runs exact available production gameplay scripts; omits menu/achievement UI only.
Not a full clone or complete-game test. New room code itself works in the full repo.
"""
from pathlib import Path
import shutil,sys,json,hashlib
root=Path(__file__).resolve().parents[2];target=Path(sys.argv[1]).resolve()
assert not target.is_relative_to(root)
target.mkdir(exist_ok=True,parents=True)
for folder in ['scripts','assets/environment/villa_rooms','data/levels/villa_rooms','scenes/dev/villa_rooms','tests/villa_rooms']:
 for p in (root/folder).rglob('*'):
  if not p.is_file() or p.suffix not in ['.gd','.gltf','.json','.tscn','.py']:continue
  if p.relative_to(root).as_posix() in ['scripts/core/achievements.gd','scripts/ui/ui_kit.gd']:continue
  dst=target/p.relative_to(root);dst.parent.mkdir(exist_ok=True,parents=True);shutil.copy2(p,dst)
project=root.joinpath('project.godot').read_text(encoding="utf-8")
project='\n'.join(l for l in project.splitlines() if not l.startswith(('Achievements=','config/icon=','run/main_scene=')))
(target/'project.godot').write_text(project+'\n')
manifest={str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in root.joinpath('scripts').rglob('*.gd') if 'villa_rooms' not in p.parts}
(target/'fixture_provenance.json').write_text(json.dumps({'scope':'No menus, achievements/UI, tasks or public villa. Original gameplay code bytes copied unchanged.','script_sha256':manifest},indent=2))
print('PREPARED_ISOLATED_FIXTURE',target)
