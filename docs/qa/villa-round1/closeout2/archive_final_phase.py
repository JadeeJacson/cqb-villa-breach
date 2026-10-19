from pathlib import Path
import json,hashlib,zipfile
r=Path('/data/round1/closeout2');out=Path('/data/round1/closeout2-bundles');ip=out/'bundle-index.json';idx=json.load(open(ip));already={v['source'] for b in idx['bundles'] for v in b['files']};items=[]
for folder in ['postrepair-final','door-inspection-final']:
 for p in sorted((r/folder).glob('*')):
  if p.suffix in ['.png','.json']:items.append((p,'evidence/closeout2/'+str(p.relative_to(r))))
for name in ['final-review-complete.json','final-review-findings.json']:
 items.append((r/name,'evidence/closeout2/final-phase/'+name))
for p in sorted((r/'logs').glob('*.log')):
 if p.name.startswith('final-') or p.name in ['postrepair-final.log','door-inspection-final.log']:items.append((p,'evidence/closeout2/final-phase/logs/'+p.name))
groups=[];g=[];size=0
for p,name in items:
 if name in already:continue
 if g and size+p.stat().st_size>17*1024*1024:groups.append(g);g=[];size=0
 g.append((p,name));size+=p.stat().st_size
if g:groups.append(g)
for g in groups:
 n=len(idx['bundles'])+1;p=out/f'round1-closeout2-evidence-{n:02}.zip';assert not p.exists();rs=[]
 with zipfile.ZipFile(p,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
  for src,name in g:
   b=src.read_bytes();v={'source':name,'size':len(b),'sha256':hashlib.sha256(b).hexdigest()};rs.append(v);z.writestr(name,b)
  z.writestr('MANIFEST.json',json.dumps({'format':2,'bundle':p.name,'files':rs},indent=2))
 with zipfile.ZipFile(p) as z:
  assert z.testzip() is None
  for v in rs:assert hashlib.sha256(z.read(v['source'])).hexdigest()==v['sha256']
 row={'filename':p.name,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'bytes':p.stat().st_size,'png_count':sum(v['source'].endswith('.png') for v in rs),'files':rs,'restore_verification':'all members decompressed and every SHA256 matched'};idx['bundles'].append(row);print(p.name,row['bytes'],'png',row['png_count'])
ip.write_text(json.dumps(idx,indent=2));print('TOTAL',len(idx['bundles']),'PNG',sum(v['png_count'] for v in idx['bundles']))
