import hashlib,json,subprocess,sys
from pathlib import Path
root=Path('/data/cqb-villa-breach')
paths=subprocess.check_output(['git','ls-files','--cached','--others','--exclude-standard','-z'],cwd=root).decode().split('\0')
paths=sorted(set(p for p in paths if p and (p.startswith(('scripts/','tools/','tests/','assets/','data/','scenes/')) or p=='project.godot')))
files={p:hashlib.sha256((root/p).read_bytes()).hexdigest() for p in paths}
combined=hashlib.sha256(''.join(p+'\0'+v+'\n' for p,v in files.items()).encode()).hexdigest()
report={'algorithm':'sha256(path NUL file_sha256 LF), sorted UTF-8 paths','scope':'game+test+tool+asset+data+scene sources; documentation excluded','file_count':len(files),'sha256':combined,'files':files}
Path(sys.argv[1]).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
print('SOURCE_FREEZE',len(files),combined)
if len(sys.argv)>2:
 before=json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"));changed=[p for p in sorted(files.keys()|before['files'].keys()) if files.get(p)!=before['files'].get(p)]
 print('SOURCE_CHANGES',json.dumps(changed));sys.exit(bool(changed))
