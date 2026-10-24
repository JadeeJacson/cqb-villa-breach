#!/usr/bin/env python3
"""Reproduce isolated motel import/native/render QA without changing project.godot.
NOT a replacement for the game's compile/verify/ops/ui suites.
"""
import argparse,hashlib,json,os,pathlib,shutil,subprocess,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
def blob(path):
 b=path.read_bytes();return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--godot',required=True);ap.add_argument('--workdir',type=pathlib.Path,required=True);ap.add_argument('--contract-file',type=pathlib.Path,default=ROOT/'scripts/world/level_definition.gd');ap.add_argument('--report',type=pathlib.Path,default=ROOT/'docs/qa/motel-ring/native-preview.json');ap.add_argument('--render',action='store_true');a=ap.parse_args()
 engine=str(pathlib.Path(a.godot).resolve());version=subprocess.check_output([engine,'--version'],text=True, encoding="utf-8").strip()
 if not version.startswith('4.7.2.stable.'):raise SystemExit('Godot 4.7.2 stable required, got '+version)
 if blob(a.contract_file)!='695dc77f334597e1dfac4b9000d88ff938c73122':raise SystemExit('LevelDefinition changed: review contract pin before accepting new results')
 work=a.workdir.resolve()
 if work==ROOT or ROOT in work.parents:raise SystemExit('Use a separate workdir outside the repository')
 marker=work/'.motel-preview-qa'
 if work.exists() and any(work.iterdir()) and not marker.exists():raise SystemExit('Workdir must be empty or owned by this tool')
 work.mkdir(parents=True,exist_ok=True);marker.write_text('owned isolated motel QA\n');project=work/'project'
 if project.exists():shutil.rmtree(project)
 project.mkdir()
 folders=['scripts/motel_ring','assets/motel_ring','data/levels/motel_ring','tests/motel_ring']
 for folder in folders:shutil.copytree(ROOT/folder,project/folder,ignore=shutil.ignore_patterns('__pycache__','*.import','*.png','*.jpg'))
 (project/'scenes/dev').mkdir(parents=True);shutil.copy(ROOT/'scenes/dev/motel_ring_preview.tscn',project/'scenes/dev')
 (project/'qa_support').mkdir();shutil.copy(a.contract_file,project/'qa_support/level_definition.gd')
 (project/'project.godot').write_text('''config_version=5
[application]
config/name="Motel ring isolated QA"
run/main_scene="res://scenes/dev/motel_ring_preview.tscn"
[display]
window/size/viewport_width=1440
window/size/viewport_height=1000
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
''')
 def run(name,args):
  log=work/(name+'.log')
  with log.open('w') as f:p=subprocess.run([engine,'--path',str(project),*args],stdout=f,stderr=subprocess.STDOUT,timeout=240)
  text=log.read_text(encoding="utf-8")
  if p.returncode or 'SCRIPT ERROR:' in text or '\nERROR:' in text:raise SystemExit('Failed '+name+': '+str(log))
 run('isolated-import',['--headless','--editor','--import','--quit'])
 raw=work/'native-result.json'
 run('native-preview',['--headless','--script','res://tests/motel_ring/native_preview.gd','--','--isolated-contract','--report='+str(raw)])
 report=json.loads(raw.read_text(encoding="utf-8"));report['engine_full_version']=version
 inputs=[p for f in folders for p in (ROOT/f).rglob('*') if p.is_file() and p.suffix in ['.gd','.json','.gltf']]
 inputs += [ROOT/'scenes/dev/motel_ring_preview.tscn',pathlib.Path(__file__).resolve()]
 report['inputs_git_blobs']={str(p.relative_to(ROOT)):blob(p) for p in sorted(inputs)}
 report['contract_git_blob']=blob(a.contract_file)
 report['isolated_import']='passed; only motel dependencies + pinned existing LevelDefinition, NOT full repository'
 if a.render:
  if not os.environ.get('DISPLAY'):raise SystemExit('Rendering needs a visible local display or Xvfb DISPLAY, not headless dummy rendering')
  run('native-render',['--display-driver','x11','--rendering-method','gl_compatibility','--audio-driver','Dummy','--script','res://tests/motel_ring/capture_preview.gd','--','--out='+str(work)])
  report['rendering']='actual Godot Compatibility renderer; inspect images manually; no performance acceptance'
 a.report.parent.mkdir(parents=True,exist_ok=True);a.report.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps({'engine':version,'checks':len(report['checks']),'failures':report['failures'],'report':str(a.report),'workdir':str(work)},ensure_ascii=False))
 return report['failures']>0
if __name__=='__main__':raise SystemExit(main())
