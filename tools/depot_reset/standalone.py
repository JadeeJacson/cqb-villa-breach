"""Assemble a clean spatial fixture from the SAME source/data, without CQB stubs.
Usage: python tools/depot_reset/standalone.py --output /outside/project/depot
This tests geometry and proxy bodies, not production AI or player controls.
"""
from pathlib import Path
import argparse,shutil
p=argparse.ArgumentParser();p.add_argument('--output',required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[2];out=Path(a.output).resolve()
if out==root or root in out.parents:raise SystemExit('output must be outside source project')
for d in ['scripts/world/depot_reset','data/levels','data/art']:
 src=root/d
 if d.startswith('data/'):
  paths=[src/('depot_reset.json' if d.endswith('levels') else 'depot_reset_recipes.json')]
 else:paths=[src/n for n in ['geometry.gd','preview_door.gd','preview.gd','verify.gd','production_builder.gd']]
 for src in paths:
  dst=out/src.relative_to(root);dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
for rel in ['scripts/world/level_definition.gd','scenes/dev/depot_reset_preview.tscn','scenes/dev/depot_reset_verify.tscn']:
 src=root/rel;dst=out/rel;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst)
(out/'project.godot').write_text('''config_version=5
[application]
config/name="North Depot — spatial fixture (not full CQB)"
run/main_scene="res://scenes/dev/depot_reset_preview.tscn"
[display]
window/size/viewport_width=1280
window/size/viewport_height=720
[rendering]
renderer/rendering_method="gl_compatibility"
textures/default_filters/use_nearest_mipmap_filter=false
''')
print('Clean fixture:',out)
