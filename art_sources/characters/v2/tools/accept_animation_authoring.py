"""Fresh Godot import/33-check probe plus three explicit resource failures."""
import argparse,base64,hashlib,json,pathlib,re,shutil,struct,subprocess,tempfile
ERROR=re.compile(r'ERROR:|SCRIPT ERROR:|Parse Error|Traceback')
MARK=re.compile(r'^CHARACTER_V2_AUTHORING_DONE checks=(\d+) failures=(\d+)$',re.M)
def run(godot,project,out,args):
 try:
  p=subprocess.run([godot,'--headless','--path',str(project),*args],capture_output=True,text=True, encoding="utf-8",timeout=180);text=p.stdout+'\n'+p.stderr;code=p.returncode
 except subprocess.TimeoutExpired as e:
  text='ACCEPTANCE_TIMEOUT\n';code=124
 out.write_text(text);return code,text

def main():
 p=argparse.ArgumentParser();p.add_argument('--godot',required=True);p.add_argument('--project',type=pathlib.Path,required=True);p.add_argument('--evidence',type=pathlib.Path,required=True);args=p.parse_args();args.evidence.mkdir(parents=True,exist_ok=True)
 assets=args.project/'assets/characters/v2_authoring_probes';m=json.loads((assets/'manifest.json').read_text(encoding="utf-8"))
 assert m['expected_bones']==164 and len(m['clips'])==3 and len(m['modules'])==9
 for entry in m['modules']:assert hashlib.sha256((assets/entry['path']).read_bytes()).hexdigest()==entry['sha256'],entry['path']
 report={'modules_sha256_verified':9,'positive_checks':0,'positive_failures':None,'negative_fixtures':[]}
 with tempfile.TemporaryDirectory(prefix='cqb-authoring-') as temp:
  source=pathlib.Path(temp)/'delivered'
  for folder in ['assets/characters/v2_authoring_probes','scripts/characters/v2']:
   shutil.copytree(args.project/folder,source/folder,ignore=shutil.ignore_patterns('*.import','*.png','__pycache__'))
  (source/'tests').mkdir();
  for ext in ['gd','tscn']:shutil.copy2(args.project/f'tests/character_v2_authoring_probe.{ext}',source/'tests')
  (source/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB clean authoring fixture"\nconfig/features=PackedStringArray("4.7")\n')
  for kind in ['positive','missing_module','missing_clip','mismatched_bind']:
   dest=pathlib.Path(temp)/kind;shutil.copytree(source,dest);a=dest/'assets/characters/v2_authoring_probes'
   if kind=='missing_module':(a/next(e['path'] for e in m['modules'] if not e['primary'])).unlink()
   elif kind=='missing_clip':
    f=a/next(e['path'] for e in m['modules'] if e['primary']);d=json.loads(f.read_text(encoding="utf-8"));d['animations']=[x for x in d['animations'] if x['name']!='authoring_hand_probe'];f.write_text(json.dumps(d,separators=(',',':')))
   elif kind=='mismatched_bind':
    f=a/next(e['path'] for e in m['modules'] if not e['primary']);d=json.loads(f.read_text(encoding="utf-8"));ac=d['accessors'][d['skins'][0]['inverseBindMatrices']];v=d['bufferViews'][ac['bufferView']];buf=d['buffers'][0];b=bytearray(base64.b64decode(buf['uri'].split(',',1)[1]));off=v.get('byteOffset',0)+ac.get('byteOffset',0)+48;struct.pack_into('<f',b,off,struct.unpack_from('<f',b,off)[0]+.03);buf['uri']='data:application/octet-stream;base64,'+base64.b64encode(b).decode();f.write_text(json.dumps(d,separators=(',',':')))
   code,text=run(args.godot,dest,args.evidence/(kind+'-import.log'),['--editor','--import']);assert code==0 and not ERROR.search(text),'Import failed: '+kind
   code,text=run(args.godot,dest,args.evidence/(kind+'-probe.log'),['res://tests/character_v2_authoring_probe.tscn']);matches=MARK.findall(text)
   if kind=='positive':
    assert code==0 and not ERROR.search(text) and len(matches)==1 and int(matches[0][0])==33 and int(matches[0][1])==0,'Positive probe failed'
    report['positive_checks']=33;report['positive_failures']=0;report['positive_engine_errors']=0
   else:
    rejected=code not in [0,124] and len(matches)==1 and int(matches[0][1])>0 and 'CHARACTER_V2:' in text;report['negative_fixtures'].append({'name':kind,'expected_rejection':rejected,'exit_code':code});assert rejected,'Failure fixture not rejected: '+kind
 (args.evidence/'summary.json').write_text(json.dumps(report,indent=2)+'\n');print('ANIMATION_AUTHORING_ACCEPTANCE_DONE',json.dumps(report))
if __name__=='__main__':main()
