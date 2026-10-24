import subprocess,time,json,pathlib,os,signal
out=pathlib.Path('/data/closure');rows=[]
env=os.environ.copy();env['VK_ICD_FILENAMES']='/usr/share/vulkan/icd.d/lvp_icd.x86_64.json'
for i in range(1,4):
 cmd=['xvfb-run','-a','/data/tooling/Godot_v4.7.2-stable_linux.x86_64','--verbose','--path','/data/bedroom-fixture','--audio-driver','Dummy','--resolution','640x360','tests/villa_rooms/verify_preview_input.tscn']
 log=out/f'preview-input-native-round3-{i}.log';t=time.time()
 with log.open('w') as f:
  try:rc=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,timeout=240,env=env).returncode
  except subprocess.TimeoutExpired:rc=124
 text=log.read_text(encoding="utf-8");lines=[l for l in text.splitlines() if l.startswith('PREVIEW_INPUT_VERIFY ')];report=json.loads(lines[-1].split(' ',1)[1]) if lines else {}
 diagnostics=[l for l in text.splitlines() if any(k in l for k in ['ERROR:','WARNING:','Leaked instance:','SCRIPT ERROR:'])]
 rows.append({'environment':{'VK_ICD_FILENAMES':env['VK_ICD_FILENAMES']},'command':cmd,'exit_code':rc,'elapsed_seconds':round(time.time()-t,3),'report':report,'diagnostics':diagnostics,'log':log.name})
 (out/'preview-native-round3-results.json').write_text(json.dumps(rows,indent=2));print(i,rc,report,'diagnostics',len(diagnostics),flush=True)
 if rc or report.get('failed') != 0 or any('ERROR:' in d or 'Leaked instance:' in d or 'ObjectDB' in d for d in diagnostics):break
