"""Fresh project gate: no production autoloads, timeout + error + completion checks."""
import argparse,pathlib,shutil,subprocess,json,re
p=argparse.ArgumentParser();p.add_argument('--godot',required=True);p.add_argument('--project',required=True);p.add_argument('--clean',required=True);p.add_argument('--evidence',required=True);a=p.parse_args()
r=pathlib.Path(a.project).resolve();c=pathlib.Path(a.clean).resolve();e=pathlib.Path(a.evidence).resolve();e.mkdir(parents=True,exist_ok=True)
if c.exists():raise SystemExit('Refusing nonempty/reused clean path; choose a fresh path')
c.mkdir(parents=True)
for folder in ['assets/models/weapons/realism_v1','assets/models/optics','scripts/weapons/labs','scripts/optics','scenes/labs','tests']:(c/folder).mkdir(parents=True,exist_ok=True)
for f in (r/'assets/models/weapons/realism_v1').glob('*/*'):
 if f.name in ['core.gltf','foreend.gltf','furniture.gltf','magazine.gltf','optic.gltf','interface.json']:
  (c/f.relative_to(r)).parent.mkdir(parents=True,exist_ok=True);shutil.copy2(f,c/f.relative_to(r))
# Shared optic scenes are a hard dependency of the asset loader since the optic-transaction round;
# without them the isolated gate cannot even parse, which is how it silently stopped covering anything.
for f in (r/'assets/models/optics').rglob('*'):
 if f.is_file():
  (c/f.relative_to(r)).parent.mkdir(parents=True,exist_ok=True);shutil.copy2(f,c/f.relative_to(r))
for pattern in ['scripts/weapons/labs/realistic_weapon*.gd','scripts/weapons/weapon_attachment_catalog.gd','scripts/optics/*.gd','scripts/optics/*.gdshader','scenes/labs/realistic_weapon_lab.tscn','tests/verify_realistic_weapons.*']:
 for f in r.glob(pattern):shutil.copy2(f,c/f.relative_to(r))
(c/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Isolated realistic weapons QA"\n[display]\nwindow/size/viewport_width=1600\nwindow/size/viewport_height=900\n[rendering]\nrenderer/rendering_method="gl_compatibility"\nenvironment/defaults/default_clear_color=Color(0.025,0.03,0.038,1)\n')
records=[]
for label,cmd in [('import',[a.godot,'--headless','--path',str(c),'--editor','--import']),('native',[a.godot,'--headless','--audio-driver','Dummy','--path',str(c),'res://tests/verify_realistic_weapons.tscn','--','--report='+str(e/'native-report.json')])]:
 try:
  proc=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=150);s=proc.stdout.decode(errors='replace');code=proc.returncode
 except subprocess.TimeoutExpired as ex:s=(ex.stdout or b'').decode(errors='replace');code=-999
 (e/(label+'.log')).write_text(s);bad=bool(re.search(r'(?im)(SCRIPT ERROR|Parse Error|^ERROR:|Traceback)',s));ok=code==0 and not bad
 if label=='native':
  hits=re.findall(r'REALISTIC_WEAPONS_DONE checks=(\d+) failures=(\d+)',s);ok=ok and len(hits)==1 and int(hits[0][0])>=100 and int(hits[0][1])==0
 records.append({'stage':label,'exit_code':code,'engine_error':bad,'passed':ok})
 if not ok:break
(e/'acceptance.json').write_text(json.dumps(records,indent=2)+'\n');print(json.dumps(records));raise SystemExit(0 if len(records)==2 and all(x['passed'] for x in records) else 1)
