"""Copy a COMPLETE repository to an isolated real-actor lab. No stubs or downloads.
Not executed/accepted in the partial-source build environment. Requires disk space.
Usage: python tools/depot_reset/production_fixture.py --output /outside/project/lab
Then: godot --path /outside/project/lab --editor --headless --quit
      godot --path /outside/project/lab
The source project, its default scene and career directory are never modified.
"""
from pathlib import Path
import argparse,shutil,re
p=argparse.ArgumentParser();p.add_argument('--output',required=True);a=p.parse_args()
root=Path(__file__).resolve().parents[2];out=Path(a.output).resolve()
if out==root or root in out.parents or out in root.parents:raise SystemExit('output must not overlap source tree')
if out.exists():raise SystemExit('output must be a new directory')
required=['project.godot','assets','scripts/player/player.gd','scripts/ai/buddy.gd','scripts/fps/fps_director.gd']
for rel in required:
 if not (root/rel).exists():raise SystemExit('full repository required: missing '+rel)
shutil.copytree(root,out,ignore=shutil.ignore_patterns('.git','.godot','__pycache__','builds','exports','*.pyc'))
path=out/'project.godot';text=path.read_text()
text=re.sub(r'^run/main_scene=.*$', 'run/main_scene="res://scenes/dev/depot_reset_production_lab.tscn"',text,flags=re.M)
text=text.replace('[application]','[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir="VillaBreachDepotResetLab"',1)
path.write_text(text)
print('Experimental full-repository copy:',out)
print('NOT ACCEPTED: import, production doors/AI/player, scoring bridge and GPU tests remain required.')
