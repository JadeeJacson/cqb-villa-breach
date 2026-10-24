"""Resolve ONLY files explicitly reconciled against main in this integration slice."""
import subprocess
allowed = {'scripts/fps/fps_director.gd','scripts/fps/core/fps_state_machine.gd',
           'scripts/weapons/weapon_data.gd','scripts/weapons/weapon_manager.gd',
           'tests/verify_fps_director.gd','scripts/weapons/labs/cs01_candidate_asset.gd',
           'tests/test_cs01_asset.gd'}
files=subprocess.check_output(['git','diff','--name-only','--diff-filter=U'],text=True).splitlines()
if not files or not set(files)<=allowed:
    raise SystemExit('Unexpected merge conflicts; refusing automatic resolution: '+repr(files))
for f in files:
    subprocess.run(['git','checkout','--ours','--',f],check=True)
    subprocess.run(['git','add','--',f],check=True)
