#!/usr/bin/env python3
"""Actual Godot renderer under Xvfb; software rendering is not target-GPU performance."""
import argparse, hashlib, json, os, pathlib, re, shutil, subprocess, tempfile, time
ROOT=pathlib.Path(__file__).resolve().parents[1]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--godot',required=True);p.add_argument('--output',required=True);p.add_argument('--renderer',choices=['gl_compatibility','forward_plus'],default='forward_plus');a=p.parse_args();out=pathlib.Path(a.output).resolve()
 if out==ROOT or ROOT in out.parents:p.error('output must be outside source')
 out.mkdir(parents=True,exist_ok=True)
 version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8").strip()
 if version!='4.7.2.stable.official.ed1daf0bf':p.error('requires pinned official Godot 4.7.2')
 report={'engine':version,'renderer_requested':a.renderer,'scope':__doc__,'phases':[],'sha256':{str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest() for f in ROOT.rglob('*.gd') if '.godot' not in f.parts}}
 with tempfile.TemporaryDirectory(prefix='render-project-',dir=out) as temp:
  project=pathlib.Path(temp);shutil.copytree(ROOT,project,dirs_exist_ok=True,ignore=shutil.ignore_patterns('.godot','.git'))
  # Test-only display override. Never changes the game's actual vsync preference.
  (project/'override.cfg').write_text('[display]\nwindow/vsync/vsync_mode=0\n')
  env=dict(os.environ,XDG_DATA_HOME=str(out/'user'),XDG_CONFIG_HOME=str(out/'config'),CQB_CAPTURE_DIR=str(out),LIBGL_ALWAYS_SOFTWARE='1')
  icd=pathlib.Path('/usr/share/vulkan/icd.d/lvp_icd.x86_64.json')
  if a.renderer=='forward_plus' and icd.exists():env['VK_ICD_FILENAMES']=str(icd)
  commands=[('import',[a.godot,'--headless','--path',temp,'--editor','--import'],100),('render',['xvfb-run','-a','-s','-screen 0 1280x720x24',a.godot,'--audio-driver','Dummy','--rendering-method',a.renderer,'--path',temp,'res://tests/tactics/vision_render.tscn'],240)]
  for name,cmd,budget in commands:
   began=time.monotonic()
   try:r=subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True, encoding="utf-8",timeout=budget);text,code=r.stdout,r.returncode
   except subprocess.TimeoutExpired as e:text=(e.stdout or b'').decode(errors='replace');code=124
   (out/(name+'.log')).write_text(text);errors=len(re.findall(r'(?m)^(?:SCRIPT ERROR|ERROR):',text));warnings=len(re.findall(r'(?m)^WARNING:',text));report['phases'].append(dict(phase=name,exit_code=code,errors=errors,warnings=warnings,seconds=round(time.monotonic()-began,2)))
   if code or errors:break
 text=(out/'render.log').read_text(encoding="utf-8") if (out/'render.log').exists() else ''
 markers=re.findall(r'\[TACTICAL-E-RENDER-DONE\] checks=(\d+) failures=(\d+)',text)
 report['completion']=markers;report['passed']=len(report['phases'])==2 and all(x['exit_code']==x['errors']==x['warnings']==0 for x in report['phases']) and markers==[('29','0')]
 report['captures']={f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in out.glob('*.png')};report['passed'] &= len(report['captures'])==9
 (out/'summary.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({k:v for k,v in report.items() if k not in ['sha256','captures']}));return 0 if report['passed'] else 1
if __name__=='__main__':raise SystemExit(main())
