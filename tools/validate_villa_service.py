#!/usr/bin/env python3
"""Static 2D capsule-envelope planning checks, NOT a Godot movement/AI test."""
import argparse,collections,copy,json,math,pathlib
ROOT=pathlib.Path(__file__).resolve().parents[1]

def validate(s,base,blocked=None):
 ids=[r['id'] for r in s['geometry']+s['fixtures']];assert len(ids)==len(set(ids)), 'duplicate ids'
 entrances=[p for p in s['portals'] if p['entrance']];assert {p['id'] for p in entrances}=={'front','rear','side'}
 radius=s['budget']['capsule_radius'];height=s['budget']['capsule_height']
 for p in s['portals']:
  assert p['interval'][1]-p['interval'][0]>=2*radius+.3, 'portal too narrow'
  assert p['height']>=height, 'portal too low'
 removed=set(s['remove_base_geometry']);assert removed<=set(r['id'] for r in base['geometry'])
 rows=[r for r in base['geometry'] if r['id'] not in removed and r['type']=='box']+s['geometry']+s['fixtures']
 floors=[];walls=[]
 for r in rows:
  x,y,z=r['center'];w,h,d=r['size'];rect=(x-w/2,x+w/2,z-d/2,z+d/2)
  if abs(y+h/2)<.001:floors.append(rect)
  elif r.get('collision')!='none' and y+h/2>.03 and y-h/2<height:walls.append(rect)
 if blocked:
  p=next(p for p in s['portals'] if p['id']==blocked);a,b=p['interval'];f=p['fixed']
  walls.append((a,b,f-.11,f+.11) if p['axis']=='x' else (f-.11,f+.11,a,b))
 def supported(x,z):return any(a<=x<=b and c<=z<=d for a,b,c,d in floors)
 def free(x,z):
  # Floor union handles adjacent slabs: test circumference, not one slab's inset.
  if not supported(x,z) or any(not supported(x+radius*math.cos(i*math.tau/16),z+radius*math.sin(i*math.tau/16)) for i in range(16)):return False
  for a,b,c,d in walls:
   dx=max(a-x,0,x-b);dz=max(c-z,0,z-d)
   if dx*dx+dz*dz < radius*radius:return False
  return True
 step=.125; cells={(i,j) for i in range(-88,89) for j in range(-136,85) if free(i*step,j*step)}
 def node(p):return tuple(round(v/step) for v in p)
 results=[]
 for r in s['routes']:
  src,dst=node(r['from']),node(r['to']);seen={src};q=collections.deque([src]) if src in cells else collections.deque()
  while q and dst not in seen:
   i,j=q.popleft()
   for n in [(i-1,j),(i+1,j),(i,j-1),(i,j+1)]:
    if n in cells and n not in seen:seen.add(n);q.append(n)
  results.append({'id':r['id'],'connected':dst in seen and src in cells,'grid_step':step})
 return results

def run():
 s=json.loads((ROOT/'data/levels/villa_service_wing.json').read_text(encoding="utf-8"));base=json.loads((ROOT/s['base_spec']).read_text(encoding="utf-8"));results=validate(s,base)
 assert all(r['connected'] for r in results),results
 negative=[]
 for gate in ['front','rear','side']:
  rows=validate(s,base,gate);target=next(r for r in rows if r['id']==gate+'_to_kitchen');assert not target['connected'], 'entry bypass '+gate;negative.append({'fixture':gate+'_blocked','rejected':True})
 bad=copy.deepcopy(s);bad['portals'][0]['interval'][1]=bad['portals'][0]['interval'][0]+.6
 try:validate(bad,base)
 except AssertionError:negative.append({'fixture':'undersized_portal','rejected':True})
 else:raise AssertionError('narrow portal accepted')
 report={'scope':'static_2d_capsule_envelope_only_not_engine_navigation','routes':results,'negative_fixtures':negative,'engine_Player_Buddy':'not_run','mission':'not_integrated'}
 parser=argparse.ArgumentParser();parser.add_argument('--report',type=pathlib.Path);a=parser.parse_args()
 if a.report:a.report.parent.mkdir(parents=True,exist_ok=True);a.report.write_text(json.dumps(report,indent=2)+'\n')
 print(json.dumps(report))
if __name__=='__main__':run()
