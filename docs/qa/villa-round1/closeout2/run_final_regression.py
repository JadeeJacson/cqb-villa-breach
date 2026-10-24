from pathlib import Path
import subprocess,os
out=Path('/data/round1/closeout2/logs');g='/data/engine/Godot_v4.7.2-stable_linux.x86_64';env={**os.environ,'XDG_RUNTIME_DIR':'/data/xdg','TMPDIR':'/data/tmp','LP_NUM_THREADS':'2'}
with (out/'final-regression-summary.log').open('w') as summary:
 for scene in ['villa_round1/verify_portal_visual','villa_round1/verify_door_hardware','villa_round1/verify_stair_finish','villa_round1/verify_stair_surface','villa_round1/verify_platform_finish','villa_round1/verify_visual_quality','villa_exterior/verify_exterior_furniture','villa_upper/verify_upper_furniture','villa_round1/verify_finish_detail','villa_round1/verify_bedding_mesh','villa_round1/verify_shadow_policy','villa_exterior/verify_exterior_preview','villa_upper/verify_upper_preview']:
  log=out/('final-after-'+scene.replace('/','-')+'.log')
  with log.open('w') as f:r=subprocess.run(['timeout','180',g,'--headless','--fixed-fps','60','--max-fps','120','--path','/data/cqb','res://tests/'+scene+'.tscn'],stdout=f,stderr=subprocess.STDOUT,env=env)
  summary.write(scene+' exit='+str(r.returncode)+'\n'+'\n'.join(log.read_text(encoding="utf-8").splitlines()[-4:])+'\n');summary.flush()
 for group in ['villa_exterior','villa_upper','villa_west','villa_round1']:
  with (out/('final-python-'+group+'.log')).open('w') as f:r=subprocess.run(['python3','-m','unittest','discover','-s','tests/'+group,'-p','test_*.py'],stdout=f,stderr=subprocess.STDOUT,env=env,cwd='/data/cqb')
  summary.write(group+' python='+str(r.returncode)+'\n');summary.flush()
