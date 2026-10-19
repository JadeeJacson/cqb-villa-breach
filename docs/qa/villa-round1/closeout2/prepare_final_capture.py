from pathlib import Path
import json,copy
base=Path('/data/cqb/data/qa');v=json.load(open(base/'villa_round1_audit_solved_views.json'));out=[]
for r0 in v:
 pid=r0.get('portal_id','')
 if pid.startswith('b1.') and (r0['view'].split(':')[-1]!='reverse') or pid=='m1.gallery_lounge' or (r0['id'].startswith('region--') and r0['region'] in ['villa.upper_gallery','upper.lounge']):
  r=copy.deepcopy(r0);r['id']='final--'+r['id'];r.pop('candidates',None)
  if pid=='b1.p.arrival_lounge' and r.get('portal_side')=='from':
   r['position']=[-5,-3.2+(.98 if 'crouch' in r['view'] else 1.62),-5.65];r['fov']=100;r['view']='close_crouch' if 'crouch' in r['view'] else 'close';r['target']=[-5,-2.08,-5]
  out.append(r)
assert len(out)==82,len(out)
(base/'villa_round1_postrepair_views.json').write_text(json.dumps(out,indent=2))
print('final rows',len(out))
