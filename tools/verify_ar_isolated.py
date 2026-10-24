"""Reproduce scoped native AR regressions from a COMPLETE checkout, not full-game QA.
Copies production sources/assets verbatim; no fake replacements for those paths.
Gameplay/player/manager doubles live explicitly under tests/verify_fps_director.gd.
"""
import argparse,hashlib,json,pathlib,re,shutil,subprocess,tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
SUITES=[
 ('asset',['--script','res://tests/ar/verify_ar_asset.gd'],'AR_ASSET_DONE'),
 ('fps',['res://tests/ar/verify_ar_fps.tscn'],'[AR-FPS]'),
 ('stock',['--script','res://tests/ar/verify_ar_stock.gd'],'[AR-STOCK]'),
 ('optics',['res://tests/ar/verify_ar_optics.tscn'],'[AR-OPTICS]'),
 ('multislot',['res://tests/ar/verify_ar_multislot.tscn'],'[AR-MULTISLOT]'),
 ('data',['--script','res://tests/ar/verify_ar_data.gd'],'[AR-DATA]'),
 ('director',['res://tests/verify_fps_director.tscn'],'[FPS-DIRECTOR]'),
 ('state',['res://tests/verify_fps_state.tscn'],'[FPS-STATE]'),
 ('pose',['res://tests/verify_fps_pose.tscn'],'[FPS-POSE]'),
 ('hand',['res://tests/verify_fps_hand_action.tscn'],'[FPS-HAND]'),
 ('cs01',['res://tests/cs01/verify_cs01_fps.tscn'],'[CS01-FPS]'),
 ('cs01_multislot',['res://tests/cs01/verify_cs01_multislot.tscn'],'[CS01-MULTISLOT]'),
]
def main():
 p=argparse.ArgumentParser();p.add_argument('--godot',required=True);p.add_argument('--output');a=p.parse_args()
 godot=str(pathlib.Path(a.godot).resolve())
 version=subprocess.check_output([godot,'--version'],text=True, encoding="utf-8").strip()
 if not version.startswith('4.7.2.'):raise RuntimeError('Godot 4.7.2 required; got '+version)
 out=pathlib.Path(a.output or tempfile.mkdtemp(prefix='cqb-ar-qa-')).resolve();out.mkdir(parents=True,exist_ok=True)
 project=out/'project'
 if project.exists():raise RuntimeError('Use a fresh output directory: '+str(out))
 project.mkdir();paths=(ROOT/'docs/qa/ar-closeout-20261024/dependency-manifest.txt').read_text(encoding="utf-8").splitlines();fingerprints={}
 for rel in paths:
  path=pathlib.Path(rel)
  if path.is_absolute() or '..' in path.parts:raise RuntimeError('Unsafe manifest path')
  source=ROOT/path;dest=project/path
  if not source.is_file():raise FileNotFoundError(source)
  dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,dest)
  fingerprints[rel]=hashlib.sha256(source.read_bytes()).hexdigest()
  uid=source.with_suffix(source.suffix+'.uid')
  if uid.exists():shutil.copy2(uid,dest.with_suffix(dest.suffix+'.uid'))
 (project/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Scoped AR dependency closure - not full game"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 (out/'inputs.json').write_text(json.dumps(fingerprints,indent=2)+'\n')
 result={'engine':version,'scope':'dependency closure, real runtime sources/assets, gameplay doubles; NOT full game','suites':{}}
 def run(name,args,marker=None):
  cmd=[godot,'--headless','--path',str(project),*args]
  try:
   proc=subprocess.run(cmd,text=True, encoding="utf-8",stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=240)
   text=proc.stdout;ok=proc.returncode==0 and not re.search(r'(^|\n)(SCRIPT ERROR:|ERROR:)',text)
   ok=ok and (marker is None or marker in text)
   if marker:ok=ok and ('failed=0' in text or '"failures":[]' in text)
  except subprocess.TimeoutExpired as e:text=str(e.stdout);ok=False
  (out/(name+'.log')).write_text(text)
  result['suites'][name]={'ok':bool(ok),'command':cmd}
  (out/'result.json').write_text(json.dumps(result,indent=2)+'\n')
  print(name,'PASS' if ok else 'FAIL',flush=True)
  if not ok:raise RuntimeError(name+' failed; inspect '+str(out/(name+'.log')))
 run('import',['--editor','--import'])
 for name,args,marker in SUITES:run(name,args,marker)
 result['result']='PASS - scoped suites only';(out/'result.json').write_text(json.dumps(result,indent=2)+'\n')
 print('AR_ISOLATED_DONE',out)
if __name__=='__main__':main()
