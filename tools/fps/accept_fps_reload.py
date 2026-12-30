#!/usr/bin/env python3
"""Stage 03 cold isolated acceptance: hands v2 + AK tactical reload (headless CPU gates only).
Copies only the files the lab needs into a fresh project, imports, runs tests/verify_fps_reload.gd.
Graphics (real continuous capture) and the surface audit are separate steps; the stage-2 gate
(tools/fps/accept_fps_ak.py) must be run unchanged next to this one.
"""
import argparse,pathlib,shutil,json,os,subprocess,re,hashlib
ERROR=re.compile(r'SCRIPT ERROR|Parse Error|Compile Error|^ERROR:',re.M)
FILES=['scripts/weapons/labs/realistic_weapon_asset.gd','scripts/characters/ak_integration/ak_contact_ik.gd','tests/verify_fps_reload.gd','docs/qa/fps-hands-reload/gates.json','scenes/labs/fps_ak_reload_lab.tscn']
GROUPS=[('assets/models/weapons/realism_v1/ak',('.gltf','.json')),('assets/models/optics/square_reflex_v1',('.gltf','.json','.tscn')),('assets/fps/ak',('.gltf','.json','.gltf.import')),('scripts/fps/ak',('.gd','.gdshader')),('scripts/fps/motion',('.gd',)),('scripts/optics',('.gd','.gdshader'))]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--project',type=pathlib.Path,default=pathlib.Path('.'));p.add_argument('--godot',required=True);p.add_argument('--output',type=pathlib.Path,required=True);a=p.parse_args()
    src=a.project.resolve();out=a.output.resolve()
    if out.is_relative_to(src) or out.exists():p.error('use a fresh output outside project')
    out.mkdir(parents=True);iso=out/'isolated';iso.mkdir();inputs={}
    def copy(rel):
        s=src/rel;t=iso/rel;t.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(s,t);inputs[rel]=hashlib.sha256(s.read_bytes()).hexdigest()
    for folder,suffixes in GROUPS:
        for s in sorted((src/folder).rglob('*')):
            if s.is_file() and s.name.endswith(suffixes):copy(s.relative_to(src).as_posix())
    for rel in FILES:copy(rel)
    (iso/'project.godot').write_text('config_version=5\n[application]\nconfig/name="FPS AK stage3 reload cold acceptance"\n[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    version=subprocess.check_output([a.godot,'--version'],text=True, encoding="utf-8",timeout=15).strip()
    if version!='4.7.2.stable.official.ed1daf0bf':p.error('pinned official Godot 4.7.2 required')
    report={'engine':version,'scope':'cold isolated stage-3 rules/timeline/ownership/IK/twist CPU gates; graphics and surface audit separate','input_sha256':inputs,'runs':[]}
    env=os.environ.copy();env.update(CQB_FPS_RELOAD_REPORT=str(out/'reload.json'),XDG_DATA_HOME=str(out/'user'))
    for name,args,marker in [('import',['--editor','--import','--quit'],None),('reload',['--script','res://tests/verify_fps_reload.gd'],'FPS_RELOAD_DONE')]:
        log=out/(name+'.log');cmd=[a.godot,'--headless','--audio-driver','Dummy','--path',str(iso)]+args
        try:
            with log.open('wb') as f:code=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,env=env,timeout=900).returncode
        except subprocess.TimeoutExpired:code=124
        text=log.read_text(errors='replace')
        r={'name':name,'exit':code,'errors':len(ERROR.findall(text)),'warnings':len(re.findall(r'^WARNING:',text,re.M)),'log_sha256':hashlib.sha256(log.read_bytes()).hexdigest(),'passed':code==0 and not ERROR.search(text)}
        if marker:
            lines=re.findall(r'^'+marker+r' (.+)$',text,re.M)
            try:
                payload=json.loads(lines[0]) if len(lines)==1 else {}
                r['passed']&=payload.get('failed',1)==0 and payload.get('checks',0)>=1000 and payload.get('solver_failures',['missing'])==[] and payload.get('request_failures',1)==0
                r['checks']=payload.get('checks',0)
            except ValueError:r['passed']=False
        report['runs'].append(r)
        if not r['passed']:break
    report['passed']=len(report['runs'])==2 and all(x['passed'] for x in report['runs'])
    if report['passed']:
        # Mutant: a timeline that fires mag_seat before the hook is engaged must be caught.
        path=iso/'scripts/fps/ak/fps_reload_timeline.gd';orig=path.read_text(encoding="utf-8");needle='["mag_seat",2.42]'
        assert orig.count(needle)==1
        log=out/'negative-seat-early.log'
        try:
            path.write_text(orig.replace(needle,'["mag_seat",1.80]'))
            with log.open('wb') as f:code=subprocess.run([a.godot,'--headless','--audio-driver','Dummy','--path',str(iso),'--script','res://tests/verify_fps_reload.gd'],stdout=f,stderr=subprocess.STDOUT,env={**env,'CQB_FPS_RELOAD_REPORT':str(out/'negative.json')},timeout=900).returncode
        finally:path.write_text(orig)
        text=log.read_text(errors='replace');m=re.findall(r'^FPS_RELOAD_DONE (.+)$',text,re.M)
        neg=json.loads(m[0]) if m else {}
        report['negative_seat_early']={'exit':code,'failed':neg.get('failed'),'must_fail':True,'passed':code!=0 and neg.get('failed',0)>0}
        report['passed']=report['negative_seat_early']['passed']
    (out/'summary.json').write_text(json.dumps(report,indent=1));print(json.dumps({k:v for k,v in report.items() if k!='input_sha256'},indent=1))
    raise SystemExit(0 if report['passed'] else 1)
if __name__=='__main__':main()
