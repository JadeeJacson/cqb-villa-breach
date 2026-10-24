"""Fresh isolated Godot import, actual skin-vertex gate and three load negatives."""
import pathlib,argparse,json,hashlib,shutil,tempfile,re,subprocess,base64,struct
MARK=re.compile(r'^CHARACTER_V2_STAND_CROUCH_DONE checks=(\d+) failures=(\d+)$',re.M)
ERROR=re.compile(r'ERROR:|SCRIPT ERROR:|Parse Error|Traceback')
def run(engine,root,args,path,env=None):
 import os
 try:
  p=subprocess.run([engine,'--headless','--path',str(root),*args],capture_output=True,text=True, encoding="utf-8",timeout=180,env={**os.environ,**(env or {})});text=p.stdout+'\n'+p.stderr;code=p.returncode
 except subprocess.TimeoutExpired:text='ACCEPTANCE_TIMEOUT';code=124
 path.write_text(text);return code,text

def main():
 p=argparse.ArgumentParser();p.add_argument('--godot',required=True);p.add_argument('--project',type=pathlib.Path,required=True);p.add_argument('--evidence',type=pathlib.Path,required=True);a=p.parse_args();a.evidence.mkdir(parents=True,exist_ok=True)
 assets=a.project/'assets/characters/v2_stand_crouch';m=json.loads((assets/'manifest.json').read_text(encoding="utf-8"))
 if m['expected_bones']!=164 or sorted(m['clips'])!=['crouch_to_stand','stand_to_crouch'] or len(m['modules'])!=9:raise RuntimeError('Wrong contact manifest')
 for e in m['modules']:
  if hashlib.sha256((assets/e['path']).read_bytes()).hexdigest()!=e['sha256']:raise RuntimeError('Asset hash mismatch: '+e['path'])
 result={'modules_sha256_verified':9,'positive_checks':None,'positive_failures':None,'negative_fixtures':[]}
 with tempfile.TemporaryDirectory(prefix='cqb-foot-contact-') as tmp:
  source=pathlib.Path(tmp)/'source'
  for folder in ['assets/characters/v2_stand_crouch','scripts/characters/v2']:
   shutil.copytree(a.project/folder,source/folder,ignore=shutil.ignore_patterns('*.import','__pycache__'))
  (source/'tests').mkdir()
  for ext in ['gd','tscn']:shutil.copy2(a.project/f'tests/character_v2_stand_crouch_probe.{ext}',source/'tests')
  (source/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB clean foot-contact fixture"\nconfig/features=PackedStringArray("4.7")\n')
  for kind in ['positive','missing_module','missing_clip','mismatched_bind']:
   root=pathlib.Path(tmp)/kind;shutil.copytree(source,root);dest=root/'assets/characters/v2_stand_crouch'
   nonprimary=next(e for e in m['modules'] if not e['primary'])
   if kind=='missing_module':(dest/nonprimary['path']).unlink()
   elif kind=='missing_clip':
    path=dest/next(e['path'] for e in m['modules'] if e['primary']);d=json.loads(path.read_text(encoding="utf-8"));d['animations']=[];path.write_text(json.dumps(d,separators=(',',':')))
   elif kind=='mismatched_bind':
    path=dest/nonprimary['path'];d=json.loads(path.read_text(encoding="utf-8"));ac=d['accessors'][d['skins'][0]['inverseBindMatrices']];v=d['bufferViews'][ac['bufferView']];b=bytearray(base64.b64decode(d['buffers'][0]['uri'].split(',',1)[1]));off=v.get('byteOffset',0)+ac.get('byteOffset',0)+48;struct.pack_into('<f',b,off,struct.unpack_from('<f',b,off)[0]+.03);d['buffers'][0]['uri']='data:application/octet-stream;base64,'+base64.b64encode(b).decode();path.write_text(json.dumps(d,separators=(',',':')))
   code,text=run(a.godot,root,['--editor','--import'],a.evidence/(kind+'-import.log'))
   if code or ERROR.search(text):raise RuntimeError('Import failed: '+kind)
   env={'CQB_CROUCH_REPORT':str(a.evidence/'contact-metrics.json')} if kind=='positive' else None
   code,text=run(a.godot,root,['res://tests/character_v2_stand_crouch_probe.tscn'],a.evidence/(kind+'-probe.log'),env)
   marks=MARK.findall(text)
   if kind=='positive':
    if code or ERROR.search(text) or len(marks)!=1 or marks[0]!=('4846','0'):raise RuntimeError('Positive contact gate failed')
    result.update({'positive_checks':4846,'positive_failures':0,'positive_engine_errors':0})
   else:
    rejected=code not in [0,124] and len(marks)==1 and int(marks[0][1])>0 and 'CHARACTER_V2:' in text
    result['negative_fixtures'].append({'name':kind,'expected_rejection':rejected,'exit_code':code})
    if not rejected:raise RuntimeError('Negative not rejected: '+kind)
 (a.evidence/'summary.json').write_text(json.dumps(result,indent=2)+'\n');print('STAND_CROUCH_ACCEPTANCE_DONE',json.dumps(result))
if __name__=='__main__':main()
