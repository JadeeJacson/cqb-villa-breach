"""Run real engine checks in a clean temporary project, never touching saves/autoloads.
These are geometry/capsule tests, NOT production Player/Buddy acceptance.
"""
import argparse,pathlib,tempfile,subprocess,shutil,re
ROOT=pathlib.Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser();p.add_argument('--godot',required=True);args=p.parse_args()
engine=str(pathlib.Path(args.godot).resolve()) if pathlib.Path(args.godot).exists() else args.godot
version=subprocess.check_output([engine,'--version'],text=True, encoding="utf-8").strip()
if not version.startswith('4.7.2.stable.official.'):
    raise SystemExit('Expected official Godot 4.7.2, got '+version)
with tempfile.TemporaryDirectory(prefix='mall-reset-check-') as temp:
    lab=pathlib.Path(temp)
    (lab/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Mall Isolated Geometry Checks"\nconfig/features=PackedStringArray("4.7")\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    copies={
      'scripts/world/level_definition.gd':'scripts/world/level_definition.gd',
      'scripts/world/mall_reset/site/site_builder.gd':'site/site_builder.gd',
      'scripts/world/mall_reset/site/site_door.gd':'site/site_door.gd',
      'data/levels/mall_reset/mall_reset.level.json':'mall.level.json',
      'data/levels/mall_reset/mall_reset.geometry.json':'data/mall.geometry.json',
      'tests/mall_reset/native_contract.gd':'verify.gd',
      'tests/mall_reset/physics_geometry.gd':'verify_physics.gd',
    }
    for source,dest in copies.items():
        q=lab/dest;q.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(ROOT/source,q)
    def run(extra,marker=None):
        result=subprocess.run([engine,'--headless','--path',str(lab)]+extra,text=True, encoding="utf-8",stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=180)
        print(result.stdout,end='')
        if result.returncode or re.search(r'(SCRIPT ERROR|^ERROR:|FAIL )',result.stdout,re.M):
            raise SystemExit('Engine check failed')
        if marker and marker not in result.stdout:raise SystemExit('Missing success marker '+marker)
    run(['--editor','--import'])
    run(['--script','res://verify.gd'],'MALL_NATIVE_CONTRACT_COMPLETE checks=21 failed=0')
    run(['--fixed-fps','60','--script','res://verify_physics.gd'],'MALL_PHYSICS_COMPLETE checks=354 failed=0')
