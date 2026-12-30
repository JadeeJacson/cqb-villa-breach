"""Import/scene acceptance gate for Godot 4.7.2; records every run.
The isolated negative fixtures deliberately fail. They never alter the source.
"""
import argparse,base64,hashlib,json,pathlib,re,shutil,struct,subprocess,tempfile
ERROR=re.compile(r'ERROR:|SCRIPT ERROR:|Parse Error|Traceback')
MARK=re.compile(r'^CHARACTER_V2_PROBE_DONE checks=(\d+) failures=(\d+)$',re.M)
MINIMUM_CHECKS=59

def run(godot,project,log,args,timeout=180):
    try:
        result=subprocess.run([godot,'--headless','--path',str(project),*args],capture_output=True,text=True, encoding="utf-8",timeout=timeout)
        text=result.stdout+'\n'+result.stderr;code=result.returncode
    except subprocess.TimeoutExpired as exc:
        def decode(v):return v.decode(errors='replace') if isinstance(v,bytes) else v or ''
        text=decode(exc.stdout)+'\n'+decode(exc.stderr)+'\nACCEPTANCE_TIMEOUT\n';code=124
    log.write_text(text)
    return code,text

def inspect_manifest(project):
    assets=project/'assets/characters/v2';manifest=json.loads((assets/'manifest.json').read_text(encoding="utf-8"))
    if manifest['expected_bones']!=164 or len(manifest['clips'])!=9:raise ValueError('Incorrect study manifest')
    if sum(e['primary'] for e in manifest['modules'])!=1:raise ValueError('Exactly one primary module is required')
    for entry in manifest['modules']:
        path=assets/entry['path'];raw=path.read_bytes()
        if hashlib.sha256(raw).hexdigest()!=entry['sha256']:raise ValueError('Module hash mismatch: '+entry['path'])
        doc=json.loads(raw)
        if doc['asset']['version']!='2.0':raise ValueError('Expected glTF 2.0')
        if len(doc['skins'][0]['joints'])!=164:raise ValueError('Joint count mismatch')
    return manifest

def fresh_fixture(source,destination):
    for folder in ['assets/characters/v2','scripts/characters/v2']:
        shutil.copytree(source/folder,destination/folder,ignore=shutil.ignore_patterns('.godot','*.import','__pycache__'))
    (destination/'tests').mkdir(parents=True)
    for path in (source/'tests').glob('character_v2_probe.*'):
        shutil.copy2(path,destination/'tests'/path.name)
    (destination/'project.godot').write_text('config_version=5\n[application]\nconfig/name="CQB isolated negative fixture"\nconfig/features=PackedStringArray("4.7")\n')

def mutate_fixture(project,kind):
    assets=project/'assets/characters/v2';manifest=json.loads((assets/'manifest.json').read_text(encoding="utf-8"))
    if kind=='missing_module':
        target=next(e for e in manifest['modules'] if e['source_mesh']=='Cuffs');(assets/target['path']).unlink()
    elif kind=='missing_clip':
        target=next(e for e in manifest['modules'] if e['primary']);path=assets/target['path'];doc=json.loads(path.read_text(encoding="utf-8"))
        doc['animations']=[a for a in doc['animations'] if a['name']!='ready_idle'];path.write_text(json.dumps(doc,separators=(',',':')))
    elif kind=='mismatched_bind':
        target=next(e for e in manifest['modules'] if not e['primary']);path=assets/target['path'];doc=json.loads(path.read_text(encoding="utf-8"))
        skin=doc['skins'][0];accessor=doc['accessors'][skin['inverseBindMatrices']];view=doc['bufferViews'][accessor['bufferView']]
        head=next(i for i,node_id in enumerate(skin['joints']) if doc['nodes'][node_id].get('name')=='head')
        buffer=doc['buffers'][view.get('buffer',0)];binary=bytearray(base64.b64decode(buffer['uri'].split(',',1)[1]))
        offset=view.get('byteOffset',0)+accessor.get('byteOffset',0)+head*view.get('byteStride',64)+12*4
        old=struct.unpack_from('<f',binary,offset)[0];struct.pack_into('<f',binary,offset,old+.03)
        buffer['uri']='data:application/octet-stream;base64,'+base64.b64encode(binary).decode()
        path.write_text(json.dumps(doc,separators=(',',':')))

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--godot',required=True);parser.add_argument('--project',type=pathlib.Path,required=True);parser.add_argument('--evidence',type=pathlib.Path,required=True);parser.add_argument('--negative-fixtures',action='store_true');args=parser.parse_args()
    args.evidence.mkdir(parents=True,exist_ok=True);project=args.project.resolve();inspect_manifest(project)
    code,text=run(args.godot,project,args.evidence/'import.log',['--editor','--import'])
    if code or ERROR.search(text):raise SystemExit('CHARACTER_V2_ACCEPTANCE_FAIL import; inspect import.log')
    code,text=run(args.godot,project,args.evidence/'probe.log',['res://tests/character_v2_probe.tscn'])
    markers=MARK.findall(text);okay=code==0 and not ERROR.search(text) and len(markers)==1 and int(markers[0][0])>=MINIMUM_CHECKS and int(markers[0][1])==0
    if not okay:raise SystemExit('CHARACTER_V2_ACCEPTANCE_FAIL scene; inspect probe.log')
    report={'positive_checks':int(markers[0][0]),'positive_failures':0,'positive_engine_errors':0,'positive_warnings':len(re.findall(r'WARNING:',text)),'negative_fixtures':[]}
    if args.negative_fixtures:
        for kind in ['missing_module','missing_clip','mismatched_bind']:
            with tempfile.TemporaryDirectory(prefix='cqb-character-') as temporary:
                fixture=pathlib.Path(temporary);fresh_fixture(project,fixture);mutate_fixture(fixture,kind)
                import_code,import_text=run(args.godot,fixture,args.evidence/(kind+'-import.log'),['--editor','--import'])
                if import_code or ERROR.search(import_text):raise SystemExit('Negative fixture failed to initialize: '+kind)
                code,text=run(args.godot,fixture,args.evidence/(kind+'-probe.log'),['res://tests/character_v2_probe.tscn'])
                markers=MARK.findall(text)
                rejected=code!=0 and code!=124 and len(markers)==1 and int(markers[0][1])>0 and 'CHARACTER_V2:' in text
                report['negative_fixtures'].append({'name':kind,'expected_rejection':rejected,'exit_code':code})
                if not rejected:raise SystemExit('Negative fixture was not rejected as expected: '+kind)
    (args.evidence/'result.json').write_text(json.dumps(report,indent=2)+'\n')
    print('CHARACTER_V2_ACCEPTANCE_DONE '+json.dumps(report,separators=(',',':')))
if __name__=='__main__':main()
